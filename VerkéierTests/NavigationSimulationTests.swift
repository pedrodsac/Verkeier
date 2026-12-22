import Foundation
import Testing

@testable import Verkeier

/// Plays every scenario of the navigation simulator without waiting. A scenario
/// has to show what it promises, and all of them together everything there is.
@MainActor
struct NavigationSimulationTests {
    private struct Played {
        let isFinished: Bool
        let log: [Set<SimulationMoment>]
    }

    /// Every scenario once, for all tests below.
    private static let played = Task { @MainActor in
        var played: [String: Played] = [:]
        for scenario in SimulationScenario.all { played[scenario.id] = await play(scenario) }
        return played
    }

    private static func play(_ scenario: SimulationScenario) async -> Played {
        let defaults = UserDefaults(suiteName: "NavigationSimulationTests")!
        defaults.removePersistentDomain(forName: "NavigationSimulationTests")
        let run = SimulationRun(
            scenario,
            at: NavigationFixtures.anchor,
            preferences: AppPreferences(defaults: defaults),
            surroundings: .init()
        )
        run.start()
        // Three hours are more than any trip takes.
        for _ in 0..<(3 * 3_600) where !run.isFinished {
            await run.settle()
            run.step()
        }
        defer { run.end() }
        return .init(isFinished: run.isFinished, log: run.log)
    }

    /// The first promised moment that did not come after the ones before it.
    private static func firstMissing(_ expected: [SimulationMoment], in log: [Set<SimulationMoment>]) -> String? {
        var second = 0
        for (index, moment) in expected.enumerated() {
            guard let found = log[second...].firstIndex(where: { $0.contains(moment) }) else {
                return "\(index): \(moment)"
            }
            second = found
        }
        return nil
    }

    @Test(arguments: SimulationScenario.all.map(\.id))
    func `A scenario shows what it promises, in order`(id: String) async throws {
        let scenario = try #require(SimulationScenario.named(id))
        let played = try #require(await Self.played.value[id])
        #expect(played.isFinished)
        #expect(Self.firstMissing(scenario.expects, in: played.log) == nil)
        if let moment = scenario.opensAt { #expect(played.log.contains { $0.contains(moment) }) }
    }

    @Test
    func `Scenarios have names of their own`() {
        #expect(Set(SimulationScenario.all.map(\.id)).count == SimulationScenario.all.count)
        #expect(Set(SimulationScenario.all.map(\.group)) == Set(SimulationScenario.Group.allCases))
    }

    /// Fails when navigation learns something no scenario shows yet.
    @Test
    func `Together they show everything navigation can`() async {
        let shown = await Self.played.value.values.reduce(into: Set<SimulationMoment>()) { shown, played in
            played.log.forEach { shown.formUnion($0) }
        }
        var known: [SimulationMoment] = [
            .twoTurns, .straight, .turnAround, .newPath, .late, .platformChange, .boardNow, .funicular, .tight,
            .nextStop, .staysOn, .countsByClock, .searching, .noOffer(.cancelled), .getOff, .appClosed, .appReopened,
        ]
        known += NavigationState.Phase.allCases.map { .phase($0) }
        known += NavigationProblem.Kind.allCases.flatMap { [.problem($0), .offer($0)] }
        known += WalkTurn.Kind.allCases.map { .turn($0) }
        known += NavigationInstruction.Notice.allCases.map { .notice($0) }
        known += NavigationAlert.Kind.allCases.map { .alert($0) }
        known += SimulationTap.allCases.map { .tap($0) }
        known += SimulationScreen.allCases.map { .screen($0) }
        let missing = known.filter { !shown.contains($0) }
        #expect(missing.isEmpty)
    }

    @Test
    func `The rider's own saved trip stays as it is`() async {
        let file = NavigationTripStore.standard.url
        let before = try? Data(contentsOf: file)
        _ = await Self.play(SimulationScenario.all[0])
        #expect((try? Data(contentsOf: file)) == before)
    }
}

/// The simulator stands in front of the real guidance.
@MainActor
struct NavigationSimulatorTests {
    private final class Guidance: NavigationGuiding {
        var state: NavigationState?
        let access = NavigationLocationAccess.full
        var started = 0
        var sent: [NavigationAction] = []
        var ended = 0
        func requestAccess() async -> NavigationLocationAccess { access }
        func start(_: RouteOption, usesLocation _: Bool) { started += 1 }
        func send(_ action: NavigationAction) { sent.append(action) }
        func end() { ended += 1 }
    }

    private let guidance = Guidance()
    private let model = NavigationModel()
    private let simulator: NavigationSimulator
    private let option = SimulatedTripBuilder(trip: .tramToCoque, start: NavigationFixtures.anchor).option

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: "NavigationSimulatorTests"))
        simulator = .init(
            guidance: guidance,
            model: model,
            preferences: AppPreferences(defaults: defaults),
            surroundings: .init()
        )
    }

    @Test
    func `A scenario runs beside the real guidance and leaves nothing behind`() throws {
        simulator.play(try #require(SimulationScenario.named("late")))
        #expect(simulator.playing?.id == "late")
        #expect(simulator.timetable != nil)
        #expect(model.isOnScreen)
        #expect(model.map?.simulatedRider?.coordinate != nil)
        simulator.send(.boarded)
        simulator.end()
        #expect(simulator.playing == nil)
        #expect(simulator.timetable == nil)
        #expect(!model.isActive)
        #expect(guidance.sent.isEmpty && guidance.started == 0 && guidance.ended == 0)
    }

    @Test
    func `Nothing is simulated during a real trip`() throws {
        guidance.state = NavigationEngine.start(option, at: NavigationFixtures.anchor)?.state
        simulator.play(try #require(SimulationScenario.named("late")))
        simulator.playAll()
        #expect(simulator.playing == nil)
        simulator.send(.boarded)
        simulator.end()
        #expect(guidance.sent == [.boarded])
        #expect(guidance.ended == 1)
    }

    @Test
    func `Starting a real route ends the simulation`() throws {
        simulator.play(try #require(SimulationScenario.named("late")))
        simulator.start(option, usesLocation: true)
        #expect(simulator.playing == nil)
        #expect(guidance.started == 1)
    }

    @Test
    func `Play all goes through the list and ends after the last one`() {
        simulator.playAll()
        #expect(simulator.progress == "1 of \(SimulationScenario.all.count)")
        for scenario in SimulationScenario.all.dropFirst() {
            simulator.next()
            #expect(simulator.playing?.id == scenario.id)
        }
        simulator.next()
        #expect(simulator.playing == nil)
        #expect(!simulator.playsAll)
    }
}

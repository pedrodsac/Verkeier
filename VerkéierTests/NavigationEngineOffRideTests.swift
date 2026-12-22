import Foundation
import Testing

@testable import Verkeier

/// The rider got off too early, or sits in another vehicle.
@Suite("Navigation without the right vehicle")
struct NavigationEngineOffRideTests {
    private typealias Fixtures = NavigationFixtures

    private static let route = Fixtures.option([
        Fixtures.firstWalk, Fixtures.drawnTram, Fixtures.change, Fixtures.bus, Fixtures.lastWalk,
    ])

    private func waiting(_ option: RouteOption = route, until time: TimeInterval = 440) -> NavigationPlayer {
        var player = NavigationPlayer(option)
        player.walkToTram()
        player.stand(at: (-200, 100), until: time)
        #expect(player.state.phase == .waiting)
        return player
    }

    private func riding() -> NavigationPlayer {
        var player = NavigationPlayer(Self.route)
        player.boardTram()
        #expect(player.state.phase == .riding)
        return player
    }

    private func seconds(_ player: NavigationPlayer) -> TimeInterval {
        player.now.timeIntervalSince(Fixtures.anchor)
    }

    // MARK: Another vehicle

    @Test func leavingInAnotherVehicleSaysGetOff() throws {
        var player = waiting()
        player.move(from: (-200, 100), to: (-200, 700), speed: 10)
        let problem = try #require(player.state.problem)
        #expect(problem.kind == .otherVehicle)
        #expect(problem.subject == "T1")
        #expect(problem.search == .postponed)
        #expect(player.state.phase == .waiting)
        #expect(player.searches.isEmpty)
        #expect(player.alerts.filter { $0.kind == .problems }.count == 1)
        #expect(player.state.locationDemand(at: player.now)?.distance == 0)
    }

    @Test func theSearchStartsWhereTheRiderGetsOff() throws {
        var player = waiting()
        player.move(from: (-200, 100), to: (-200, 700), speed: 10)
        player.stand(at: (-200, 700), until: seconds(player) + 9)
        #expect(player.searches.isEmpty)
        player.stand(at: (-200, 700), until: seconds(player) + 5)
        let search = try #require(player.searches.first)
        #expect(player.state.problem?.search == .searching)
        #expect(player.searches.count == 1)
        #expect(search.stepIndex == 1)
        #expect(search.departure == player.now.addingTimeInterval(-3))
        #expect(PathGeometry.meters(from: .init(search.origin), to: Fixtures.point(-200, 700)) < 5)
        // The tram has not come yet, so it is still a way to get there.
        #expect(search.excludedRuns.isEmpty)
    }

    /// Standing at a light is not getting off.
    @Test func drivingOnTakesTheSearchBack() throws {
        var player = waiting()
        player.move(from: (-200, 100), to: (-200, 700), speed: 10)
        player.stand(at: (-200, 700), until: seconds(player) + 12)
        player.move(from: (-200, 700), to: (-200, 950), speed: 10)
        let id = try #require(player.state.problem?.id)
        #expect(player.state.problem?.search == .postponed)
        // The answer for the place they have left comes too late.
        player.send(.alternative(nil, problemID: id))
        #expect(player.state.problem?.search == .postponed)
        player.stand(at: (-200, 950), until: seconds(player) + 12)
        #expect(player.searches.count == 2)
    }

    @Test(arguments: [
        // The same line, the wrong way.
        ((-200.0, 100.0), (400.0, 100.0), true),
        // The next street, because of roadworks.
        ((-200.0, 250.0), (-900.0, 250.0), false),
        // Not for long enough.
        ((-200.0, 100.0), (-200.0, 420.0), false),
    ])
    func onlyFarFromTheLineCounts(from start: (Double, Double), to end: (Double, Double), isNoticed: Bool) {
        var player = waiting()
        player.move(from: start, to: end, speed: 10)
        #expect((player.state.problem?.kind == .otherVehicle) == isNoticed)
    }

    /// Without a shape the line is straight, and the right vehicle far away from it.
    @Test func aLineWithoutAShapeProvesNothing() {
        var player = waiting(Fixtures.route)
        player.move(from: (-200, 100), to: (-200, 900), speed: 10)
        #expect(player.state.problem == nil)
    }

    @Test func anotherVehicleOnTheSameStreetIsNoticedWhereItTurns() {
        var player = riding()
        player.move(from: (-500, 100), to: (-1_000, 100), speed: 12)
        #expect(player.state.problem == nil)
        player.move(from: (-1_000, 100), to: (-1_000, 700), speed: 12)
        #expect(player.state.problem?.kind == .otherVehicle)
        #expect(player.state.phase == .riding)
        // The clock no longer counts stops the rider does not pass.
        let passed = player.state.ride.passedStop
        player.stand(at: (-1_000, 700), until: 1_100)
        #expect(player.state.ride.passedStop == passed)
        #expect(player.state.phase == .riding)
        #expect(!player.alerts.contains { $0.kind == .yourStop })
        #expect(player.searches.last?.stepIndex == 1)
    }

    @Test func passingTheLastStopIsNotAnotherVehicle() {
        var player = riding()
        player.move(from: (-500, 100), to: (-3_000, 100), speed: 12)
        #expect(player.state.problem == nil)
    }

    @Test func walkingBackToTheStopEndsTheProblem() {
        var player = waiting(until: 300)
        player.move(from: (-200, 100), to: (-200, 600), speed: 10)
        #expect(player.state.problem != nil)
        player.move(from: (-200, 600), to: (-200, 215), speed: 1.5)
        #expect(player.state.problem == nil)
        #expect(player.state.phase == .waiting)
    }

    @Test func theRideThatLeftMeanwhileIsNoSecondProblem() {
        var player = waiting(until: 480)
        player.move(from: (-200, 100), to: (-200, 700), speed: 10)
        player.stand(at: (-200, 700), until: 1_000)
        #expect(player.state.problem?.kind == .otherVehicle)
        #expect(player.alerts.filter { $0.kind == .problems }.count == 1)
    }

    @Test func theRiderCanSayThatItIsTheRightOne() throws {
        var player = waiting(until: 480)
        player.move(from: (-200, 100), to: (-200, 700), speed: 10)
        let id = try #require(player.state.problem?.id)
        player.send(.action(.keepRoute(problemID: id)))
        #expect(player.state.phase == .riding)
        #expect(player.state.problem == nil)
        player.move(from: (-200, 700), to: (-800, 700), speed: 10)
        #expect(player.state.problem == nil)
        #expect(player.state.phase == .riding)
    }

    // MARK: Off too early

    /// Off at Hamilius instead of Luxexpo, then on foot.
    private func offAtHamilius(to end: (Double, Double)) -> NavigationPlayer {
        var player = riding()
        player.move(from: (-500, 100), to: (-800, 100), speed: 12)
        player.stand(at: (-800, 100), until: seconds(player) + 8)
        player.move(from: (-800, 100), to: end, speed: 1.4)
        return player
    }

    @Test(arguments: [(-800.0, 260.0), (-960.0, 100.0)])
    func walkingAwayFromAnEarlierStopIsNoticed(end: (Double, Double)) throws {
        let player = offAtHamilius(to: end)
        let problem = try #require(player.state.problem)
        #expect(problem.kind == .leftEarly)
        #expect(problem.place == "Luxexpo")
        #expect(player.alerts.filter { $0.kind == .problems }.count == 1)
        let search = try #require(player.searches.first)
        #expect(search.stepIndex == 1)
        #expect(search.excludedRuns == [Fixtures.tram.tripInstance!])
        #expect(PathGeometry.meters(from: .init(search.origin), to: Fixtures.point(-800, 100)) > 90)
    }

    @Test func aFewStepsAreNotEnough() {
        #expect(offAtHamilius(to: (-880, 100)).state.problem == nil)
    }

    @Test func aTrafficJamIsNotOnFoot() {
        var player = riding()
        player.move(from: (-500, 100), to: (-800, 100), speed: 12)
        // Ten minutes for 200 m, then a few metres at a time.
        player.move(from: (-800, 100), to: (-1_000, 100), speed: 0.35)
        #expect(player.state.problem?.kind.isOffRide != true)
        for step in 0..<10 {
            let start = -1_000 - Double(step) * 30
            player.move(from: (start, 100), to: (start - 30, 100), speed: 5)
            player.stand(at: (start - 30, 100), until: seconds(player) + 20)
        }
        // By now the bus after it is lost, but nobody got off.
        #expect(player.state.problem?.kind.isOffRide != true)
    }

    @Test func gettingOffBetweenStopsShowsAwayFromTheLine() {
        var player = riding()
        player.move(from: (-500, 100), to: (-1_150, 100), speed: 12)
        player.move(from: (-1_150, 100), to: (-1_300, 100), speed: 1.4)
        #expect(player.state.problem == nil)
        player.move(from: (-1_300, 100), to: (-1_300, 180), speed: 1.4)
        #expect(player.state.problem?.kind == .leftEarly)
    }

    @Test func theNextTramEndsTheProblem() {
        var player = offAtHamilius(to: (-960, 100))
        #expect(player.state.problem != nil)
        player.move(from: (-960, 100), to: (-800, 100), speed: 1.4)
        player.stand(at: (-800, 100), until: seconds(player) + 60)
        player.move(from: (-800, 100), to: (-1_000, 100), speed: 12)
        #expect(player.state.problem == nil)
        #expect(player.state.phase == .riding)
        player.move(from: (-1_000, 100), to: (-1_600, 100), speed: 12)
        #expect(player.alerts.filter { $0.kind == .yourStop }.count == 1)
    }

    @Test func walkingTheRestEndsTheRideWithoutMoreAlerts() {
        var player = offAtHamilius(to: (-2_290, 100))
        #expect(player.state.phase == .walking)
        #expect(player.state.stepIndex == 2)
        #expect(player.state.problem?.kind != .leftEarly)
        #expect(!player.alerts.contains { $0.kind == .yourStop })
        player.send(.tick)
        #expect(player.state.phase == .walking)
    }

    @Test func aNewRouteReplacesTheRide() throws {
        var player = offAtHamilius(to: (-960, 100))
        let id = try #require(player.state.problem?.id)
        let walk = Fixtures.walk(
            "walk-new",
            [(-960, 100), (-2_200, 100), (-2_200, -2_320)],
            from: "Hamilius",
            to: "Rue de Luxembourg",
            departs: 700,
            arrives: 3_700
        )
        let alternative = NavigationAlternative(
            id: "on-foot",
            change: .route(Fixtures.option([walk], id: "new"), stepIndex: 1),
            arrival: Fixtures.at(3_700),
            delay: 1_720
        )
        player.send(.alternative(alternative, problemID: id))
        player.send(.action(.takeAlternative(id: "on-foot")))
        #expect(player.state.problem == nil)
        #expect(player.state.phase == .walking)
        #expect(player.state.trip.steps.count == 2)
    }

    /// "I'm on board" by mistake, then away from the stop.
    @Test func walkingAwayFromTheFirstStopMeansNotOnBoard() {
        var player = waiting()
        player.send(.action(.boarded))
        player.move(from: (-200, 100), to: (-200, 260), speed: 1.4)
        #expect(player.state.problem?.kind == .otherVehicle)
        #expect(player.state.problem?.search == .searching)
    }

    // MARK: Words

    @Test func theScreenSaysWhatToDo() throws {
        let composer = NavigationInstructionComposer(
            format: .init(locale: Locale(identifier: "en_LU"), timeZone: TimeZone(identifier: "Europe/Luxembourg")!)
        )
        var player = waiting()
        player.move(from: (-200, 100), to: (-200, 700), speed: 10)
        var instruction = composer.instruction(for: player.state, at: player.now)
        #expect(instruction.value == "Get off")
        #expect(instruction.sentence == "This isn't T1")
        #expect(instruction.tone == .act)
        var problem = composer.presentation(of: try #require(player.state.problem), in: player.state)
        #expect(problem.title == "You're not on T1")
        #expect(problem.message == "Get off at the next stop.")
        #expect(problem.keepTitle == "I'm on T1")
        #expect(problem.status == nil && !problem.isSearching)

        player.stand(at: (-200, 700), until: seconds(player) + 12)
        instruction = composer.instruction(for: player.state, at: player.now)
        #expect(instruction.isValueStruck)
        #expect(instruction.sentence == "You're not on T1")

        player = offAtHamilius(to: (-960, 100))
        instruction = composer.instruction(for: player.state, at: player.now)
        #expect(instruction.value == "2 stops")
        #expect(instruction.isValueStruck)
        problem = composer.presentation(of: try #require(player.state.problem), in: player.state)
        #expect(problem.title == "You got off too early")
        #expect(problem.message == "Your stop is Luxexpo.")
    }
}

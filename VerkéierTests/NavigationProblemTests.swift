import Foundation
import Testing
@testable import Verkeier

@Suite("Navigation when something goes wrong")
struct NavigationProblemTests {
    private typealias Fixtures = NavigationFixtures

    private func seconds(_ player: NavigationPlayer) -> TimeInterval {
        player.now.timeIntervalSince(Fixtures.anchor)
    }

    /// T1 runs 8 minutes late, so bus 211 leaves first.
    private func missing() -> NavigationPlayer {
        var player = NavigationPlayer()
        player.boardTram()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 480, status: .delayed))))
        return player
    }

    @Test func aLostConnectionIsReportedOnceItLasts() throws {
        var player = missing()
        #expect(player.state.problem == nil)
        let start = seconds(player)
        player.move(from: (-500, 100), to: (-800, 100), speed: 7)
        player.stand(at: (-800, 100), until: start + 46)
        let problem = try #require(player.state.problem)
        #expect(problem.kind == .missedConnection)
        #expect(problem.subject == "211")
        #expect(player.alerts.filter { $0.kind == .problems }.count == 1)
        let search = try #require(player.searches.last)
        #expect(search.stepIndex == 2)
        #expect(search.departure == Fixtures.at(900 + 480))
        #expect(search.origin.name == "Luxexpo")
        #expect(search.excludedRuns == [Fixtures.bus.tripInstance!])
    }

    @Test func oneOddTimeIsForgotten() {
        var player = missing()
        player.move(from: (-500, 100), to: (-700, 100), speed: 7)
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 60))))
        player.stand(at: (-700, 100), until: seconds(player) + 60)
        #expect(player.state.problem == nil)
        #expect(player.searches.isEmpty)
    }

    @Test func aBetterTimeEndsTheProblem() {
        var player = missing()
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        #expect(player.state.problem != nil)
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0))))
        #expect(player.state.problem == nil)
    }

    @Test func keepingTheRouteSilencesTheProblemUntilItGetsWorse() throws {
        var player = missing()
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        let id = try #require(player.state.problem?.id)
        player.send(.action(.keepRoute(problemID: id)))
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        #expect(player.state.problem == nil)
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 600, status: .delayed))))
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        #expect(player.state.problem == nil)
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 780, status: .delayed))))
        #expect(player.state.problem?.id == id)
    }

    @Test func aCancelledRideIsReportedAtOnce() throws {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 50), speed: 1.4)
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0, status: .cancelled))))
        let problem = try #require(player.state.problem)
        #expect(problem.kind == .cancelled)
        #expect(problem.subject == "T1")
        let search = try #require(player.searches.last)
        #expect(search.stepIndex == 0)
        #expect(search.departure == player.now)
        #expect(search.excludedRuns == [Fixtures.tram.tripInstance!])
    }

    @Test func aRideCancelledLaterOnIsReportedToo() {
        var player = NavigationPlayer()
        player.boardTram()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.bus, by: 0, status: .cancelled))))
        #expect(player.state.problem?.subject == "211")
        #expect(player.searches.last?.stepIndex == 2)
    }

    // MARK: Switching

    private var alternative: NavigationAlternative {
        let other = Fixtures.ride(
            "other", line: "201", mode: .bus, headsign: "Junglinster",
            stops: [("Luxexpo, Gare routière", -2_300, -20), ("Op der Gare", -2_300, -2_400)],
            departs: 1_800, arrives: 2_400
        )
        return .init(
            id: "alternative",
            change: .route(Fixtures.option([Fixtures.change, other, Fixtures.lastWalk], id: "new"), stepIndex: 2),
            arrival: Fixtures.at(2_580),
            delay: 600
        )
    }

    @Test func takingTheAlternativeKeepsTheRideUnderWay() throws {
        var player = missing()
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        let id = try #require(player.state.problem?.id)
        player.send(.alternative(alternative, problemID: id))
        #expect(player.state.problem?.alternative?.id == "alternative")
        // An old button on the Lock Screen does nothing.
        player.send(.action(.takeAlternative(id: "older")))
        #expect(player.state.problem != nil)

        player.send(.action(.takeAlternative(id: "alternative")))
        #expect(player.state.problem == nil)
        #expect(player.state.phase == .riding)
        #expect(player.state.trip.steps.count == 5)
        #expect(player.state.trip.steps[3].ride?.lineName == "201")
        #expect(player.state.trip.option.plan.legs.map(\.id) == ["tram", "walk-2", "other", "walk-3"])
        #expect(player.state.trip.option.mapOverlay != nil)
        // Live times for the old route no longer fit.
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0))))
        #expect(player.state.trip.steps[3].ride?.lineName == "201")
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        #expect(player.state.problem == nil)
    }

    @Test func anAnswerForAnotherProblemIsDropped() {
        var player = missing()
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        player.send(.alternative(alternative, problemID: "something-else"))
        #expect(player.state.problem?.search == .searching)
    }

    @Test func nothingFoundIsSaid() throws {
        var player = missing()
        player.stand(at: (-500, 100), until: seconds(player) + 60)
        let id = try #require(player.state.problem?.id)
        player.send(.alternative(nil, problemID: id))
        #expect(player.state.problem?.search == .nothingFound)
    }

    @Test func walkingTooSlowlyLosesTheFirstRide() {
        var player = NavigationPlayer(at: 400)
        player.move(from: (0, 0), to: (0, 20), speed: 0.4)
        #expect(player.state.problem?.kind == .missedConnection)
        #expect(player.state.problem?.subject == "T1")
        #expect(player.searches.last?.stepIndex == 0)
    }

    @Test func timeToSpareFollowsTheWalkAndTheLiveTimes() throws {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 100), speed: 1.4)
        let spare = try #require(player.state.spareTime(at: player.now))
        // 200 m left at 1.2 m/s, from about 72 seconds in.
        #expect(abs(spare - (480 - 72 - 167)) < 8)
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 120, status: .delayed))))
        #expect(abs(try #require(player.state.spareTime(at: player.now)) - spare - 120) < 1)
        #expect(player.state.arrival(at: player.now) == Fixtures.at(1_980))
    }
}

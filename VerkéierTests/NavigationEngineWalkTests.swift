import Foundation
import Testing
@testable import Verkeier

@Suite("Navigation on foot")
struct NavigationEngineWalkTests {
    private typealias Fixtures = NavigationFixtures

    @Test func wholeTripGoesThroughEveryStep() {
        var player = NavigationPlayer()
        player.boardTram()
        player.move(from: (-500, 100), to: (-2_290, 100), speed: 12)
        player.stand(at: (-2_300, 100), until: 900)
        player.move(from: (-2_300, 100), to: (-2_300, -20), speed: 1.4)
        player.stand(at: (-2_300, -20), until: 1_200)
        player.move(from: (-2_300, -20), to: (-2_300, -2_395), speed: 14)
        player.stand(at: (-2_300, -2_400), until: 1_500)
        player.move(from: (-2_300, -2_400), to: (-2_200, -2_400), speed: 1.4)
        player.move(from: (-2_200, -2_400), to: (-2_200, -2_320), speed: 1.4)

        #expect(
            player.phases == [
                "0 walking", "1 waiting", "1 riding", "2 walking", "3 waiting", "3 riding", "4 walking", "5 arrived",
            ]
        )
        #expect(player.state.problem == nil)
        #expect(player.searches.isEmpty)
        #expect(Set(player.alerts.map(\.id)).count == player.alerts.count)
        #expect(player.alerts.map(\.kind) == [.turns, .boarding, .yourStop, .boarding, .yourStop, .turns])
        #expect(player.state.arrivedAt != nil)
        // Only what was walked counts, not the rides.
        #expect((350...650).contains(player.state.walkedDistance))

        player.wait(until: 2_400)
        #expect(player.isFinished)
    }

    @Test func announcesATurnTwentyFiveMetresBefore() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 72), speed: 1.4)
        #expect(player.alerts.isEmpty)
        player.move(from: (0, 72), to: (0, 80), speed: 1.4)
        #expect(player.alerts.map(\.kind) == [.turns])
    }

    @Test func quickTurnsAreAnnouncedOnce() {
        var player = NavigationPlayer()
        player.paths = { origin, _ in
            NavigationFixtures.guidance([
                RouteMapCoordinate(origin), Fixtures.point(0, 100), Fixtures.point(-20, 100), Fixtures.point(-20, 300),
            ])
        }
        player.move(from: (0, 0), to: (0, 100), speed: 1.4)
        player.move(from: (0, 100), to: (-20, 100), speed: 1.4)
        player.move(from: (-20, 100), to: (-20, 140), speed: 1.4)
        #expect(player.alerts.count == 1)
    }

    @Test func leavingThePathAsksForANewOne() throws {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 100), speed: 1.4)
        let loads = player.loads
        // Straight on instead of left.
        player.move(from: (0, 100), to: (0, 145), speed: 1.4)
        #expect(player.loads == loads)
        player.move(from: (0, 145), to: (0, 160), speed: 1.4)
        #expect(player.loads == loads + 1)
        let until = try #require(player.state.newPathUntil).timeIntervalSince(Fixtures.anchor)
        player.stand(at: (0, 160), until: until)
        #expect(player.state.newPathUntil == nil)
    }

    @Test func aPoorPositionDoesNotCountAsLeavingThePath() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 50), speed: 1.4)
        let loads = player.loads
        player.accuracy = 60
        player.move(from: (70, 50), to: (70, 80), speed: 1.4)
        #expect(player.loads == loads)
    }

    @Test func oneOddPositionIsIgnored() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 50), speed: 1.4)
        let loads = player.loads
        player.fix((120, 50))
        player.fix((120, 50))
        player.move(from: (0, 52), to: (0, 60), speed: 1.4)
        #expect(player.loads == loads)
        #expect(player.state.guide.offPathFixes == 0)
    }

    @Test func aFailedNewPathKeepsTheOldOneAndTriesAgain() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 100), speed: 1.4)
        let old = player.state.guide.guidance
        player.paths = { _, _ in nil }
        player.move(from: (0, 100), to: (0, 175), speed: 1.4)
        let loads = player.loads
        #expect(player.state.guide.guidance == old)
        player.stand(at: (0, 200), until: player.now.timeIntervalSince(Fixtures.anchor) + 12)
        #expect(player.loads > loads)
    }

    @Test func aLateAnswerForAnOldPathIsDropped() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 40), speed: 1.4)
        let current = player.state.guide.guidance
        player.send(.path(Fixtures.guidance([Fixtures.point(0, 0), Fixtures.point(500, 0)]), number: 1))
        #expect(player.state.guide.guidance == current)
    }

    @Test func walkingTheWrongWaySaysTurnAround() {
        var player = NavigationPlayer()
        player.fix((0, 0))
        player.move(from: (0, 0), to: (0, -10), speed: 1.4)
        #expect(player.state.guide.isFacingAway)
        player.move(from: (0, -10), to: (0, 6), speed: 1.4)
        #expect(!player.state.guide.isFacingAway)
    }

    @Test func weakSignalComesFromPoorAccuracyOrSilence() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 40), speed: 1.4)
        #expect(player.state.location == .good)
        let along = player.state.guide.along
        player.accuracy = 80
        player.fix((0, 60))
        #expect(player.state.location == .weak)
        #expect(player.state.guide.along == along)
        player.accuracy = 8
        player.fix((0, 45))
        #expect(player.state.location == .good)
        player.wait(until: player.now.timeIntervalSince(Fixtures.anchor) + 16)
        #expect(player.state.location == .weak)
    }

    @Test func aWalkEndsCloseToTheStop() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 100), speed: 1.4)
        player.move(from: (0, 100), to: (-160, 100), speed: 1.4)
        #expect(player.state.phase == .walking)
        player.move(from: (-160, 100), to: (-168, 100), speed: 1.4)
        #expect(player.state.phase == .waiting)
    }

    @Test func startingAtTheStopWaitsAtOnce() {
        var player = NavigationPlayer(Fixtures.option([Fixtures.tram, Fixtures.change]), at: 200)
        #expect(player.state.phase == .walking)
        player.fix((-205, 105))
        #expect(player.state.phase == .waiting)
        #expect(player.state.stepIndex == 1)
    }

    @Test func startingAwayFromTheStopWalksThere() {
        var player = NavigationPlayer(Fixtures.option([Fixtures.tram, Fixtures.change]), at: 200)
        player.fix((0, 100))
        #expect(player.state.phase == .walking)
        #expect(player.state.guide.guidance.map { (190...210).contains($0.path.length) } == true)
    }

    @Test func withoutLocationButtonsMoveForwardAndBack() {
        var player = NavigationPlayer(Fixtures.option([Fixtures.tram, Fixtures.change]), at: 200)
        player.send(.locationAvailable(false))
        #expect(player.state.phase == .waiting)
        player.send(.action(.next))
        #expect(player.state.phase == .riding)
        player.send(.action(.back))
        #expect(player.state.phase == .waiting)
        player.send(.action(.next))
        player.send(.action(.next))
        #expect(player.state.phase == .walking)
        player.send(.action(.back))
        #expect(player.state.phase == .riding)
        player.send(.action(.next))
        player.send(.action(.next))
        #expect(player.state.phase == .arrived)
    }

    @Test func anAbandonedTripEndsAnHourAfterItsArrival() {
        var player = NavigationPlayer(Fixtures.option([Fixtures.firstWalk]))
        player.move(from: (0, 0), to: (0, 40), speed: 1.4)
        player.wait(until: 300 + 3_599)
        #expect(!player.isFinished)
        player.wait(until: 300 + 3_601)
        #expect(player.isFinished)
    }

    @Test func aTripContinuesAfterARelaunch() throws {
        var player = NavigationPlayer()
        player.boardTram()
        player.move(from: (-500, 100), to: (-900, 100), speed: 12)
        let data = try JSONEncoder().encode(player.state)
        let saved = try JSONDecoder().decode(NavigationState.self, from: data)
        #expect(saved == player.state)

        var resumed = try NavigationPlayer(resuming: saved, at: 600)
        #expect(resumed.state.phase == .riding)
        #expect(resumed.state.location == .searching)
        resumed.move(from: (-1_400, 100), to: (-1_560, 100), speed: 12)
        #expect(resumed.state.ride.passedStop == 2)
        #expect(resumed.alerts.filter { $0.kind == .boarding }.isEmpty)
        #expect(throws: (any Error).self) { try NavigationPlayer(resuming: saved, at: 1_980 + 3_600) }
    }
}

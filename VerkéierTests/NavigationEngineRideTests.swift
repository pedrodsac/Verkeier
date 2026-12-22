import Foundation
import Testing
@testable import Verkeier

@Suite("Navigation on board")
struct NavigationEngineRideTests {
    private typealias Fixtures = NavigationFixtures

    // MARK: Boarding

    private func waiting() -> NavigationPlayer {
        var player = NavigationPlayer()
        player.walkToTram()
        #expect(player.state.phase == .waiting)
        return player
    }

    @Test func boardNowIsAnnouncedAMinuteBeforeAndOnce() {
        var player = waiting()
        player.stand(at: (-200, 100), until: 419)
        #expect(!player.alerts.contains { $0.kind == .boarding })
        player.stand(at: (-200, 100), until: 500)
        #expect(player.alerts.filter { $0.kind == .boarding }.count == 1)
    }

    @Test func movingFastAlongTheLineMeansOnBoard() {
        var player = waiting()
        player.stand(at: (-200, 100), until: 480)
        player.move(from: (-200, 100), to: (-319, 100), speed: 10)
        #expect(player.state.phase == .waiting)
        player.move(from: (-319, 100), to: (-360, 100), speed: 10)
        #expect(player.state.phase == .riding)
    }

    @Test(arguments: [
        // Too early for this departure.
        (300.0, (-200.0, 100.0), (-600.0, 100.0), 10.0),
        // Walking along the line.
        (480.0, (-200.0, 100.0), (-400.0, 100.0), 1.4),
        // Fast, but away from the line.
        (480.0, (-200.0, 100.0), (-200.0, 500.0), 10.0),
        // Fast on the line, the wrong way.
        (480.0, (-200.0, 100.0), (200.0, 100.0), 10.0),
    ])
    func otherMovementIsNotBoarding(
        time: TimeInterval,
        from start: (Double, Double),
        to end: (Double, Double),
        speed: Double
    ) {
        var player = waiting()
        player.stand(at: (-200, 100), until: time)
        player.move(from: start, to: end, speed: speed)
        #expect(player.state.phase == .waiting)
    }

    /// A bus in traffic stays below the speed that proves it at once.
    @Test func aSlowVehicleIsNoticedBeforeItCountsAsMissed() {
        var player = NavigationPlayer()
        player.walkToTram()
        player.stand(at: (-200, 100), until: 490)
        player.move(from: (-200, 100), to: (-560, 100), speed: 3)
        #expect(player.state.phase == .riding)
        #expect(player.state.problem == nil)
    }

    @Test func walkingAlongTheLineIsNotRiding() {
        var player = NavigationPlayer()
        player.walkToTram()
        player.stand(at: (-200, 100), until: 490)
        player.move(from: (-200, 100), to: (-900, 100), speed: 1.7)
        #expect(player.state.phase == .waiting)
    }

    @Test func boardingWorksWhenThePhoneReportsNoSpeed() {
        var player = waiting()
        player.stand(at: (-200, 100), until: 480)
        for step in 1...6 { player.fix((-200 - Double(step) * 80, 100), speed: nil) }
        #expect(player.state.phase == .riding)
    }

    @Test func theRiderCanSayTheyAreOnBoard() {
        var player = waiting()
        player.send(.action(.boarded))
        #expect(player.state.phase == .riding)
    }

    @Test func aRideThatLeftWithoutTheRiderIsAProblem() {
        var player = waiting()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0))))
        player.stand(at: (-200, 100), until: 599)
        #expect(player.state.problem == nil)
        player.stand(at: (-200, 100), until: 601)
        #expect(player.state.problem?.kind == .missedRide)
        #expect(player.searches.first?.stepIndex == 1)
        #expect(player.searches.first?.excludedRuns == [Fixtures.tram.tripInstance!])
    }

    @Test func withoutLiveTimesTheAppWaitsFiveMinutes() {
        var player = waiting()
        player.stand(at: (-200, 100), until: 779)
        #expect(player.state.problem?.kind != .missedRide)
        player.stand(at: (-200, 100), until: 781)
        #expect(player.state.problem?.kind == .missedRide)
    }

    @Test func aLaterLiveTimeEndsTheProblemAndAnnouncesAgain() {
        var player = waiting()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0))))
        player.stand(at: (-200, 100), until: 605)
        #expect(player.state.problem?.kind == .missedRide)
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 300))))
        #expect(player.state.problem == nil)
        player.stand(at: (-200, 100), until: 725)
        #expect(player.alerts.filter { $0.id == "board-tram" }.count == 2)
    }

    @Test func aPlatformChangeIsShownForAMinute() {
        var player = waiting()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0, platform: .some("2")))))
        #expect(player.state.platformChange?.old == "1")
        #expect(player.state.platformChange?.new == "2")
        #expect(player.alerts.filter { $0.kind == .boarding }.count == 1)
        player.stand(at: (-200, 100), until: player.now.timeIntervalSince(Fixtures.anchor) + 61)
        #expect(player.state.platformChange == nil)
    }

    // MARK: Without location

    @Test func theClockBoardsAndLeavesWithoutLocation() {
        var player = NavigationPlayer()
        player.send(.locationAvailable(false))
        player.send(.action(.next))
        player.wait(until: 509)
        #expect(player.state.phase == .waiting)
        player.wait(until: 511)
        #expect(player.state.phase == .riding)
        player.wait(until: 959)
        #expect(player.state.phase == .riding)
        #expect(player.state.ride.passedStop == 2)
        player.wait(until: 961)
        #expect(player.state.phase == .walking)
        #expect(player.alerts.map(\.kind) == [.boarding, .yourStop])
    }

    @Test func notOnBoardAfterTheDepartureOffersTheNextRide() {
        var player = NavigationPlayer()
        player.send(.locationAvailable(false))
        player.send(.action(.next))
        player.wait(until: 520)
        #expect(player.state.phase == .riding)
        player.send(.action(.notOnBoard))
        #expect(player.state.phase == .waiting)
        #expect(player.state.problem?.kind == .missedRide)
        player.wait(until: 560)
        #expect(player.state.phase == .waiting)
    }

    @Test func aTunnelLetsTheClockCountStops() {
        var player = NavigationPlayer()
        player.boardTram()
        let passed = player.state.ride.passedStop
        player.accuracy = 400
        for time in stride(from: 510.0, to: 760, by: 1) { player.stand(at: (-500, 100), until: time) }
        #expect(passed == 0)
        #expect(player.state.ride.along == nil)
        // Coque is planned two thirds of the way through the ride.
        #expect(player.state.ride.passedStop == 1)
        player.stand(at: (-500, 100), until: 790)
        #expect(player.state.ride.passedStop == 2)
    }

    @Test func aPositionCorrectsTheClock() {
        var player = NavigationPlayer()
        player.boardTram()
        player.accuracy = 400
        for time in stride(from: 510.0, to: 830, by: 1) { player.stand(at: (-500, 100), until: time) }
        #expect(player.state.ride.passedStop == 2)
        #expect(player.state.ride.isStopNear)

        // The tram is late: it has not reached the first stop yet.
        player.accuracy = 8
        player.move(from: (-600, 100), to: (-700, 100), speed: 10)
        #expect(player.state.ride.passedStop == 0)
        #expect(!player.state.ride.isStopNear)

        player.move(from: (-700, 100), to: (-1_560, 100), speed: 12)
        #expect(player.state.ride.isStopNear)
        #expect(player.alerts.filter { $0.kind == .yourStop }.count == 2)
    }

    /// The last position is where the tunnel began. The walk begins at the stop.
    @Test func afterATunnelTheWalkBeginsAtTheStop() throws {
        var player = NavigationPlayer()
        player.boardTram()
        player.wait(until: 961)
        #expect(player.state.phase == .walking)
        #expect(player.lastLoad?.name == "Luxexpo")
        #expect(!player.state.guide.startsAtRider)
        // The first position starts it again from there.
        player.fix((-2_290, 60), speed: 1.2)
        let start = try #require(player.lastLoad)
        #expect(PathGeometry.meters(from: .init(start), to: Fixtures.point(-2_290, 60)) < 2)
        #expect(player.state.guide.startsAtRider)
    }

    @Test func withASignalTheWalkBeginsAtTheRider() {
        var player = NavigationPlayer()
        player.boardTram()
        player.send(.action(.gotOff))
        #expect(player.lastLoad?.name == nil)
        #expect(player.state.guide.startsAtRider)
    }

    // MARK: Riding

    @Test func stopsCountDownThirtyMetresAfterEachOne() {
        var player = NavigationPlayer()
        player.boardTram()
        player.move(from: (-500, 100), to: (-820, 100), speed: 5)
        #expect(player.state.ride.passedStop == 0)
        player.move(from: (-820, 100), to: (-835, 100), speed: 5)
        #expect(player.state.ride.passedStop == 1)
    }

    @Test func getOffIsAnnouncedAfterTheStopBefore() {
        var player = NavigationPlayer()
        player.boardTram()
        player.move(from: (-500, 100), to: (-1_520, 100), speed: 12)
        #expect(!player.state.ride.isStopNear)
        player.move(from: (-1_520, 100), to: (-1_560, 100), speed: 12)
        #expect(player.state.ride.isStopNear)
        #expect(player.alerts.filter { $0.kind == .yourStop }.count == 1)
    }

    @Test func onALongGapItIsAnnouncedLater() {
        let train = Fixtures.ride(
            "train", line: "RE", mode: .train, headsign: "Troisvierges",
            stops: [("Metz", -200, 100), ("Mersch", -12_200, 100)],
            departs: 480, arrives: 960
        )
        var player = NavigationPlayer(Fixtures.option([Fixtures.firstWalk, train]))
        player.walkToTram()
        player.stand(at: (-200, 100), until: 480)
        player.move(from: (-200, 100), to: (-10_900, 100), speed: 25)
        #expect(!player.state.ride.isStopNear)
        player.move(from: (-10_900, 100), to: (-11_100, 100), speed: 25)
        #expect(player.state.ride.isStopNear)
    }

    @Test func stoppingAtTheStopMeansOff() {
        var player = NavigationPlayer()
        player.boardTram()
        player.move(from: (-500, 100), to: (-2_250, 100), speed: 12)
        #expect(player.state.phase == .riding)
        player.fix((-2_270, 100), speed: 1)
        #expect(player.state.phase == .walking)
        #expect(player.state.stepIndex == 2)
    }

    @Test func theRiderCanSayTheyGotOff() {
        var player = NavigationPlayer()
        player.boardTram()
        player.send(.action(.gotOff))
        #expect(player.state.phase == .walking)
    }

    @Test func aBusThatChangesItsNumberIsOneRide() throws {
        let first = Fixtures.ride(
            "seven", line: "7", mode: .bus, headsign: "Kirchberg",
            stops: [("Metz", -200, 100), ("Poutty Stein", -1_000, 100)], departs: 480, arrives: 600
        )
        var second = Fixtures.ride(
            "twentyfive", line: "25", mode: .bus, headsign: "Bridel",
            stops: [("Poutty Stein", -1_000, 100), ("Findel", -1_600, 100), ("Adenauer", -2_300, 100)],
            departs: 600, arrives: 900
        )
        second.continuesInSeatFromTripID = first.tripId
        var player = NavigationPlayer(Fixtures.option([Fixtures.firstWalk, first, second, Fixtures.change]))
        #expect(player.state.trip.steps.count == 3)
        player.walkToTram()
        let ride = try #require(player.state.step?.ride)
        #expect(ride.stops.map(\.name) == ["Metz", "Poutty Stein", "Findel", "Adenauer"])
        #expect(ride.stopsLeft(afterPassing: 0) == 3)
        #expect(ride.numberChange(after: 0)?.stopIndex == 1)
        #expect(ride.numberChange(after: 0)?.leg.navigationLineName == "25")
        #expect(ride.numberChange(after: 1) == nil)
        #expect(ride.leg(afterPassing: 0).navigationLineName == "7")
        #expect(ride.leg(afterPassing: 1).navigationLineName == "25")
        player.stand(at: (-200, 100), until: 480)
        player.move(from: (-200, 100), to: (-2_260, 100), speed: 12)
        player.fix((-2_290, 100), speed: 0)
        #expect(player.phases.suffix(2) == ["1 riding", "2 walking"])
    }

    // MARK: Staying on

    private func ridingWithDetails() -> NavigationPlayer {
        var player = NavigationPlayer()
        player.boardTram()
        player.send(
            .details(
                .init(
                    stopTimes: [480, 600, 750, 900].map { Fixtures.at($0) },
                    onwardStops: [
                        .init(
                            name: "Héienhaff", coordinate: Fixtures.point(-3_300, 100), along: 1_000, legIndex: 0,
                            time: Fixtures.at(1_020)
                        )
                    ],
                    onwardPath: PathGeometry([Fixtures.point(-2_300, 100), Fixtures.point(-3_300, 100)])
                ),
                stepIndex: 1
            )
        )
        return player
    }

    @Test func passingTheStopOffersTheWayBack() throws {
        var player = ridingWithDetails()
        player.move(from: (-500, 100), to: (-2_440, 100), speed: 12)
        #expect(player.state.problem == nil)
        player.move(from: (-2_440, 100), to: (-2_520, 100), speed: 12)
        let problem = try #require(player.state.problem)
        #expect(problem.kind == .passedStop)
        #expect(problem.place == "Luxexpo")
        #expect(player.state.step?.ride?.alightingStop.name == "Héienhaff")
        #expect(player.state.ride.isStopNear)
        let search = try #require(player.searches.last)
        #expect(search.stepIndex == 2)
        #expect(search.departure == Fixtures.at(1_020))

        // Getting off at the later stop ends the problem.
        player.move(from: (-2_520, 100), to: (-3_270, 100), speed: 12)
        player.fix((-3_300, 100), speed: 0)
        #expect(player.state.phase == .walking)
        #expect(player.state.problem == nil)
    }

    /// Live times know the planned stop, not the later one.
    @Test func liveTimesLeaveTheLaterStopAlone() {
        var player = ridingWithDetails()
        player.move(from: (-500, 100), to: (-2_520, 100), speed: 12)
        #expect(player.state.step?.ride?.arrival == Fixtures.at(1_020))
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 60))))
        #expect(player.state.step?.ride?.arrival == Fixtures.at(1_020))
        #expect(player.state.step?.ride?.alightingStop.time == Fixtures.at(1_020))
    }

    @Test func stayingOnIsNoticedAfterTheStopToo() {
        var player = ridingWithDetails()
        player.move(from: (-500, 100), to: (-2_270, 100), speed: 12)
        player.fix((-2_298, 100), speed: 0)
        #expect(player.state.phase == .walking)
        player.move(from: (-2_300, 100), to: (-2_500, 100), speed: 12)
        #expect(player.state.phase == .riding)
        #expect(player.state.problem?.kind == .passedStop)
    }

    @Test func notOnThisTramGoesBackToThePlan() {
        var player = ridingWithDetails()
        player.move(from: (-500, 100), to: (-2_520, 100), speed: 12)
        player.send(.action(.notOnBoard))
        #expect(player.state.phase == .walking)
        #expect(player.state.problem == nil)
        #expect(player.state.trip.steps[1].ride?.alightingStop.name == "Luxexpo")
        player.move(from: (-2_520, 100), to: (-2_700, 100), speed: 12)
        #expect(player.state.phase == .walking)
    }

    // MARK: Funicular

    @Test func theFunicularNeedsNoTimetable() {
        let funicular = RoutePlan.Leg(
            id: "funicular",
            mode: .funicular,
            transportKind: .transit,
            headsign: "Rout Bréck",
            origin: Fixtures.place("Pfaffenthal", -200, 100),
            destination: Fixtures.place("Rout Bréck", -200, 300),
            departureTime: Fixtures.at(300),
            arrivalTime: Fixtures.at(420),
            mapCoordinates: [Fixtures.point(-200, 100), Fixtures.point(-200, 300)]
        )
        var player = NavigationPlayer(Fixtures.option([Fixtures.firstWalk, funicular, Fixtures.change]))
        player.walkToTram()
        #expect(player.state.phase == .waiting)
        player.stand(at: (-200, 100), until: 900)
        #expect(player.state.phase == .waiting)
        #expect(player.state.problem == nil)
        player.move(from: (-200, 100), to: (-200, 280), speed: 5)
        #expect(player.state.phase == .walking)
        #expect(player.state.stepIndex == 2)
    }
}

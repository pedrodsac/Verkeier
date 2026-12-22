import Foundation
import Testing
@testable import Verkeier

@Suite("Navigation by bike")
struct NavigationEngineBikeTests {
    private typealias Fixtures = NavigationFixtures

    private func station(_ id: String, _ east: Double, _ north: Double, bikes: Int?, docks: Int?) -> BikeShareStation {
        .init(
            id: id, name: id, location: Fixtures.place(id, east, north), bikesAvailable: bikes, docksAvailable: docks
        )
    }

    private func route(docks: Int? = 5) -> RouteOption {
        let ride = RoutePlan.Leg(
            id: "bike-ride",
            mode: .bicycle,
            transportKind: .bikeShare,
            routeName: "vel’OH!",
            origin: Fixtures.place("Metz", -200, 100),
            destination: Fixtures.place("Philharmonie", -2_200, 100),
            departureTime: Fixtures.at(300),
            arrivalTime: Fixtures.at(780),
            mapCoordinates: [Fixtures.point(-200, 100), Fixtures.point(-2_200, 100)],
            bikeShareDetails: .init(
                pickupStation: station("Metz", -200, 100, bikes: 4, docks: 3),
                returnStation: station("Philharmonie", -2_200, 100, bikes: 2, docks: docks),
                isAvailabilityWarning: false
            )
        )
        let end = Fixtures.walk(
            "end", [(-2_200, 100), (-2_200, 250)], from: "Philharmonie", to: "Home", departs: 780, arrives: 900
        )
        return Fixtures.option([Fixtures.firstWalk, ride, end])
    }

    private func atStation(docks: Int? = 5) -> NavigationPlayer {
        var player = NavigationPlayer(route(docks: docks))
        player.walkToTram()
        #expect(player.state.phase == .takingBike)
        return player
    }

    @Test func aBikeRideStartsWithSpeedAndEndsStandingAtTheStation() {
        var player = atStation()
        player.move(from: (-200, 100), to: (-280, 100), speed: 4)
        #expect(player.state.phase == .takingBike)
        player.move(from: (-280, 100), to: (-320, 100), speed: 4)
        #expect(player.state.phase == .biking)
        player.move(from: (-320, 100), to: (-2_195, 100), speed: 5)
        player.stand(at: (-2_200, 100), until: player.now.timeIntervalSince(Fixtures.anchor) + 15)
        #expect(player.state.phase == .biking)
        player.stand(at: (-2_200, 100), until: player.now.timeIntervalSince(Fixtures.anchor) + 10)
        #expect(player.state.phase == .walking)
        #expect(player.state.stepIndex == 2)
        #expect(player.state.walkedDistance < 400)
    }

    @Test func walkingAwayIsNotTakingABike() {
        var player = atStation()
        player.move(from: (-200, 100), to: (-400, 100), speed: 1.5)
        #expect(player.state.phase == .takingBike)
    }

    @Test func buttonsTakeAndReturnTheBike() {
        var player = atStation()
        player.send(.action(.tookBike))
        #expect(player.state.phase == .biking)
        player.send(.action(.returnedBike))
        #expect(player.state.phase == .walking)
    }

    @Test func leavingTheLineAsksForABicyclePath() {
        var player = atStation()
        player.send(.action(.tookBike))
        player.move(from: (-200, 100), to: (-600, 100), speed: 5)
        let loads = player.loads
        player.move(from: (-600, 100), to: (-600, 210), speed: 5)
        #expect(player.loads == loads + 1)
    }

    @Test func onlyAReportedZeroMeansFull() throws {
        var player = atStation()
        player.send(.action(.tookBike))
        player.send(.stations([station("Philharmonie", -2_200, 100, bikes: 2, docks: nil)]))
        #expect(player.state.problem == nil)
        player.send(.stations([station("Philharmonie", -2_200, 100, bikes: 9, docks: 0)]))
        #expect(player.state.problem?.kind == .stationFull)
        #expect(player.alerts.contains { $0.kind == .problems })
        let search = try #require(player.searches.last)
        guard case let .station(full) = search.goal else {
            Issue.record("Expected a search for another station")
            return
        }
        #expect(full.id == "Philharmonie")

        let coque = station("Coque", -2_200, 900, bikes: 1, docks: 9)
        let path = PathGeometry([Fixtures.point(-300, 100), Fixtures.point(-2_200, 900)])
        player.send(
            .alternative(
                .init(
                    id: "coque",
                    change: .station(coque, path: path, duration: 500),
                    arrival: Fixtures.at(1_000),
                    delay: 100
                ),
                problemID: search.problemID
            )
        )
        player.send(.action(.takeAlternative(id: "coque")))
        #expect(player.state.problem == nil)
        #expect(player.state.phase == .biking)
        #expect(player.state.step?.bike?.dropoff.id == "Coque")
        #expect(player.state.guide.guidance?.path == path)
    }

    @Test(arguments: [
        ("14 - #00014-KNUEDLER", "Knuedler"),
        ("28 - #00028-CHARLY'S GARE", "Charly's Gare"),
        ("89 - #00089-PLACE THORN", "Place Thorn"),
        ("Philharmonie", "Philharmonie"),
    ])
    func stationNamesFitInASentence(_ name: String, _ short: String) {
        #expect(station(name, 0, 0, bikes: 1, docks: 1).shortName == short)
    }

    @Test func aFreeDockEndsTheProblem() {
        var player = atStation()
        player.send(.action(.tookBike))
        player.send(.stations([station("Philharmonie", -2_200, 100, bikes: 9, docks: 0)]))
        #expect(player.state.problem != nil)
        player.send(.stations([station("Philharmonie", -2_200, 100, bikes: 8, docks: 1)]))
        #expect(player.state.problem == nil)
    }
}

import Foundation
import Testing

@testable import Verkeier

@Suite("Watch route")
struct WatchRouteTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func walkingToTheStopCountsDownToTheRide() {
        let step = watchRoute().currentStep(at: at(2))
        #expect(step.kind == .walk)
        #expect(step.legIndex == 0)
        #expect(step.target == at(6))
        #expect(step.line?.lineName == "T1")
    }

    @Test func atTheStopTheRiderBoards() {
        let step = watchRoute().currentStep(at: at(5.5))
        #expect(step.kind == .board)
        #expect(step.legIndex == 1)
        #expect(step.target == at(6))
    }

    @Test func onTheRideTheStepCountsDownToGettingOff() {
        let step = watchRoute().currentStep(at: at(8))
        #expect(step.kind == .ride)
        #expect(step.target == at(14))
    }

    @Test func theLastWalkCountsDownToTheArrival() {
        let step = watchRoute().currentStep(at: at(15))
        #expect(step.kind == .walk)
        #expect(step.line == nil)
        #expect(step.target == at(17))
    }

    @Test func afterTheLastLegTheRouteHasArrived() {
        let route = watchRoute()
        #expect(route.currentStep(at: at(20)).kind == .arrive)
        #expect(route.endsAt == at(27))
        #expect(!route.hasEnded(at: at(26)))
        #expect(route.hasEnded(at: at(27)))
    }

    @Test func tramLegsMatchThePhoneLabels() {
        let tram = watchRoute().legs[1]
        #expect(tram.mode == .tram)
        #expect(tram.lineName == "T1")
        #expect(tram.originName == "Hamilius")
        #expect(tram.destinationName == "Luxexpo")
        #expect(tram.headsign == "Luxexpo")
        #expect(tram.platform == "2")
        #expect(tram.durationMinutes == 8)
    }

    @Test func walksHaveNoLineAndRoundUpToWholeMinutes() {
        var legs = activeRoute().option.plan.legs
        legs[0] = legs[0].replacingTimes(departure: at(1), arrival: at(1.25), liveStatus: nil)
        var route = activeRoute()
        route.option = route.option.replacingLegs(legs)
        let walk = WatchRoute(route).legs[0]
        #expect(walk.mode == .walk)
        #expect(walk.lineName == nil)
        #expect(walk.durationMinutes == 1)
    }

    @Test func cancelledRideIsADisruptionUntilItWouldHaveArrived() {
        var route = activeRoute()
        var legs = route.option.plan.legs
        legs[1] = legs[1].replacingTimes(departure: at(6), arrival: at(14), liveStatus: .cancelled)
        route.option = route.option.replacingLegs(legs)
        let watch = WatchRoute(route)
        #expect(watch.legs[1].isCancelled)
        #expect(watch.legs[1].delayMinutes == nil)
        #expect(watch.hasDisruption(at: anchor))
        #expect(!watch.hasDisruption(at: at(15)))
    }

    @Test func missedConnectionIsFlagged() {
        var route = activeRoute()
        var legs = route.option.plan.legs
        legs[1].transferWarning = ActiveRouteRealtimeMapper.connectionMissWarning
        route.option = route.option.replacingLegs(legs)
        #expect(WatchRoute(route).legs[1].isConnectionAtRisk)
    }

    @Test func routeWithoutARefreshIsStale() {
        let route = watchRoute()
        #expect(route.lastUpdated == nil)
        #expect(route.isStale(at: anchor))
    }

    @Test func payloadSurvivesTheApplicationContext() throws {
        var favourite = SharedFavouriteStop(id: "hamilius", name: "Luxembourg, Hamilius", locality: "Luxembourg")
        favourite.isTramStop = true
        favourite.liveStationID = "200405035"
        let payload = WatchSyncPayload(favourites: [favourite], route: watchRoute())
        let decoded = WatchSyncPayload(applicationContext: try payload.applicationContext())
        #expect(decoded == payload)
    }

    @Test func unreadableContextGivesNoPayload() {
        #expect(WatchSyncPayload(applicationContext: [:]) == nil)
        #expect(WatchSyncPayload(applicationContext: [WatchSyncPayload.contextKey: Data("{}".utf8)]) == nil)
    }

    // MARK: - Fixtures

    private func at(_ minutes: Double) -> Date { anchor.addingTimeInterval(minutes * 60) }

    private func watchRoute() -> WatchRoute { WatchRoute(activeRoute()) }

    private func activeRoute() -> ActiveRoute {
        let walkIn = RoutePlan.Leg(
            id: "walk-in",
            mode: .walking,
            transportKind: .walking,
            origin: .init(id: "home", name: "Home", latitude: 49.612, longitude: 6.13),
            destination: .init(id: "hamilius", name: "Hamilius", latitude: 49.611, longitude: 6.127),
            departureTime: at(1),
            arrivalTime: at(5)
        )
        let tram = RoutePlan.Leg(
            id: "tram",
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            headsign: "Luxembourg, Luxexpo",
            origin: .init(id: "hamilius", name: "Luxembourg, Hamilius", latitude: 49.611, longitude: 6.127),
            destination: .init(id: "luxexpo", name: "Luxembourg, Luxexpo", latitude: 49.633, longitude: 6.175),
            departureTime: at(6),
            arrivalTime: at(14),
            platform: "2"
        )
        let walkOut = RoutePlan.Leg(
            id: "walk-out",
            mode: .walking,
            transportKind: .walking,
            origin: .init(id: "luxexpo", name: "Luxexpo", latitude: 49.633, longitude: 6.175),
            destination: .init(id: "office", name: "Office", latitude: 49.634, longitude: 6.176),
            departureTime: at(14),
            arrivalTime: at(17)
        )
        let legs = [walkIn, tram, walkOut]
        return ActiveRoute(
            option: RouteOption(
                id: "route",
                plan: RoutePlan(
                    id: "route",
                    origin: walkIn.origin,
                    destination: walkOut.destination,
                    expectedTravelTime: nil,
                    distanceMeters: nil,
                    legs: legs,
                    dataSource: .local
                ),
                mapOverlay: nil
            ),
            originTitle: "Home",
            destinationTitle: "Office",
            startedAt: anchor
        )
    }
}

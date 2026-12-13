import Foundation
import Testing

@testable import Verkeier

@Suite("Active route steps")
struct ActiveRouteTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func beforeLeavingTheWalkSaysWhenToLeave() {
        let step = route().currentStep(at: anchor)
        #expect(step.kind == .walk)
        #expect(step.title == "Walk to Hamilius")
        #expect(step.detail?.hasPrefix("Leave by") == true)
        #expect(step.lineName == "T1")
        #expect(step.time == at(6))
        #expect(step.instruction == "Walk to")
        #expect(step.leaveBy == at(1))
    }

    @Test func duringTheWalkTheNextRideCountsDown() {
        let step = route().currentStep(at: at(2))
        #expect(step.kind == .walk)
        #expect(step.detail?.hasPrefix("T1 departs") == true)
        #expect(step.leaveBy == nil)
    }

    @Test func atTheStopTheRiderBoards() {
        let step = route().currentStep(at: at(5.5))
        #expect(step.kind == .board)
        #expect(step.title == "Board T1 at Hamilius")
        #expect(step.detail == "Toward Luxexpo · Platform 2")
        #expect(step.legIndex == 1)
        #expect(step.legCount == 3)
        #expect(step.instruction == "Toward Luxexpo · Platform 2")
        #expect(step.stopName == "Hamilius")
    }

    @Test func onTheRideTheStepIsWhereToGetOff() {
        let step = route().currentStep(at: at(8))
        #expect(step.kind == .ride)
        #expect(step.title == "Get off at Luxexpo")
        #expect(step.time == at(14))
    }

    @Test func afterTheLastLegTheRouteHasArrived() {
        let route = route()
        let step = route.currentStep(at: at(20))
        #expect(step.kind == .arrive)
        #expect(step.title == "Arrived at Luxexpo")
        #expect(step.instruction == "You have arrived")
    }

    @Test func routeEndsTenMinutesAfterTheFinalArrival() {
        let route = route()
        #expect(route.finalArrival == at(17))
        #expect(route.endsAt == at(27))
        #expect(!route.hasEnded(at: at(26)))
        #expect(route.hasEnded(at: at(27)))
    }

    @Test func cancelledUpcomingRideIsADisruption() {
        var route = route()
        var legs = route.option.plan.legs
        legs[1] = legs[1].replacingTimes(departure: at(6), arrival: at(14), liveStatus: .cancelled)
        route.option = route.option.replacingLegs(legs)
        #expect(route.hasDisruption(at: anchor))
        #expect(route.currentStep(at: at(5.5)).isCancelled)
        #expect(!route.hasDisruption(at: at(15)))
    }

    @Test func missedConnectionIsADisruption() {
        var route = route()
        var legs = route.option.plan.legs
        legs[1].transferWarning = ActiveRouteRealtimeMapper.connectionMissWarning
        route.option = route.option.replacingLegs(legs)
        #expect(route.currentStep(at: anchor).isDisrupted)
    }

    @Test func stopWithoutANameGetsAGenericLabel() {
        var tram = tram()
        tram = RoutePlan.Leg(
            id: tram.id,
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            origin: .init(latitude: 49.61, longitude: 6.12),
            destination: .init(latitude: 49.63, longitude: 6.17),
            departureTime: at(6),
            arrivalTime: at(14)
        )
        let route = ActiveRoute(
            option: option([tram]),
            originTitle: "Here",
            destinationTitle: "There",
            startedAt: anchor
        )
        #expect(route.currentStep(at: anchor).title == "Board T1 at the stop")
    }

    @Test func tramStopsDropTheirLocalityLikeTheTimeline() {
        let tram = RoutePlan.Leg(
            id: "tram",
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            headsign: "Luxembourg, Findel - Luxembourg Airport",
            origin: .init(id: "gare", name: "Luxembourg, Gare Centrale", latitude: 49.6, longitude: 6.13),
            destination: .init(
                id: "philharmonie",
                name: "Luxembourg, Philharmonie / Mudam",
                latitude: 49.62,
                longitude: 6.14
            ),
            departureTime: at(6),
            arrivalTime: at(14)
        )
        let bus = RoutePlan.Leg(
            id: "bus",
            mode: .bus,
            transportKind: .transit,
            routeName: "16",
            origin: .init(id: "gare-bus", name: "Luxembourg, Gare Centrale", latitude: 49.6, longitude: 6.13),
            destination: .init(id: "kirchberg", name: "Luxembourg, Kirchberg", latitude: 49.63, longitude: 6.16),
            departureTime: at(6),
            arrivalTime: at(14)
        )
        let tramRoute = ActiveRoute(option: option([tram]), originTitle: "A", destinationTitle: "B", startedAt: anchor)
        #expect(tramRoute.currentStep(at: anchor).title == "Board T1 at Gare Centrale")
        #expect(tramRoute.currentStep(at: anchor).detail == "Toward Findel - Luxembourg Airport")
        #expect(tramRoute.currentStep(at: at(8)).title == "Get off at Philharmonie / Mudam")
        let busRoute = ActiveRoute(option: option([bus]), originTitle: "A", destinationTitle: "B", startedAt: anchor)
        #expect(busRoute.currentStep(at: anchor).title == "Board 16 at Luxembourg, Gare Centrale")
    }

    // MARK: - Fixtures

    private func at(_ minutes: Double) -> Date { anchor.addingTimeInterval(minutes * 60) }

    private func tram() -> RoutePlan.Leg {
        RoutePlan.Leg(
            id: "tram",
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            headsign: "Luxexpo",
            origin: .init(id: "hamilius", name: "Hamilius", latitude: 49.611, longitude: 6.127),
            destination: .init(id: "luxexpo", name: "Luxexpo", latitude: 49.633, longitude: 6.175),
            departureTime: at(6),
            arrivalTime: at(14),
            platform: "2"
        )
    }

    private func route() -> ActiveRoute {
        let walkToTram = RoutePlan.Leg(
            id: "walk-in",
            mode: .walking,
            transportKind: .walking,
            origin: .init(id: "home", name: "Home", latitude: 49.612, longitude: 6.13),
            destination: .init(id: "hamilius", name: "Hamilius", latitude: 49.611, longitude: 6.127),
            departureTime: at(1),
            arrivalTime: at(5)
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
        return ActiveRoute(
            option: option([walkToTram, tram(), walkOut]),
            originTitle: "Home",
            destinationTitle: "Luxexpo",
            startedAt: anchor
        )
    }

    private func option(_ legs: [RoutePlan.Leg]) -> RouteOption {
        RouteOption(
            id: "route",
            plan: RoutePlan(
                id: "route",
                origin: legs.first!.origin,
                destination: legs.last!.destination,
                expectedTravelTime: nil,
                distanceMeters: nil,
                legs: legs,
                dataSource: .local
            ),
            mapOverlay: nil
        )
    }
}

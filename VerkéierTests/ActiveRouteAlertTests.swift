import Foundation
import Testing

@testable import Verkeier

@Suite("Active route alerts")
struct ActiveRouteAlertTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func smoothRouteHasNoAlert() {
        #expect(route().alert(at: anchor) == nil)
    }

    @Test func cancelledRideIsReportedByLine() {
        let alert = route(bus: { $0 = $0.replacingTimes(departure: at(15), arrival: at(24), liveStatus: .cancelled) })
            .alert(at: anchor)
        #expect(alert == .cancelled(line: "16", mode: .bus))
        #expect(alert?.isBlocking == true)
        #expect(alert?.message == "Bus 16 is cancelled. Plan a new route")
    }

    @Test func plannerMissWarningIsOnlyTightWhileTheRideArrivesBeforeTheNextLeaves() {
        let alert = route(bus: { $0.transferWarning = ActiveRouteRealtimeMapper.connectionMissWarning })
            .alert(at: anchor)
        #expect(alert == .tightTransfer(line: "16", mode: .bus, departure: at(15)))
        #expect(alert?.isBlocking == false)
        #expect(alert?.message.hasPrefix("Tight transfer to bus 16 at") == true)
    }

    @Test func arrivingAfterTheNextRideLeavesIsAMissedConnection() {
        let alert = route(tram: { $0 = $0.replacingTimes(departure: at(6), arrival: at(16)) }).alert(at: anchor)
        #expect(alert == .missedConnection(line: "16", mode: .bus, departure: at(15)))
        #expect(alert?.message.hasPrefix("You will miss bus 16 at") == true)
    }

    @Test func connectionsAlreadyMadeNoLongerAlert() {
        let route = route(bus: { $0.transferWarning = ActiveRouteRealtimeMapper.tightTransferWarning })
        #expect(route.alert(at: at(16)) == nil)
    }

    @Test func stayingInYourSeatIsNotATransfer() {
        let route = route(
            tram: { $0 = $0.replacingTimes(departure: at(6), arrival: at(16)) },
            bus: { $0.continuesInSeatFromTripID = "tram-trip" }
        )
        #expect(route.alert(at: anchor) == nil)
    }

    // MARK: - Fixtures

    private func at(_ minutes: Double) -> Date { anchor.addingTimeInterval(minutes * 60) }

    private func route(
        tram configureTram: (inout RoutePlan.Leg) -> Void = { _ in },
        bus configureBus: (inout RoutePlan.Leg) -> Void = { _ in }
    ) -> ActiveRoute {
        let hamilius = LocationPoint(id: "hamilius", name: "Hamilius", latitude: 49.611, longitude: 6.127)
        let rouden = LocationPoint(id: "rouden", name: "Rout Bréck - Pafendall", latitude: 49.617, longitude: 6.14)
        let luxexpo = LocationPoint(id: "luxexpo", name: "Luxexpo", latitude: 49.633, longitude: 6.175)
        var tram = RoutePlan.Leg(
            id: "tram",
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            origin: hamilius,
            destination: rouden,
            departureTime: at(6),
            arrivalTime: at(12)
        )
        var bus = RoutePlan.Leg(
            id: "bus",
            mode: .bus,
            transportKind: .transit,
            routeName: "16",
            origin: rouden,
            destination: luxexpo,
            departureTime: at(15),
            arrivalTime: at(24)
        )
        configureTram(&tram)
        configureBus(&bus)
        let option = RouteOption(
            id: "route",
            plan: RoutePlan(
                id: "route",
                origin: hamilius,
                destination: luxexpo,
                expectedTravelTime: nil,
                distanceMeters: nil,
                legs: [tram, bus],
                dataSource: .local
            ),
            mapOverlay: nil
        )
        return ActiveRoute(option: option, originTitle: "Hamilius", destinationTitle: "Luxexpo", startedAt: anchor)
    }
}

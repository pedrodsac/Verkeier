import Foundation

#if DEBUG
extension ActiveRoute {
    /// A walk, a late tram and a bus, for previews only.
    static var preview: ActiveRoute {
        let now = Date()
        func at(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }
        let origin = LocationPoint(id: "origin", name: "Current Location", latitude: 49.6116, longitude: 6.1319)
        let hamilius = LocationPoint(id: "hamilius", name: "Hamilius", latitude: 49.6111, longitude: 6.1275)
        let rouden = LocationPoint(
            id: "rouden-petz",
            name: "Rout Bréck - Pafendall",
            latitude: 49.6177,
            longitude: 6.1406
        )
        let luxexpo = LocationPoint(id: "luxexpo", name: "Luxexpo", latitude: 49.6329, longitude: 6.1746)
        var tram = RoutePlan.Leg(
            id: "preview-tram",
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            headsign: "Luxexpo",
            origin: hamilius,
            destination: rouden,
            departureTime: at(6),
            arrivalTime: at(12),
            scheduledDepartureTime: at(4),
            scheduledArrivalTime: at(10),
            realtimeDepartureTime: at(6),
            realtimeArrivalTime: at(12),
            platform: "2",
            delayMinutes: 2,
            liveStatus: .delayed
        )
        tram.boardingStopSequence = 3
        tram.alightingStopSequence = 8
        var bus = RoutePlan.Leg(
            id: "preview-bus",
            mode: .bus,
            transportKind: .transit,
            routeName: "16",
            headsign: "Kirchberg",
            origin: rouden,
            destination: luxexpo,
            departureTime: at(15),
            arrivalTime: at(24),
            liveStatus: .live
        )
        bus.boardingStopSequence = 5
        bus.alightingStopSequence = 12
        let legs = [
            RoutePlan.Leg(
                id: "preview-walk",
                mode: .walking,
                transportKind: .walking,
                origin: origin,
                destination: hamilius,
                departureTime: at(1),
                arrivalTime: at(5),
                distanceMeters: 320
            ),
            tram,
            bus,
        ]
        let option = RouteOption(
            id: "preview-active-route",
            plan: RoutePlan(
                id: "preview-active-route",
                origin: origin,
                destination: luxexpo,
                expectedTravelTime: 23 * 60,
                distanceMeters: 5_200,
                legs: legs,
                dataSource: .mock
            ),
            mapOverlay: nil
        )
        return ActiveRoute(
            option: option,
            originTitle: "Current Location",
            destinationTitle: "Luxexpo",
            startedAt: now,
            lastRefreshedAt: now
        )
    }
}
#endif

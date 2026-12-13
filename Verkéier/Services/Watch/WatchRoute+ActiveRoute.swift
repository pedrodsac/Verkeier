import Foundation

extension WatchRoute {
    /// The watch's copy of a route the rider started.
    nonisolated init(_ route: ActiveRoute) {
        self.init(
            id: route.id,
            originTitle: route.originTitle.stationDisplayName,
            destinationTitle: route.destinationTitle.stationDisplayName,
            legs: route.option.plan.legs.map(Leg.init),
            startedAt: route.startedAt,
            lastUpdated: route.lastRefreshedAt
        )
    }
}

extension WatchRoute.Leg {
    nonisolated init(_ leg: RoutePlan.Leg) {
        let mode = WatchRoute.Mode(leg)
        let hidesLocality = leg.mode == .tram
        self.init(
            id: leg.id,
            mode: mode,
            lineName: mode.isTransit ? ActiveRouteStep.lineLabel(for: leg) : nil,
            headsign: mode.isTransit
                ? leg.headsign.flatMap { $0.isEmpty ? nil : $0.stationDisplayName(hidingLocality: hidesLocality) }
                : nil,
            originName: Self.placeName(leg.origin, hidingLocality: hidesLocality),
            destinationName: Self.placeName(leg.destination, hidingLocality: hidesLocality),
            departure: leg.departureTime,
            arrival: leg.arrivalTime,
            scheduledDeparture: leg.scheduledDepartureTime,
            scheduledArrival: leg.scheduledArrivalTime,
            platform: leg.platform.flatMap { $0.isEmpty ? nil : $0 },
            stopCount: leg.stopCount,
            distanceMeters: leg.distanceMeters,
            delayMinutes: leg.liveStatus == .cancelled ? nil : leg.delayMinutes,
            isCancelled: leg.liveStatus == .cancelled,
            isConnectionAtRisk: leg.transferWarning == ActiveRouteRealtimeMapper.connectionMissWarning
        )
    }

    private nonisolated static func placeName(_ point: LocationPoint, hidingLocality: Bool) -> String {
        guard let name = point.name, !name.isEmpty else { return "" }
        return name.stationDisplayName(hidingLocality: hidingLocality)
    }
}

extension WatchRoute.Mode {
    nonisolated init(_ leg: RoutePlan.Leg) {
        switch leg.transportKind {
        case .walking: self = .walk
        case .bikeShare: self = .bike
        case .transit, .automobile, .unknown:
            switch leg.mode {
            case .bus: self = .bus
            case .tram: self = .tram
            case .train: self = .train
            case .funicular: self = .funicular
            case .bicycle: self = .bike
            case .walking: self = .walk
            case .unknown: self = leg.transportKind == .transit ? .transit : .walk
            }
        }
    }
}

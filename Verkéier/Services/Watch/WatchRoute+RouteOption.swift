import Foundation

extension WatchRoute {
    /// The watch's copy of a route planned for it.
    nonisolated init(option: RouteOption, originTitle: String, destinationTitle: String, plannedAt: Date) {
        self.init(
            id: option.id,
            originTitle: originTitle.stationDisplayName,
            destinationTitle: destinationTitle.stationDisplayName,
            legs: option.plan.legs.map(Leg.init),
            startedAt: plannedAt,
            lastUpdated: plannedAt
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
            lineName: mode.isTransit ? Self.lineLabel(for: leg) : nil,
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
            isConnectionAtRisk: leg.transferWarning == RouteRealtimeMapper.connectionMissWarning
        )
    }

    /// The line's public name, or the mode when the line has none.
    nonisolated static func lineLabel(for leg: RoutePlan.Leg) -> String {
        if let name = leg.routeShortName ?? leg.routeName, !name.isEmpty { return name }
        switch leg.mode {
        case .train: return "Train"
        case .tram: return "Tram"
        case .bus: return "Bus"
        case .funicular: return "Funicular"
        default: return "Transit"
        }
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

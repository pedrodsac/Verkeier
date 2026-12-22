import Foundation

/// Finds another way when the route breaks. Everything is calculated on this
/// phone, so it also works without a connection.
nonisolated protocol NavigationRerouting: Sendable {
    /// Nil when there is no other way.
    func alternative(for search: NavigationSearch, filters: RoutePlannerFilters) async -> NavigationAlternative?
}

nonisolated struct UnavailableNavigationRerouter: NavigationRerouting {
    func alternative(for search: NavigationSearch, filters: RoutePlannerFilters) async -> NavigationAlternative? { nil }
}

nonisolated struct NavigationRerouter: NavigationRerouting {
    let routeService: any RouteService
    let bikeShareService: any BikeShareService
    let paths: any WalkGuidanceProviding

    /// Farther stations are not worth a detour.
    private static let stationRadius = 1_500.0
    private static let stationLimit = 4

    func alternative(for search: NavigationSearch, filters: RoutePlannerFilters) async -> NavigationAlternative? {
        switch search.goal {
        case .route: await route(for: search, filters: filters)
        case let .station(full): await station(insteadOf: full, for: search)
        }
    }

    // MARK: Routes

    private func route(for search: NavigationSearch, filters: RoutePlannerFilters) async -> NavigationAlternative? {
        let calculation = try? await routeService.calculateRoute(
            from: search.origin,
            to: search.destination,
            time: .departAt(search.departure),
            filters: filters,
            realtimeRefreshPolicy: .forceRefresh,
            page: .initial
        )
        guard !Task.isCancelled, let best = Self.best(calculation?.allOptions ?? [], for: search),
            let arrival = best.arrivalTime
        else { return nil }
        return .init(
            id: "\(search.problemID)|\(best.id)",
            change: .route(best, stepIndex: search.stepIndex),
            arrival: arrival,
            delay: search.plannedArrival.map { arrival.timeIntervalSince($0) } ?? 0
        )
    }

    /// The earliest arrival. On a tie, the route with fewer changes.
    static func best(_ options: [RouteOption], for search: NavigationSearch) -> RouteOption? {
        options.filter { isUsable($0, for: search) }.min { first, second in
            let left = first.arrivalTime ?? .distantFuture
            let right = second.arrivalTime ?? .distantFuture
            // Within a minute counts as the same arrival.
            if abs(left.timeIntervalSince(right)) >= 60 { return left < right }
            return first.transferCount < second.transferCount
        }
    }

    /// Leaves out anything that would repeat the problem or bring a new one.
    private static func isUsable(_ option: RouteOption, for search: NavigationSearch) -> Bool {
        guard option.arrivalTime != nil, !option.plan.legs.isEmpty, !option.hasBikeAvailabilityWarning else {
            return false
        }
        if let departure = option.departureTime, departure < search.departure.addingTimeInterval(-60) { return false }
        return option.transitLegs.allSatisfy { leg in
            leg.liveStatus != .cancelled && leg.transferWarning != RouteRealtimeMapper.connectionMissWarning
                && leg.tripInstance.map { !search.excludedRuns.contains($0) } ?? true
        }
    }

    // MARK: Bike stations

    private func station(
        insteadOf full: BikeShareStation,
        for search: NavigationSearch
    ) async -> NavigationAlternative? {
        await bikeShareService.refreshAvailability()
        let place = RouteMapCoordinate(full.location)
        let stations = await bikeShareService.bikeShareStations(near: full.location)
            .filter { $0.id != full.id && $0.isOpen != false && ($0.docksAvailable ?? 0) > 0 }
            .map { (station: $0, distance: PathGeometry.meters(from: place, to: RouteMapCoordinate($0.location))) }
            .filter { $0.distance <= Self.stationRadius }
            .sorted { $0.distance < $1.distance }
            .prefix(Self.stationLimit)

        var best: NavigationAlternative?
        for (station, _) in stations {
            guard !Task.isCancelled else { return nil }
            guard
                let ride = try? await paths.guidance(from: search.origin, to: station.location, by: .bicycle),
                let walk = try? await paths.guidance(from: station.location, to: search.destination, by: .walking)
            else { continue }
            let arrival = search.departure.addingTimeInterval(ride.duration + walk.duration)
            guard best.map({ arrival < $0.arrival }) ?? true else { continue }
            best = .init(
                id: "\(search.problemID)|\(station.id)",
                change: .station(station, path: ride.path, duration: ride.duration),
                arrival: arrival,
                delay: search.plannedArrival.map { arrival.timeIntervalSince($0) } ?? 0
            )
        }
        return best
    }
}

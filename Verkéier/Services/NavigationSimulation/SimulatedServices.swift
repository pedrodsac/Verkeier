#if DEBUG || targetEnvironment(simulator)
import Foundation

/// The services navigation asks, answered by a ``SimulatedWorld``.
nonisolated struct SimulatedRealtime: RouteRealtimeService {
    let world: SimulatedWorld
    var isAvailable: Bool { true }

    func refreshedOption(_ option: RouteOption) async throws -> RouteOption {
        guard let refreshed = await world.refreshed(option) else { throw RouteRealtimeError.unavailable }
        return refreshed
    }
}

nonisolated struct SimulatedTripDetails: TripDetailService {
    let world: SimulatedWorld

    func selection(for _: Departure, at _: Stop) async throws -> TripDetailSelection {
        throw TripDetailError.unavailable
    }

    func tripDetail(
        for selection: TripDetailSelection,
        refreshPolicy _: RouteRealtimeRefreshPolicy
    ) async throws -> TripDetailSnapshot {
        guard let details = await world.details(for: selection) else { throw TripDetailError.unavailable }
        return details
    }
}

nonisolated struct SimulatedBikes: BikeShareService {
    let world: SimulatedWorld
    func bikeShareStations(near _: LocationPoint) async -> [BikeShareStation] { await world.stations }
    func refreshStaticStations() async {}
    func refreshAvailability() async {}
    func snapshot() async -> BikeShareSnapshot? { nil }
}

/// Offers the trip's own ways out instead of planning.
nonisolated struct SimulatedPlanner: RouteService {
    let world: SimulatedWorld

    func calculateRoute(
        from origin: LocationPoint,
        to _: LocationPoint,
        time: RoutePlanningTime,
        filters _: RoutePlannerFilters,
        realtimeRefreshPolicy _: RouteRealtimeRefreshPolicy,
        page _: RouteSearchPage
    ) async throws -> RouteCalculation {
        guard case let .departAt(departure) = time else { throw RoutingError.noRouteFound }
        let wait = await world.searchTime
        if wait > .zero { try await Task.sleep(for: wait) }
        let options = await world.waysOut(from: origin, at: departure)
        guard !options.isEmpty else { throw RoutingError.noRouteFound }
        return .init(options: options, selectedOptionID: nil)
    }

    @MainActor func openInAppleMaps(from _: LocationPoint, to _: LocationPoint) {}
}

/// Paths from the street map on this phone. Where it has none, and for walks
/// with made-up turns, the planned path.
nonisolated struct SimulatedPaths: WalkGuidanceProviding {
    let world: SimulatedWorld
    let streetMap: (any WalkGuidanceProviding)?

    func guidance(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport
    ) async throws -> WalkGuidance {
        let planned = await world.plannedPath(from: origin, to: destination, by: transport)
        guard !planned.isScripted, let streetMap,
            let measured = try? await streetMap.guidance(from: origin, to: destination, by: transport)
        else { return planned.guidance }
        return measured
    }
}

/// Knows the later departures of the simulated lines, and nothing else.
struct SimulatedTimetable: GTFSService {
    let world: SimulatedWorld
    private let nothing = UnavailableGTFSService()

    init(world: SimulatedWorld) { self.world = world }

    func scheduledDepartures(for stop: Stop, at date: Date, limit: Int) async -> [OfflineScheduleDeparture] {
        world.laterDepartures(at: stop.id, after: date, limit: limit)
    }

    func refreshIfNeeded(force: Bool) async -> GTFSFeedStatus { await nothing.refreshIfNeeded(force: force) }
    func feedStatus() async -> GTFSFeedStatus { await nothing.feedStatus() }
    func searchStops(query _: String) async -> [Stop] { [] }
    func nearbyStops(to _: LocationPoint, radiusMeters _: Double, limit _: Int) async -> [Stop] { [] }
    func matchLiveStop(_: LiveTransitStop) async -> Stop? { nil }
    func routes(for _: Stop) async -> [TransitRoute] { [] }
    func lineDetail(for _: TransitRoute, directionID _: String?, at _: Date) async -> LineDetail? { nil }
    func routingStops(near _: LocationPoint, radiusMeters _: Double, limit _: Int) async -> [Stop] { [] }
    func journeyDepartures(
        from _: Stop,
        after _: Date,
        horizon _: TimeInterval,
        limit _: Int
    ) async -> [GTFSJourneyDeparture] { [] }
    func journeyStops(for _: String) async -> [GTFSJourneyStopTime] { [] }
    func transferRules(from _: Stop) async -> [GTFSTransferRule] { [] }
    func routeShape(for _: String) async -> [RouteMapCoordinate] { [] }
}
#endif

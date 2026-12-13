import Foundation

/// Answers Apple Watch when it asks for a route from the wrist to a favourite
/// stop: plans it with the app's own router, starts the best option as the
/// active route and sends it back.
///
/// The watch can wake the app in the background for this, with no screen
/// loaded, so the planner takes what it needs as closures instead of going
/// through the feature models.
@MainActor
final class WatchTripPlanner {
    /// Well inside the time the watch waits for a reply.
    static let timeout: Duration = .seconds(25)
    /// The origin's title in the started route, as the route planner names it.
    static let originTitle = "Current Location"

    private let routeService: any RouteService
    private let favourite: @MainActor (String) -> Stop?
    private let start: @MainActor (ActiveRoute) async -> Void
    private let now: @Sendable () -> Date

    /// - Parameters:
    ///   - favourite: The favourite stop with this id, or `nil`.
    ///   - start: Pins the route and passes it on to the Live Activity and the watch.
    init(
        routeService: any RouteService,
        favourite: @escaping @MainActor (String) -> Stop?,
        start: @escaping @MainActor (ActiveRoute) async -> Void,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.routeService = routeService
        self.favourite = favourite
        self.start = start
        self.now = now
    }

    func reply(to request: WatchTripRequest) async -> WatchTripReply {
        guard let stop = favourite(request.stopID) else {
            return .failed("This stop is no longer a favourite.")
        }
        let destination = RoutePlace(stop: stop, source: .favourite)
        let origin = LocationPoint(
            name: Self.originTitle,
            latitude: request.latitude,
            longitude: request.longitude
        )
        let calculation: RouteCalculation
        do {
            calculation = try await calculate(from: origin, to: destination.location)
        } catch {
            return .failed(Self.message(for: error))
        }
        let startedAt = now()
        guard let option = Self.bestOption(in: calculation, at: startedAt) else {
            return .failed(Self.message(for: RoutingError.noPublicTransportRoute))
        }
        let route = ActiveRoute(
            option: option,
            originTitle: Self.originTitle,
            destinationTitle: destination.displayTitle,
            startedAt: startedAt,
            lastRefreshedAt: startedAt
        )
        await start(route)
        return .started(WatchRoute(route))
    }

    /// The option the router recommends, as iPhone would show it first, when
    /// its first ride can still be caught. Otherwise the one that arrives
    /// first, with fewer changes breaking a tie.
    nonisolated static func bestOption(in calculation: RouteCalculation, at now: Date) -> RouteOption? {
        let startable = calculation.options.filter { option in
            !option.transitLegs.isEmpty
                && !calculation.invalidatedOptionIDs.contains(option.id)
                && (option.firstTransitDepartureTime.map { $0 >= now } ?? false)
        }
        if let recommended = startable.first(where: { $0.id == calculation.selectedOptionID }) {
            return recommended
        }
        return startable.min { lhs, rhs in
            let left = lhs.arrivalTime ?? .distantFuture
            let right = rhs.arrivalTime ?? .distantFuture
            return left == right ? lhs.transferCount < rhs.transferCount : left < right
        }
    }

    /// What the watch shows when no route was started.
    nonisolated static func message(for error: any Error) -> String {
        switch error as? RoutingError {
        case .noRouteFound, .noPublicTransportRoute:
            "No bus, tram or train goes there from here right now."
        case .timetableUnavailable:
            "Open Verkéier on iPhone to download the timetable first."
        case .requestTimedOut:
            "Planning took too long. Try again."
        case .walkingUnavailable, nil:
            "Couldn't plan a route. Try again, or plan it on iPhone."
        }
    }

    private func calculate(from origin: LocationPoint, to destination: LocationPoint) async throws -> RouteCalculation {
        let routeService = routeService
        return try await withThrowingTaskGroup(of: RouteCalculation?.self) { group in
            group.addTask {
                try await routeService.calculateRoute(from: origin, to: destination, time: .leaveNow)
            }
            group.addTask {
                try await Task.sleep(for: Self.timeout)
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next(), let calculation = first else {
                throw RoutingError.requestTimedOut
            }
            return calculation
        }
    }
}

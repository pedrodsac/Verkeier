import Foundation
import Observation

/// The route the rider started: pinned above the main sheet, refreshed with
/// live data, and ended by the rider or after the final arrival.
@MainActor @Observable
final class ActiveRouteModel {
    /// After this long without fresh live data the pill shows its times as stale.
    static let staleAfter: TimeInterval = 2 * 60

    private(set) var route: ActiveRoute?
    var isExpanded = false
    private(set) var isRefreshing = false
    private(set) var statusMessage: String?

    @ObservationIgnored let now: @Sendable () -> Date
    @ObservationIgnored let refreshInterval: Duration
    /// Keeps the route across launches.
    @ObservationIgnored let store: ActiveRouteStore

    init(
        route: ActiveRoute? = nil,
        store: ActiveRouteStore = .shared,
        now: @escaping @Sendable () -> Date = { .now },
        refreshInterval: Duration = .seconds(30)
    ) {
        self.route = route
        self.store = store
        self.now = now
        self.refreshInterval = refreshInterval
    }

    var isActive: Bool { route != nil }

    func isActive(optionID: String) -> Bool {
        route?.id == optionID
    }

    /// Whether the shown times are older than ``staleAfter``.
    func isStale(at date: Date) -> Bool {
        guard let refreshed = route?.lastRefreshedAt else { return true }
        return date.timeIntervalSince(refreshed) > Self.staleAfter
    }

    func start(_ route: ActiveRoute) {
        self.route = route
        isExpanded = false
        statusMessage = nil
        store.save(route)
    }

    func end() {
        route = nil
        isExpanded = false
        isRefreshing = false
        statusMessage = nil
        store.clear()
    }

    /// Restores a route saved before the app was closed.
    func restore() {
        guard route == nil else { return }
        route = store.load(now: now())
    }

    /// Reads live data for the route's upcoming rides and applies it.
    func refresh(using service: any ActiveRouteRealtimeService) async {
        guard let current = route, !isRefreshing else { return }
        guard service.isAvailable else {
            statusMessage = "Live data is unavailable. Showing timetable times."
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let option = try await service.refreshedOption(current.option)
            // The rider may have ended or replaced the route meanwhile.
            guard var updated = route, updated.id == current.id, updated.startedAt == current.startedAt else {
                return
            }
            updated.option = option
            updated.lastRefreshedAt = now()
            route = updated
            statusMessage = nil
            store.save(updated)
        } catch is CancellationError {
            // A newer refresh or the end of the route owns the state now.
        } catch {
            guard route?.id == current.id else { return }
            statusMessage = "Live data could not be refreshed. Showing the last available times."
        }
    }
}

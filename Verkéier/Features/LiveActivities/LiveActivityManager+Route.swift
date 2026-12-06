import ActivityKit
import Foundation

extension LiveActivityManager {
    /// Live data older than this marks the route activity as stale.
    static let routeStaleInterval: TimeInterval = 90

    var isTrackingRoute: Bool {
        trackedRouteActivity != nil
    }

    /// Starts the route activity, replacing any route activity already shown.
    func startRouteTracking(_ route: ActiveRoute, now: Date = .now) async {
        await endAllRouteActivities()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            lastErrorMessage = "Live Activities are disabled."
            return
        }
        let attributes = RouteActivityAttributes(
            routeID: route.id,
            originTitle: route.originTitle,
            destinationTitle: route.destinationTitle
        )
        do {
            trackedRouteActivity = try Activity.request(
                attributes: attributes,
                content: routeContent(for: route, now: now),
                pushType: nil
            )
            lastErrorMessage = nil
        } catch {
            trackedRouteActivity = nil
            lastErrorMessage = "Route tracking could not be started."
        }
    }

    /// Picks up the activity of a route restored after a relaunch, or starts one.
    func resumeRouteTracking(_ route: ActiveRoute, now: Date = .now) async {
        if trackedRouteActivity?.attributes.routeID == route.id { return }
        if let existing = Activity<RouteActivityAttributes>.activities.first(where: {
            $0.attributes.routeID == route.id && $0.activityState == .active
        }) {
            trackedRouteActivity = existing
            await updateRouteTracking(route, now: now)
        } else {
            await startRouteTracking(route, now: now)
        }
    }

    func updateRouteTracking(_ route: ActiveRoute, now: Date = .now) async {
        guard let trackedRouteActivity, trackedRouteActivity.attributes.routeID == route.id else { return }
        await trackedRouteActivity.update(routeContent(for: route, now: now))
    }

    /// Ends the route activity. A route that finished stays on the Lock Screen
    /// until its end time; one the rider ended goes away at once.
    func endRouteTracking(_ route: ActiveRoute? = nil, now: Date = .now) async {
        guard let trackedRouteActivity else {
            await endAllRouteActivities()
            return
        }
        let finalContent = route.map { routeContent(for: $0, now: now) }
        let policy: ActivityUIDismissalPolicy = route.map { .after($0.endsAt) } ?? .immediate
        await trackedRouteActivity.end(finalContent, dismissalPolicy: policy)
        self.trackedRouteActivity = nil
    }

    private func endAllRouteActivities() async {
        for activity in Activity<RouteActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        trackedRouteActivity = nil
    }

    private func routeContent(for route: ActiveRoute, now: Date) -> ActivityContent<RouteActivityAttributes.ContentState> {
        let step = route.currentStep(at: now)
        // Stale once live data stops arriving, even while the app keeps updating.
        let updated = route.lastRefreshedAt ?? now
        let staleAfter = updated.addingTimeInterval(Self.routeStaleInterval)
        let state = RouteActivityAttributes.ContentState(
            stepKind: .init(rawValue: step.kind.rawValue) ?? .walk,
            title: step.title,
            detail: step.detail,
            lineName: step.lineName,
            lineKind: step.mode.flatMap(Self.lineKind),
            stepTime: step.time,
            scheduledStepTime: step.scheduledTime,
            delayMinutes: step.delayMinutes,
            isCancelled: step.isCancelled,
            isDisrupted: step.isDisrupted,
            finalArrival: route.finalArrival,
            legNumber: step.legIndex + 1,
            legCount: step.legCount,
            lastUpdated: updated,
            staleAfter: staleAfter
        )
        return ActivityContent(state: state, staleDate: staleAfter, relevanceScore: 100)
    }

    private static func lineKind(for mode: TransportMode) -> LineKind? {
        switch mode {
        case .tram: .tram
        case .train: .train
        case .bus: .bus
        default: nil
        }
    }
}

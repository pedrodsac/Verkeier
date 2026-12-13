import ActivityKit
import Foundation
import Observation

@Observable
@MainActor
final class LiveActivityManager {
    private let staleInterval: TimeInterval = 90
    private var trackedActivity: Activity<DepartureActivityAttributes>?
    /// The started route's activity (see `LiveActivityManager+Route.swift`).
    var trackedRouteActivity: Activity<RouteActivityAttributes>?
    var trackedDepartureId: String?
    var lastErrorMessage: String?

    private var activityStateTask: Task<Void, Never>?

    /// Picks up a departure still tracked from before the app was relaunched.
    init() {
        if let activity = Activity<DepartureActivityAttributes>.activities.first(where: {
            $0.activityState == .active || $0.activityState == .stale
        }) {
            follow(activity)
        }
    }

    var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    var isTrackingDeparture: Bool {
        trackedActivity != nil
    }

    var staleExplanation: String {
        "Live Activity updates can go stale after 90 seconds without a fresh ATP refresh."
    }

    /// Starts tracking `departure` in place of any other. Returns whether it worked.
    @discardableResult
    func startTracking(departure: Departure, stop: Stop) async -> Bool {
        guard areActivitiesEnabled else {
            lastErrorMessage = "Live Activities are disabled."
            return false
        }

        await endTracking()

        let attributes = DepartureActivityAttributes(
            departureId: departure.id,
            stopId: stop.id,
            stopName: stop.displayName,
            lineName: departure.lineName,
            destination: departure.displayDestination,
            platform: departure.platform,
            lineKind: departure.lineKind
        )

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: .init(state: contentState(for: departure), staleDate: departureStaleDate(from: departure)),
                pushType: nil
            )
            follow(activity)
            lastErrorMessage = nil
            return true
        } catch {
            stopFollowing()
            lastErrorMessage = "Departure tracking could not be started."
            return false
        }
    }

    func updateTracking(departure: Departure) async {
        guard let trackedActivity, departure.id == trackedDepartureId else { return }
        await trackedActivity.update(
            .init(state: contentState(for: departure), staleDate: departureStaleDate(from: departure))
        )
    }

    func endTracking() async {
        stopFollowing()
        for activity in Activity<DepartureActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Treats `activity` as the tracked departure until it ends, including when
    /// the rider removes it from the Lock Screen.
    private func follow(_ activity: Activity<DepartureActivityAttributes>) {
        trackedActivity = activity
        trackedDepartureId = activity.attributes.departureId
        activityStateTask?.cancel()
        activityStateTask = Task { [weak self] in
            for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
                guard !Task.isCancelled, let self, trackedActivity?.id == activity.id else { return }
                trackedActivity = nil
                trackedDepartureId = nil
                return
            }
        }
    }

    private func stopFollowing() {
        activityStateTask?.cancel()
        activityStateTask = nil
        trackedActivity = nil
        trackedDepartureId = nil
    }

    private func contentState(for departure: Departure) -> DepartureActivityAttributes.ContentState {
        let staleAfter = departureStaleDate(from: departure)
        return DepartureActivityAttributes.ContentState(
            scheduledDeparture: departure.scheduledDeparture,
            realtimeDeparture: departure.realtimeDeparture,
            delayMinutes: departure.delayMinutes,
            isCancelled: departure.isCancelled,
            lastUpdated: departure.lastUpdated ?? .now,
            staleAfter: staleAfter
        )
    }

    private func departureStaleDate(from departure: Departure) -> Date {
        let baseDate = departure.lastUpdated ?? .now
        return baseDate.addingTimeInterval(staleInterval)
    }
}

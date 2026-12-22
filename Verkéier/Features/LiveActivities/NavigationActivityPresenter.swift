import ActivityKit
import UIKit

/// Runs the navigation Live Activity. Changes are sent one after another, so an
/// older one never overtakes a newer one.
@MainActor
final class NavigationActivityPresenter: NavigationActivityPresenting {
    private typealias NavigationActivity = Activity<NavigationActivityAttributes>

    private var activity: NavigationActivity?
    private var queue: Task<Void, Never>?
    /// Ends the tracked departure, so the rider sees one Live Activity at a time.
    private let endTracking: @MainActor () async -> Void

    init(endTracking: @escaping @MainActor () async -> Void) {
        self.endTracking = endTracking
    }

    var isShowing: Bool { activity.map { $0.activityState == .active || $0.activityState == .stale } ?? false }

    func begin(tripID: UUID, content: NavigationActivityAttributes.ContentState, staleDate: Date) {
        // Continue the one from before a relaunch.
        activity = NavigationActivity.activities.first {
            $0.attributes.tripID == tripID && ($0.activityState == .active || $0.activityState == .stale)
        }
        let others = NavigationActivity.activities.filter { $0.id != activity?.id }
        enqueue { for other in others { await other.end(nil, dismissalPolicy: .immediate) } }
        if activity != nil {
            update(content, staleDate: staleDate, alert: nil)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        enqueue(endTracking)
        activity = try? NavigationActivity.request(
            attributes: .init(tripID: tripID),
            content: .init(state: content, staleDate: staleDate),
            pushType: nil
        )
    }

    func update(
        _ content: NavigationActivityAttributes.ContentState,
        staleDate: Date,
        alert: (title: String, body: String)?
    ) {
        guard let activity, isShowing else { return }
        let alert = alert.map {
            AlertConfiguration(
                title: .init(stringLiteral: $0.title),
                body: .init(stringLiteral: $0.body),
                sound: .default
            )
        }
        enqueue {
            await activity.update(.init(state: content, staleDate: staleDate), alertConfiguration: alert)
        }
    }

    func end(_ content: NavigationActivityAttributes.ContentState?, linger: TimeInterval) {
        activity = nil
        // Listed now, because the next trip may begin before these have ended.
        let ending = NavigationActivity.activities
        // Without location the app is suspended at once, so ask for the moment
        // that ending takes.
        let application = UIApplication.shared
        var assertion = UIBackgroundTaskIdentifier.invalid
        assertion = application.beginBackgroundTask(withName: "End navigation") {
            application.endBackgroundTask(assertion)
        }
        enqueue {
            for activity in ending {
                await activity.end(
                    content.map { .init(state: $0, staleDate: nil) },
                    dismissalPolicy: linger > 0 ? .after(.now.addingTimeInterval(linger)) : .immediate
                )
            }
            application.endBackgroundTask(assertion)
        }
    }

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await work()
        }
    }
}

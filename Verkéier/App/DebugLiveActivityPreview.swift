#if DEBUG && targetEnvironment(simulator)
import ActivityKit
import Foundation

/// Explicit fixture activities for inspecting the Live Activity layouts in the
/// simulator, where widget previews are slow. Only started with
/// `--live-activity-preview` (`--live-activity-preview-late` shows delays);
/// never during a normal launch and never presented as real transit data.
@MainActor
enum LiveActivityPreviewData {
    static var enabled: Bool { CommandLine.arguments.contains("--live-activity-preview") }
    static var late: Bool { CommandLine.arguments.contains("--live-activity-preview-late") }

    static func startIfRequested() {
        guard enabled || late else { return }
        for activity in Activity<DepartureActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        let delay = late ? 3 : 0
        let departure = Date(timeIntervalSinceNow: 5 * 60 + 30)
        requestDeparture(at: departure, delay: delay)
    }

    private static func requestDeparture(at departure: Date, delay: Int) {
        _ = try? Activity.request(
            attributes: DepartureActivityAttributes(
                departureId: "debug-16",
                stopId: "debug-hamilius",
                stopName: "Hamilius",
                lineName: "16",
                destination: "Findel - Luxembourg Airport",
                platform: "2",
                lineKind: .bus
            ),
            content: .init(
                state: .init(
                    scheduledDeparture: departure.addingTimeInterval(TimeInterval(-delay * 60)),
                    realtimeDeparture: departure,
                    delayMinutes: delay,
                    isCancelled: false,
                    lastUpdated: .now,
                    staleAfter: .now.addingTimeInterval(3600)
                ),
                staleDate: .now.addingTimeInterval(3600)
            )
        )
    }
}
#endif

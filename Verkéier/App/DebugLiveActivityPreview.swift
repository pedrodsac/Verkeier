#if DEBUG && targetEnvironment(simulator)
import ActivityKit
import Foundation

/// Explicit fixture activities for inspecting the Live Activity layouts in the
/// simulator, where widget previews are slow. Only started with
/// `--live-activity-preview` (`--live-activity-preview-late` shows delays,
/// `--live-activity-preview-route` only the route);
/// never during a normal launch and never presented as real transit data.
@MainActor
enum LiveActivityPreviewData {
    static var enabled: Bool { CommandLine.arguments.contains("--live-activity-preview") }
    static var late: Bool { CommandLine.arguments.contains("--live-activity-preview-late") }
    static var routeOnly: Bool { CommandLine.arguments.contains("--live-activity-preview-route") }

    static func startIfRequested() {
        guard enabled || late || routeOnly else { return }
        for activity in Activity<DepartureActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        for activity in Activity<RouteActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        let delay = late ? 3 : 0
        let departure = Date(timeIntervalSinceNow: 5 * 60 + 30)
        if !routeOnly {
            requestDeparture(at: departure, delay: delay)
        }
        requestRoute(delay: delay)
    }

    private static func requestDeparture(at departure: Date, delay: Int) {
        _ = try? Activity.request(
            attributes: DepartureActivityAttributes(
                departureId: "debug-16", stopId: "debug-hamilius", stopName: "Hamilius", lineName: "16",
                destination: "Findel - Luxembourg Airport", platform: "2", lineKind: .bus
            ),
            content: .init(
                state: .init(
                    scheduledDeparture: departure.addingTimeInterval(TimeInterval(-delay * 60)),
                    realtimeDeparture: departure, delayMinutes: delay, isCancelled: false,
                    lastUpdated: .now, staleAfter: .now.addingTimeInterval(3600)
                ),
                staleDate: .now.addingTimeInterval(3600)
            )
        )
    }

    private static func requestRoute(delay: Int) {
        let board = Date(timeIntervalSinceNow: 4 * 60 + 20)
        _ = try? Activity.request(
            attributes: RouteActivityAttributes(
                routeID: "debug-route", originTitle: "Current Location", destinationTitle: "Luxexpo"
            ),
            content: .init(
                state: .init(
                    stepKind: .board, title: "Board T1 at Hamilius", detail: "Toward Luxexpo · Platform 2",
                    lineName: "T1", lineKind: .tram, stepTime: board, scheduledStepTime: board,
                    delayMinutes: delay, isCancelled: false, isDisrupted: false,
                    finalArrival: .now.addingTimeInterval(24 * 60), legNumber: 2, legCount: 3,
                    lastUpdated: .now, staleAfter: .now.addingTimeInterval(3600)
                ),
                staleDate: .now.addingTimeInterval(3600)
            )
        )
    }
}
#endif

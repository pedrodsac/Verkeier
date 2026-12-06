import ActivityKit
import Foundation

/// The Live Activity for a started route: the next step, when it happens, and
/// the arrival at the destination.
nonisolated struct RouteActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum StepKind: String, Codable, Hashable {
            case walk
            case board
            case ride
            case arrive
        }

        let stepKind: StepKind
        /// The instruction, such as "Board 16 at Hamilius".
        let title: String
        let detail: String?
        let lineName: String?
        var lineKind: LineKind?
        let stepTime: Date?
        let scheduledStepTime: Date?
        let delayMinutes: Int?
        let isCancelled: Bool
        /// An upcoming ride is cancelled or a connection is already missed.
        let isDisrupted: Bool
        let finalArrival: Date?
        /// One-based position of the current step's leg.
        let legNumber: Int
        let legCount: Int
        let lastUpdated: Date
        let staleAfter: Date

        var statusText: String {
            if isCancelled { return "Cancelled" }
            if isDisrupted { return "Connection at risk" }
            guard let delayMinutes else { return "Scheduled" }
            return delayMinutes > 0 ? "+\(delayMinutes) min" : "On time"
        }

        var progress: Double {
            guard legCount > 0 else { return 0 }
            return min(1, max(0, Double(legNumber - 1) / Double(legCount)))
        }
    }

    let routeID: String
    let originTitle: String
    let destinationTitle: String
}

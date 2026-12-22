#if DEBUG && os(iOS)
import ActivityKit
import Foundation

/// The bare Live Activity of the navigation field test, Phase 0 of
/// `docs/navigation/NAVIGATION_PLAN.md`. Debug builds only.
nonisolated struct NavigationTestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Counts every update, so the widget can report which ones iOS drew.
        let sequence: Int
        let sentAt: Date
        let intervalSeconds: Int
        /// Metres to an invented turn. It shrinks as the phone really moves.
        let distanceMeters: Int
        let marks: Int
    }

    let recordingID: String
}
#endif

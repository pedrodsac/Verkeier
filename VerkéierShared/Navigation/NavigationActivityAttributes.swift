#if os(iOS)
import ActivityKit
import Foundation

/// The Live Activity of a trip. The app writes every word, because the widget
/// cannot read the trip, location or network.
nonisolated struct NavigationActivityAttributes: ActivityAttributes, Codable, Hashable, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var card: NavigationCard
        /// Shown instead of the card until the rider chooses.
        var problem: NavigationProblemCard?
        /// Shown once updates stop: a time that is still right, and no distance.
        var stale: NavigationCard
    }

    let tripID: UUID
}
#endif

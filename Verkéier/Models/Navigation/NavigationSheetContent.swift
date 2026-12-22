import Foundation

/// What the card at the bottom of the navigation screen shows, in finished words.
nonisolated struct NavigationSheetContent: Hashable, Sendable {
    enum Level: Hashable, Sendable { case neutral, good, tight, lost }

    /// A ride to reach, or the one being waited for.
    struct Ride: Hashable, Sendable {
        let line: String
        let mode: TransportMode
        let title: String
        let subtitle: String?
        let time: String?
        var isTimeStruck = false
        let note: String?
        let level: Level
    }

    /// One stop of the ride under way.
    struct Stop: Hashable, Identifiable, Sendable {
        enum State: Hashable, Sendable { case passed, ahead, yours }
        let id: Int
        let name: String
        let time: String?
        let state: State
        /// The numbers before and after, where the vehicle changes its number.
        var numberChange: [String] = []
    }

    struct Bike: Hashable, Sendable {
        /// Nil when the station does not report it.
        let count: Int?
        let title: String
        let subtitle: String?
    }

    struct Button: Hashable, Sendable {
        let action: NavigationAction
        let title: String
        let isProminent: Bool
        /// Always in view. Otherwise it follows the list of stops.
        var isPinned = true
    }

    struct Summary: Hashable, Sendable {
        let arrived: String
        let total: String
        let walked: String?
    }

    var ride: Ride?
    var mode: TransportMode = .unknown
    var stops: [Stop] = []
    var bike: Bike?
    var destination: String?
    var button: Button?
    /// Back and Next, for a trip without location.
    var showsSteps = false
    var canGoBack = false
    var summary: Summary?
    var arrival: String?
    var timeLeft: String?
}

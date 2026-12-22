import Foundation

/// Something that breaks the route being followed.
nonisolated struct NavigationProblem: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        /// The next ride leaves before the rider can reach it.
        case missedConnection
        case cancelled
        /// The rider stayed on past their stop.
        case passedStop
        /// The ride left without the rider.
        case missedRide
        /// The rider got off before their stop.
        case leftEarly
        /// The rider is not in the vehicle they are supposed to be in.
        case otherVehicle
        case stationFull
    }

    enum Search: Codable, Hashable, Sendable {
        /// The rider has to get off first. Only then is it clear where to start.
        case postponed
        case searching
        case nothingFound
        case found(NavigationAlternative)
    }

    /// The same problem with the same ride keeps its id.
    let id: String
    let kind: Kind
    /// The ride or station that is lost.
    let subject: String
    let subjectMode: TransportMode
    let subjectTime: Date?
    /// The stop or station the problem is about.
    let place: String
    /// When the rider reaches that place, for a missed connection.
    let reachedAt: Date?
    /// How bad it is, in seconds. A problem the rider accepted returns when this
    /// grows by a few minutes.
    var severity: TimeInterval
    var search = Search.searching

    var alternative: NavigationAlternative? {
        if case let .found(alternative) = search { alternative } else { nil }
    }
}

/// Another way to the destination, offered when the route breaks.
nonisolated struct NavigationAlternative: Codable, Hashable, Identifiable, Sendable {
    enum Change: Codable, Hashable, Sendable {
        /// Follow these legs from `stepIndex` on.
        case route(RouteOption, stepIndex: Int)
        case station(BikeShareStation, path: PathGeometry, duration: TimeInterval)
    }

    let id: String
    let change: Change
    let arrival: Date
    /// Seconds later than the route being followed. Negative when earlier.
    let delay: TimeInterval
}

/// What to search for when the route breaks.
nonisolated struct NavigationSearch: Hashable, Sendable {
    enum Goal: Hashable, Sendable {
        /// Another way to the destination.
        case route
        /// Another place to return the bike.
        case station(full: BikeShareStation)
    }

    let problemID: String
    let goal: Goal
    let origin: LocationPoint
    let departure: Date
    let destination: LocationPoint
    /// The new route replaces the steps from here on.
    let stepIndex: Int
    /// Runs that caused the problem. Offering them again would repeat it.
    let excludedRuns: Set<TripRunIdentity>
    let plannedArrival: Date?
}

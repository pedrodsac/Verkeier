import Foundation

/// Something that happened during navigation.
nonisolated enum NavigationEvent: Sendable {
    case tick
    case location(NavigationFix)
    /// Location was switched on or off, or the rider goes on without it.
    case locationAvailable(Bool)
    /// The answer to ``NavigationEffect/loadPath``. Nil when none was found.
    case path(WalkGuidance?, number: Int)
    case live(RouteOption)
    case liveFailed
    case details(NavigationRideDetails, stepIndex: Int)
    case stations([BikeShareStation])
    /// The answer to ``NavigationEffect/search``. Nil when none was found.
    case alternative(NavigationAlternative?, problemID: String)
    case action(NavigationAction)
}

/// A rider's tap.
nonisolated enum NavigationAction: Hashable, Sendable {
    case boarded, gotOff, notOnBoard
    case tookBike, returnedBike
    case next, back
    case takeAlternative(id: String)
    case keepRoute(problemID: String)
}

/// Something the engine wants done.
nonisolated enum NavigationEffect: Hashable, Sendable {
    case loadPath(from: LocationPoint, to: LocationPoint, by: GuidedTransport, number: Int)
    case search(NavigationSearch)
    case alert(NavigationAlert)
    /// The trip is over without the rider ending it.
    case finish
}

/// A moment worth a sound and a vibration.
nonisolated struct NavigationAlert: Codable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case turns, boarding, yourStop, problems
    }

    /// The same moment keeps its id, so it is announced once.
    let id: String
    let kind: Kind
}

import Foundation

/// The route the rider started on iPhone, reduced to what Apple Watch shows:
/// every leg in order, with its stops, times and live state.
///
/// The phone sends a new copy whenever live data changes. The watch works
/// out the current step from the clock, so its countdown stays right between
/// updates.
nonisolated struct WatchRoute: Codable, Hashable, Identifiable, Sendable {
    /// How long a route stays shown after its final arrival.
    static let gracePeriod: TimeInterval = 10 * 60
    /// After this long without live data the watch marks the times as old.
    static let staleAfter: TimeInterval = 3 * 60

    nonisolated enum Mode: String, Codable, Hashable, Sendable {
        case walk
        case bike
        case bus
        case tram
        case train
        case funicular
        case transit

        var isTransit: Bool {
            switch self {
            case .walk, .bike: false
            case .bus, .tram, .train, .funicular, .transit: true
            }
        }
    }

    nonisolated struct Leg: Codable, Hashable, Identifiable, Sendable {
        let id: String
        let mode: Mode
        /// The line's public name, such as "16" or "RE 11". Transit legs only.
        let lineName: String?
        /// Where the vehicle is heading. Transit legs only.
        let headsign: String?
        let originName: String
        let destinationName: String
        let departure: Date?
        let arrival: Date?
        let scheduledDeparture: Date?
        let scheduledArrival: Date?
        let platform: String?
        /// Stops travelled, counting the stop the rider gets off at.
        let stopCount: Int?
        let distanceMeters: Double?
        let delayMinutes: Int?
        let isCancelled: Bool
        /// Live data says the connection onto this ride will be missed.
        let isConnectionAtRisk: Bool

        var isTransit: Bool { mode.isTransit }

        /// Whole minutes spent on the leg, rounded up, as the app shows walks.
        var durationMinutes: Int? {
            guard let departure, let arrival, arrival > departure else { return nil }
            return max(1, Int(ceil(arrival.timeIntervalSince(departure) / 60)))
        }
    }

    let id: String
    let originTitle: String
    let destinationTitle: String
    let legs: [Leg]
    let startedAt: Date
    /// When live data last updated the times; `nil` while only the timetable is known.
    let lastUpdated: Date?

    var finalArrival: Date? { legs.last?.arrival }
    var transitLegs: [Leg] { legs.filter(\.isTransit) }

    /// When the route stops being shown on its own.
    var endsAt: Date {
        (finalArrival ?? startedAt.addingTimeInterval(3 * 60 * 60)).addingTimeInterval(Self.gracePeriod)
    }

    func hasEnded(at now: Date) -> Bool { now >= endsAt }

    func isStale(at now: Date) -> Bool {
        guard let lastUpdated else { return true }
        return now.timeIntervalSince(lastUpdated) > Self.staleAfter
    }

    /// Whether an upcoming ride is cancelled or its connection will be missed.
    func hasDisruption(at now: Date) -> Bool {
        legs.contains { leg in
            leg.isTransit && (leg.arrival ?? .distantFuture) > now && (leg.isCancelled || leg.isConnectionAtRisk)
        }
    }

    /// What the rider should do at `now`, following the phone's rules for the
    /// pinned route and the Live Activity.
    func currentStep(at now: Date) -> WatchRouteStep {
        for (index, leg) in legs.enumerated() {
            if leg.isTransit {
                if let departure = leg.departure, now < departure {
                    return WatchRouteStep(kind: .board, legIndex: index, leg: leg, target: departure)
                }
                if now < (leg.arrival ?? .distantFuture) {
                    return WatchRouteStep(kind: .ride, legIndex: index, leg: leg, target: leg.arrival)
                }
            } else if now < (leg.arrival ?? .distantFuture) {
                let nextTransit = legs[(index + 1)...].first(where: \.isTransit)
                return WatchRouteStep(
                    kind: .walk,
                    legIndex: index,
                    leg: leg,
                    target: nextTransit?.departure ?? leg.arrival,
                    nextTransit: nextTransit
                )
            }
        }
        return WatchRouteStep(kind: .arrive, legIndex: max(0, legs.count - 1), leg: legs.last, target: finalArrival)
    }
}

/// The next instruction of a ``WatchRoute`` and the time it counts down to.
nonisolated struct WatchRouteStep: Hashable, Sendable {
    nonisolated enum Kind: String, Hashable, Sendable {
        case walk
        case board
        case ride
        case arrive
    }

    let kind: Kind
    let legIndex: Int
    let leg: WatchRoute.Leg?
    /// The effective time the step counts down to.
    let target: Date?
    /// For a walk, the ride it leads to.
    var nextTransit: WatchRoute.Leg? = nil

    /// The line the step is about: the ride, or the ride a walk leads to.
    var line: WatchRoute.Leg? {
        switch kind {
        case .board, .ride: leg
        case .walk: nextTransit
        case .arrive: nil
        }
    }
}

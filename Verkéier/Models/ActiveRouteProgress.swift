import Foundation

/// How far the rider is through an ``ActiveRoute``, leg by leg, for the
/// pinned card's journey bar.
nonisolated struct ActiveRouteProgress: Hashable, Sendable {
    nonisolated struct Segment: Hashable, Sendable {
        enum Kind: Hashable, Sendable {
            case walk
            case bikeShare
            case ride(TransportMode)
        }

        let kind: Kind
        /// The segment's share of the bar, from 0 to 1. Shares add up to 1.
        let share: Double
        /// How much of the segment is behind the rider, from 0 to 1.
        let completed: Double
    }

    let segments: [Segment]

    /// The smallest share a leg gets, so a short walk stays visible.
    static let minimumShare = 0.06

    init(legs: [RoutePlan.Leg], at now: Date) {
        let durations = legs.map { leg -> TimeInterval in
            guard let departure = leg.departureTime, let arrival = leg.arrivalTime else { return 60 }
            return max(arrival.timeIntervalSince(departure), 1)
        }
        let total = durations.reduce(0, +)
        let weights = durations.map { max($0, total * Self.minimumShare) }
        let weightTotal = weights.reduce(0, +)
        segments = zip(legs, weights).map { leg, weight in
            Segment(
                kind: Self.kind(of: leg),
                share: weightTotal > 0 ? weight / weightTotal : 0,
                completed: Self.completed(leg, at: now)
            )
        }
    }

    private static func kind(of leg: RoutePlan.Leg) -> Segment.Kind {
        switch leg.transportKind {
        case .transit: .ride(leg.mode)
        case .bikeShare: .bikeShare
        default: .walk
        }
    }

    private static func completed(_ leg: RoutePlan.Leg, at now: Date) -> Double {
        guard let departure = leg.departureTime, let arrival = leg.arrivalTime else { return 0 }
        if now >= arrival { return 1 }
        if now <= departure { return 0 }
        return now.timeIntervalSince(departure) / arrival.timeIntervalSince(departure)
    }
}

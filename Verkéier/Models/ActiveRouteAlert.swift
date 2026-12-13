import Foundation

/// A problem with the rest of an ``ActiveRoute`` that the pinned card shows
/// in place of its journey bar.
nonisolated enum ActiveRouteAlert: Hashable, Sendable {
    /// An upcoming ride will not run.
    case cancelled(line: String, mode: TransportMode)
    /// The previous ride arrives after this one leaves.
    case missedConnection(line: String, mode: TransportMode, departure: Date)
    /// The change works, but with little time to spare.
    case tightTransfer(line: String, mode: TransportMode, departure: Date)

    /// Whether the route cannot be completed as planned.
    var isBlocking: Bool {
        switch self {
        case .cancelled, .missedConnection: true
        case .tightTransfer: false
        }
    }

    var message: String {
        switch self {
        case let .cancelled(line, mode):
            "\(Self.lineName(line, mode).capitalizedFirst) is cancelled. Plan a new route"
        case let .missedConnection(line, mode, departure):
            "You will miss \(Self.lineName(line, mode)) at \(departure.formatted(date: .omitted, time: .shortened)). Plan a new route"
        case let .tightTransfer(line, mode, departure):
            "Tight transfer to \(Self.lineName(line, mode)) at \(departure.formatted(date: .omitted, time: .shortened))"
        }
    }

    /// "bus 16", "tram T1"; a line named after its mode stays as it is.
    private static func lineName(_ line: String, _ mode: TransportMode) -> String {
        let modeName = mode.displayName.lowercased()
        return line.lowercased() == modeName ? modeName : "\(modeName) \(line)"
    }
}

extension ActiveRoute {
    /// The first problem ahead of the rider at `now`, if any.
    ///
    /// A connection counts as missed only when the previous ride arrives after
    /// the next one departs. A connection the planner flagged as tight or as
    /// short of walking time is shown as tight, since the rider may still make it.
    func alert(at now: Date) -> ActiveRouteAlert? {
        var previousRide: RoutePlan.Leg?
        for leg in option.plan.legs where leg.transportKind == .transit {
            defer { previousRide = leg }
            guard (leg.arrivalTime ?? .distantFuture) > now else { continue }
            let line = ActiveRouteStep.lineLabel(for: leg)
            if leg.liveStatus == .cancelled {
                return .cancelled(line: line, mode: leg.mode)
            }
            guard let previousRide, leg.continuesInSeatFromTripID == nil,
                let departure = leg.departureTime, departure > now
            else { continue }
            if let arrival = previousRide.arrivalTime, arrival > departure {
                return .missedConnection(line: line, mode: leg.mode, departure: departure)
            }
            if leg.transferWarning == ActiveRouteRealtimeMapper.connectionMissWarning
                || leg.transferWarning == ActiveRouteRealtimeMapper.tightTransferWarning
            {
                return .tightTransfer(line: line, mode: leg.mode, departure: departure)
            }
        }
        return nil
    }
}

extension String {
    nonisolated fileprivate var capitalizedFirst: String {
        prefix(1).uppercased() + dropFirst()
    }
}

import Foundation

/// Refreshes the transit legs of one route with live data. It reads each run
/// directly, so it works after the route search that found the route is gone.
protocol ActiveRouteRealtimeService: Sendable {
    /// Whether live data can be read at all, such as when a proxy is configured.
    nonisolated var isAvailable: Bool { get }
    nonisolated func refreshedOption(_ option: RouteOption) async throws -> RouteOption
}

nonisolated enum ActiveRouteRealtimeError: Error, LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Live data is unavailable for this route."
    }
}

/// Used where no live data source exists, such as in tests and previews.
nonisolated struct UnavailableActiveRouteRealtimeService: ActiveRouteRealtimeService {
    nonisolated var isAvailable: Bool { false }

    nonisolated func refreshedOption(_ option: RouteOption) async throws -> RouteOption {
        throw ActiveRouteRealtimeError.unavailable
    }
}

/// Delays every transit leg by a fixed amount, for previews and tests.
nonisolated struct FixtureActiveRouteRealtimeService: ActiveRouteRealtimeService {
    var delay: TimeInterval = 120
    var observedAt: Date = .now

    nonisolated var isAvailable: Bool { true }

    nonisolated func refreshedOption(_ option: RouteOption) async throws -> RouteOption {
        var timings: [String: ActiveRouteTripTimings] = [:]
        for leg in option.transitLegs {
            guard let board = leg.boardingStopSequence, let alight = leg.alightingStopSequence,
                let departure = leg.scheduledDepartureTime, let arrival = leg.scheduledArrivalTime
            else { continue }
            timings[leg.id] = .init(
                stops: [
                    .init(
                        sequence: board,
                        arrival: nil,
                        departure: .init(scheduled: departure, realtime: departure.addingTimeInterval(delay)),
                        platform: leg.platform
                    ),
                    .init(
                        sequence: alight,
                        arrival: .init(scheduled: arrival, realtime: arrival.addingTimeInterval(delay)),
                        departure: nil,
                        platform: nil
                    ),
                ],
                isCancelled: false,
                liveDataAvailable: true
            )
        }
        return ActiveRouteRealtimeMapper.apply(timings, to: option)
    }
}

/// Live timings for one run, keyed by the stop sequences of the trip.
nonisolated struct ActiveRouteTripTimings: Hashable, Sendable {
    nonisolated struct Event: Hashable, Sendable {
        let scheduled: Date
        let realtime: Date?
        var isCancelled = false
        /// The time was reported after the fact rather than predicted.
        var isObserved = false
    }

    nonisolated struct Stop: Hashable, Sendable {
        let sequence: Int
        let arrival: Event?
        let departure: Event?
        let platform: String?
    }

    let stops: [Stop]
    let isCancelled: Bool
    /// `false` when the provider had no live data for the run at all.
    let liveDataAvailable: Bool

    func stop(sequence: Int) -> Stop? {
        stops.first { $0.sequence == sequence }
    }
}

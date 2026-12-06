import Foundation
import MobiliteitKit

extension MobiliteitRouteService: ActiveRouteRealtimeService {
    nonisolated var isAvailable: Bool { engine.hasRealtimeProvider }

    /// Reads each upcoming run of the route from ATP and applies the times.
    nonisolated func refreshedOption(_ option: RouteOption) async throws -> RouteOption {
        guard engine.hasRealtimeProvider else { throw ActiveRouteRealtimeError.unavailable }
        let now = Date.now
        let legs = option.transitLegs.filter {
            $0.tripInstance != nil && $0.boardingStopSequence != nil
                && ($0.arrivalTime ?? .distantFuture) > now.addingTimeInterval(-60)
        }
        guard !legs.isEmpty else { return option }

        let router = try await engine.router(for: readyDatabaseURL())
        var timings: [String: ActiveRouteTripTimings] = [:]
        var firstError: (any Error)?
        try await withThrowingTaskGroup(of: (String, Result<ActiveRouteTripTimings, any Error>).self) { group in
            var pending = legs.makeIterator()
            func addNext() {
                guard let leg = pending.next(), let run = leg.tripInstance,
                    let boarding = leg.boardingStopSequence
                else { return }
                group.addTask {
                    do {
                        let snapshot = try await router.tripSnapshot(
                            for: TransitInstanceIdentity(
                                feedGeneration: run.feedGeneration,
                                tripID: run.tripID,
                                serviceDate: try GTFSDate(parsing: run.serviceDate)
                            ),
                            boardingSequence: boarding,
                            refreshPolicy: .forceRefresh
                        )
                        return (leg.id, .success(Self.timings(from: snapshot)))
                    } catch {
                        return (leg.id, .failure(error))
                    }
                }
            }
            // Bounded so a long itinerary cannot flood the relay.
            for _ in 0..<4 { addNext() }
            while let (legID, result) = try await group.next() {
                switch result {
                case let .success(run): timings[legID] = run
                case let .failure(error): firstError = firstError ?? error
                }
                addNext()
            }
        }
        try Task.checkCancellation()
        if timings.isEmpty, let firstError { throw firstError }
        return ActiveRouteRealtimeMapper.apply(timings, to: option)
    }

    private nonisolated static func timings(from snapshot: TransitTripSnapshot) -> ActiveRouteTripTimings {
        func event(_ timing: TransitTripTiming?) -> ActiveRouteTripTimings.Event? {
            timing.map {
                .init(
                    scheduled: $0.scheduled,
                    realtime: $0.realtime,
                    isCancelled: $0.isCancelled,
                    isObserved: $0.prognosisType?.uppercased() == "REPORTED"
                )
            }
        }
        return .init(
            stops: snapshot.stops.map {
                .init(
                    sequence: $0.sequence,
                    arrival: event($0.arrival),
                    departure: event($0.departure),
                    platform: $0.platform
                )
            },
            isCancelled: snapshot.isCancelled,
            liveDataAvailable: snapshot.liveDataAvailable
        )
    }
}

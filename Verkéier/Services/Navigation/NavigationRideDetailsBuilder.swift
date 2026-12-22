import Foundation

/// Reads a ride's stop times, and what comes after the rider's stop, from the
/// live details of its run.
nonisolated enum NavigationRideDetailsBuilder {
    static func details(for ride: NavigationRide, from snapshot: TripDetailSnapshot) -> NavigationRideDetails? {
        var runs: [TripDetailSnapshot] = [snapshot]
        runs += snapshot.continuations.prefix(max(0, ride.legs.count - 1)).map(\.snapshot)
        guard runs.count == ride.legs.count else { return nil }

        var visits: [TripStopEntry] = []
        for (index, leg) in ride.legs.enumerated() {
            guard let boarding = leg.boardingStopSequence, let alighting = leg.alightingStopSequence else { return nil }
            // The stop where the number changes is counted once.
            let rest = runs[index].stops.filter { index == 0 ? $0.sequence >= boarding : $0.sequence > boarding }
            // The last leg may reach further than planned, after staying on.
            visits +=
                index == ride.legs.count - 1
                ? Array(rest.prefix(max(0, ride.stops.count - visits.count)))
                : rest.filter { $0.sequence <= alighting }
        }
        guard visits.count == ride.stops.count, let lastRun = runs.last, let end = visits.last else { return nil }
        var times = visits.map { $0.arrival?.effective ?? $0.departure?.effective }
        times[0] = ride.departure ?? times[0]
        let later = lastRun.stops.filter { $0.sequence > end.sequence }
        let path = onwardPath(after: ride, in: lastRun, later: later)
        var along = 0.0
        let onward = later.map { entry -> NavigationRideStop in
            let coordinate = RouteMapCoordinate(entry.stop.location)
            let match = path.match(coordinate, after: .init(along: along, backtrack: 0, jumpPenalty: 0.05))
            along = max(along, match?.along ?? along)
            return NavigationRideStop(
                name: entry.stop.name.stationDisplayName(hidingLocality: ride.mode == .tram),
                coordinate: coordinate,
                along: along,
                legIndex: ride.legs.count - 1,
                time: entry.arrival?.effective ?? entry.departure?.effective
            )
        }
        return NavigationRideDetails(
            stopTimes: times,
            onwardStops: onward,
            onwardPath: onward.isEmpty ? nil : path
        )
    }

    /// The rest of the run's line, starting where the rider gets off.
    private static func onwardPath(
        after ride: NavigationRide,
        in run: TripDetailSnapshot,
        later: [TripStopEntry]
    ) -> PathGeometry {
        let stop = ride.alightingStop.coordinate
        let line = run.mapOverlay.segments.first { $0.id == "full-run" }?.coordinates ?? []
        let shape = PathGeometry(line)
        if !run.isApproximateRoute, let boarding = shape.match(ride.boardingStop.coordinate),
            let alighting = shape.match(
                stop,
                after: .init(along: boarding.along, backtrack: 0, jumpPenalty: 0.01)
            )
        {
            let rest = shape.slice(from: alighting.along, to: shape.length)
            if rest.count >= 2 { return PathGeometry(rest) }
        }
        return PathGeometry([stop] + later.map { RouteMapCoordinate($0.stop.location) })
    }
}

nonisolated extension TripStopTiming {
    fileprivate var effective: Date { realtime ?? scheduled }
}

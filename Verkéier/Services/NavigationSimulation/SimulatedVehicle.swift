#if DEBUG || targetEnvironment(simulator)
import Foundation

/// How a vehicle moves between two stops: it stands for a moment, then drives
/// evenly, so it is where its times say it is.
nonisolated enum VehicleMovement {
    private static let standing: TimeInterval = 20

    /// Metres from the first stop. Nil before the vehicle has left it.
    static func along(_ stops: [(leaves: Date, along: Double)], at now: Date) -> Double? {
        guard let first = stops.first, let last = stops.last, now >= first.leaves else { return nil }
        for (start, end) in zip(stops, stops.dropFirst()) where now < end.leaves {
            let time = end.leaves.timeIntervalSince(start.leaves)
            let drive = time - min(standing, time / 3)
            let part = max(0, 1 - end.leaves.timeIntervalSince(now) / max(1, drive))
            return start.along + (end.along - start.along) * part
        }
        return last.along
    }
}

/// The vehicle the simulated rider sits in, from their stop to the end of its
/// line, also where it goes on under another number.
nonisolated struct SimulatedVehicle: Sendable {
    let runs: [SimulatedRun]
    let path: PathGeometry
    private let stops: [(time: Date, along: Double)]

    /// - Parameter lines: The boarded line, then the ones it continues as.
    init?(run: SimulatedRun, from stop: Int, continuingAs others: [SimulatedLine], builder: SimulatedTripBuilder) {
        guard let line = builder.line(run.lineID), let start = builder.departure(of: run) else { return nil }
        var coordinates = line.path.slice(from: line.along[stop], to: line.path.length)
        var stops = line.stops.indices.dropFirst(stop).map {
            (time: start.addingTimeInterval(line.stops[$0].after), along: line.along[$0] - line.along[stop])
        }
        var runs = [run]
        for other in others {
            let next = SimulatedRun(other, number: run.number)
            guard let start = builder.departure(of: next), let end = stops.last?.along else { return nil }
            coordinates += other.path.coordinates.dropFirst()
            stops += other.stops.indices.dropFirst().map {
                (time: start.addingTimeInterval(other.stops[$0].after), along: end + other.along[$0])
            }
            runs.append(next)
        }
        path = PathGeometry(coordinates)
        self.stops = stops
        self.runs = runs
    }

    var stopCount: Int { stops.count }

    func along(ofStop index: Int) -> Double { stops[min(max(0, index), stops.count - 1)].along }

    func along(at now: Date, delay: TimeInterval) -> Double {
        VehicleMovement.along(stops.map { ($0.time.addingTimeInterval(delay), $0.along) }, at: now) ?? 0
    }
}
#endif

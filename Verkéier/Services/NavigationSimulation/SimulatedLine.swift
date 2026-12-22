#if DEBUG || targetEnvironment(simulator)
import Foundation

/// A line with the stops and shape the simulated trips need.
nonisolated struct SimulatedLine: Identifiable, Sendable {
    struct Stop: Sendable {
        let name: String
        let latitude: Double
        let longitude: Double
        /// Seconds after leaving the first stop.
        let after: TimeInterval

        init(_ name: String, _ latitude: Double, _ longitude: Double, after: TimeInterval) {
            self.name = name
            self.latitude = latitude
            self.longitude = longitude
            self.after = after
        }

        var coordinate: RouteMapCoordinate { .init(latitude: latitude, longitude: longitude) }
        var point: LocationPoint { .init(name: name, latitude: latitude, longitude: longitude) }
    }

    let id: String
    let name: String
    let mode: TransportMode
    let headsign: String
    let stops: [Stop]
    let path: PathGeometry
    /// Metres from the first stop to each stop.
    let along: [Double]

    init(id: String, name: String, mode: TransportMode, headsign: String, stops: [Stop], shape: String) {
        let line = (try? ValhallaWalkingRouter.decodePolyline6(shape)) ?? stops.map(\.coordinate)
        self.init(id: id, name: name, mode: mode, headsign: headsign, stops: stops, path: PathGeometry(line))
    }

    private init(
        id: String,
        name: String,
        mode: TransportMode,
        headsign: String,
        stops: [Stop],
        path: PathGeometry
    ) {
        self.id = id
        self.name = name
        self.mode = mode
        self.headsign = headsign
        self.stops = stops
        self.path = path
        var last = 0.0
        along = stops.indices.map { index in
            if index == stops.count - 1 { return path.length }
            let match = path.match(
                stops[index].coordinate,
                after: .init(along: last, backtrack: 0, jumpPenalty: 0.05)
            )
            last = index == 0 ? 0 : max(last, match?.along ?? last)
            return last
        }
    }

    /// The same line in the other direction.
    func reversed(id: String, headsign: String) -> SimulatedLine {
        let end = stops.last?.after ?? 0
        return .init(
            id: id,
            name: name,
            mode: mode,
            headsign: headsign,
            stops: stops.reversed().map { .init($0.name, $0.latitude, $0.longitude, after: end - $0.after) },
            path: PathGeometry(path.coordinates.reversed())
        )
    }
}

/// One vehicle on a line. Run 0 is the one the trip was planned with.
nonisolated struct SimulatedRun: Hashable, Sendable {
    let lineID: String
    let number: Int

    var tripID: String { "\(lineID)#\(number)" }

    init(_ line: SimulatedLine, number: Int = 0) {
        lineID = line.id
        self.number = number
    }

    init?(tripID: String?) {
        guard let parts = tripID?.split(separator: "#"), parts.count == 2, let number = Int(parts[1]) else {
            return nil
        }
        lineID = String(parts[0])
        self.number = number
    }
}
#endif

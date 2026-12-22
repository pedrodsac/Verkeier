import Foundation

/// A line with the distance of every point from its start. Navigation uses it to
/// place the rider along a walk or a ride.
nonisolated struct PathGeometry: Codable, Hashable, Sendable {
    let coordinates: [RouteMapCoordinate]
    /// Metres from the start to each coordinate.
    let distances: [Double]

    var length: Double { distances.last ?? 0 }
    var isEmpty: Bool { coordinates.count < 2 }

    init(_ coordinates: [RouteMapCoordinate]) {
        var total = 0.0
        var distances: [Double] = []
        distances.reserveCapacity(coordinates.count)
        for (index, coordinate) in coordinates.enumerated() {
            if index > 0 { total += Self.meters(from: coordinates[index - 1], to: coordinate) }
            distances.append(total)
        }
        self.coordinates = coordinates
        self.distances = distances
    }

    /// The straight distance, flat-earth. Precise to centimetres over the few
    /// kilometres navigation compares, and fast enough for every location update.
    static func meters(from start: RouteMapCoordinate, to end: RouteMapCoordinate) -> Double {
        let offset = vector(from: start, to: end)
        return (offset.x * offset.x + offset.y * offset.y).squareRoot()
    }

    /// Metres east and north.
    private static func vector(from start: RouteMapCoordinate, to end: RouteMapCoordinate) -> (x: Double, y: Double) {
        let latitude = (start.latitude + end.latitude) / 2 * .pi / 180
        return (
            (end.longitude - start.longitude) * 111_320 * cos(latitude),
            (end.latitude - start.latitude) * 111_195
        )
    }

    private static func bearing(from start: RouteMapCoordinate, to end: RouteMapCoordinate) -> Double {
        let offset = vector(from: start, to: end)
        let degrees = atan2(offset.x, offset.y) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }

    /// The smallest angle between two compass directions, 0 to 180.
    static func angle(between first: Double, and second: Double) -> Double {
        let difference = abs(first - second).truncatingRemainder(dividingBy: 360)
        return min(difference, 360 - difference)
    }

    /// The index of the segment that contains `distance`.
    private func segment(at distance: Double) -> Int {
        guard coordinates.count > 1 else { return 0 }
        var low = 0
        var high = coordinates.count - 2
        while low < high {
            let middle = (low + high + 1) / 2
            if distances[middle] <= distance { low = middle } else { high = middle - 1 }
        }
        return low
    }

    func coordinate(at distance: Double) -> RouteMapCoordinate? {
        guard let first = coordinates.first, let last = coordinates.last else { return nil }
        if distance <= 0 { return first }
        if distance >= length { return last }
        let index = segment(at: distance)
        let span = distances[index + 1] - distances[index]
        let share = span > 0 ? (distance - distances[index]) / span : 0
        let start = coordinates[index]
        let end = coordinates[index + 1]
        return RouteMapCoordinate(
            latitude: start.latitude + (end.latitude - start.latitude) * share,
            longitude: start.longitude + (end.longitude - start.longitude) * share
        )
    }

    /// The compass direction of the line, measured over the next few metres so a
    /// tiny kink does not decide it.
    func bearing(at distance: Double, over span: Double = 12) -> Double? {
        guard !isEmpty else { return nil }
        let start = min(max(0, distance), max(0, length - span))
        guard let from = coordinate(at: start), let to = coordinate(at: start + span), from != to else { return nil }
        return Self.bearing(from: from, to: to)
    }

    /// The part between two distances, for drawing.
    func slice(from start: Double, to end: Double) -> [RouteMapCoordinate] {
        let start = max(0, start)
        let end = min(length, end)
        guard end > start, let first = coordinate(at: start), let last = coordinate(at: end) else { return [] }
        let inner = zip(coordinates, distances).filter { $0.1 > start && $0.1 < end }.map(\.0)
        return [first] + inner + [last]
    }
}

// MARK: - Matching

nonisolated extension PathGeometry {
    struct Match: Hashable, Sendable {
        /// Metres from the start of the line.
        let along: Double
        /// Metres away from the line.
        let offset: Double
    }

    /// How a position may move along the line since the last one.
    struct Continuity: Hashable, Sendable {
        let along: Double
        /// Metres it may go back.
        let backtrack: Double
        /// How many metres of offset one metre of skipping ahead is worth. It
        /// keeps a loop or a parallel street from pulling the rider forward.
        let jumpPenalty: Double
    }

    /// The place on the line that fits a position best.
    func match(_ position: RouteMapCoordinate, after previous: Continuity? = nil) -> Match? {
        guard !isEmpty else { return nil }
        let earliest = previous.map { $0.along - $0.backtrack } ?? 0
        var best: (match: Match, cost: Double)?
        for index in 0..<(coordinates.count - 1) where distances[index + 1] >= earliest {
            let start = coordinates[index]
            let line = Self.vector(from: start, to: coordinates[index + 1])
            let point = Self.vector(from: start, to: position)
            let squared = line.x * line.x + line.y * line.y
            let span = distances[index + 1] - distances[index]
            var share = squared > 0 ? (point.x * line.x + point.y * line.y) / squared : 0
            share = min(max(share, 0), 1)
            if distances[index] + share * span < earliest, span > 0 {
                share = min(1, (earliest - distances[index]) / span)
            }
            let x = point.x - share * line.x
            let y = point.y - share * line.y
            let match = Match(along: distances[index] + share * span, offset: (x * x + y * y).squareRoot())
            let jump = previous.map { max(0, match.along - $0.along) * $0.jumpPenalty } ?? 0
            let cost = match.offset + jump
            if best.map({ cost < $0.cost }) ?? true { best = (match, cost) }
        }
        return best?.match
    }
}

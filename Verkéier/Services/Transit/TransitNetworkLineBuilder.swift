import Foundation

/// Reduces a feed's shapes to the lines worth drawing for the network.
///
/// Many trips share one track: return directions, short workings and variants
/// that skip a branch. Drawing every shape stacks dozens of identical strokes,
/// so a shape is kept only when enough of it runs where no longer shape of the
/// same mode already does.
nonisolated enum TransitNetworkLineBuilder {
    /// Grid cell size, about 33 m in each direction at Luxembourg's latitude.
    private static let latitudeCell = 0.0003
    private static let longitudeCell = 0.00045
    /// Distance between sample points along a shape, in degrees of latitude (about 15 m).
    private static let sampleStep = 0.000135

    private struct Cell: Hashable {
        let x: Int
        let y: Int
    }

    /// Returns the lines to draw, longest first within each mode.
    /// - Parameter maximumCoveredFraction: a shape whose samples already lie on
    ///   kept lines at least this often is dropped.
    static func lines(
        from candidates: [TransitNetworkLine],
        maximumCoveredFraction: Double = 0.9
    ) -> [TransitNetworkLine] {
        let sampled =
            candidates
            .filter { $0.coordinates.count >= 2 }
            .map { (line: $0, cells: cells(along: $0.coordinates)) }
            .sorted { lhs, rhs in
                lhs.cells.count != rhs.cells.count ? lhs.cells.count > rhs.cells.count : lhs.line.id < rhs.line.id
            }

        var coveredByMode: [TransportMode: Set<Cell>] = [:]
        var kept: [TransitNetworkLine] = []
        for (line, cells) in sampled {
            let covered = coveredByMode[line.mode, default: []]
            let coveredCount = cells.count { isCovered($0, by: covered) }
            guard cells.isEmpty || Double(coveredCount) / Double(cells.count) < maximumCoveredFraction else {
                continue
            }
            kept.append(line)
            coveredByMode[line.mode, default: []].formUnion(cells)
        }
        return kept
    }

    /// The distinct grid cells a shape passes through, sampled every ~15 m.
    private static func cells(along coordinates: [RouteMapCoordinate]) -> [Cell] {
        var seen = Set<Cell>()
        var ordered: [Cell] = []
        func visit(_ latitude: Double, _ longitude: Double) {
            let cell = Cell(
                x: Int((longitude / longitudeCell).rounded(.down)),
                y: Int((latitude / latitudeCell).rounded(.down))
            )
            if seen.insert(cell).inserted { ordered.append(cell) }
        }
        for (start, end) in zip(coordinates, coordinates.dropFirst()) {
            let deltaLatitude = end.latitude - start.latitude
            // Longitude degrees are shorter here; scale them to compare distances.
            let deltaLongitude = (end.longitude - start.longitude) * (latitudeCell / longitudeCell)
            let steps = max(1, Int((hypot(deltaLatitude, deltaLongitude) / sampleStep).rounded(.up)))
            for step in 0..<steps {
                let fraction = Double(step) / Double(steps)
                visit(
                    start.latitude + (end.latitude - start.latitude) * fraction,
                    start.longitude + (end.longitude - start.longitude) * fraction
                )
            }
        }
        if let last = coordinates.last { visit(last.latitude, last.longitude) }
        return ordered
    }

    /// A cell counts as covered when it or a neighbour lies on a kept line, so
    /// parallel tracks a few metres apart still match.
    private static func isCovered(_ cell: Cell, by covered: Set<Cell>) -> Bool {
        for dx in -1...1 {
            for dy in -1...1 where covered.contains(Cell(x: cell.x + dx, y: cell.y + dy)) {
                return true
            }
        }
        return false
    }
}

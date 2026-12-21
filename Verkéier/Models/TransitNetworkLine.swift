import Foundation

/// One drawn path of the train or tram network, taken from a GTFS shape.
nonisolated struct TransitNetworkLine: Hashable, Identifiable, Sendable {
    /// The GTFS shape identifier.
    let id: String
    let mode: TransportMode
    let coordinates: [RouteMapCoordinate]
}

/// The network lines the map can draw, compared by `generation` so map updates
/// never compare thousands of coordinates.
nonisolated struct TransitNetworkLines: Equatable, Sendable {
    let generation: Int
    let lines: [TransitNetworkLine]

    static let empty = TransitNetworkLines(generation: 0, lines: [])

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.generation == rhs.generation
    }
}

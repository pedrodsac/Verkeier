import Foundation

/// What navigation draws on the map, and where the camera looks.
nonisolated struct NavigationMapState: Equatable, Sendable {
    /// The part of the route being travelled now.
    struct Path: Equatable, Sendable {
        /// Changes with the line, so the map replaces it only then.
        let id: String
        let mode: TransportMode
        let coordinates: [RouteMapCoordinate]
    }

    struct Goal: Equatable, Sendable {
        let coordinate: RouteMapCoordinate
        let title: String
        /// Nil for the destination.
        let mode: TransportMode?
    }

    enum Camera: Equatable, Sendable {
        /// The rider moved the map.
        case free
        /// Behind the rider, who stays in the lower part of the free area.
        case follow(RouteMapCoordinate, heading: Double, metersPerPoint: Double)
        case fit([RouteMapCoordinate])
    }

    var path: Path?
    /// Share of the path behind the rider, 0 to 1.
    var progress = 0.0
    /// A short piece of the path around the next turn, ending in an arrow.
    var turn: [RouteMapCoordinate] = []
    var goal: Goal?
    /// Everything after this step, and the stops of the ride.
    var rest: RouteMapOverlay
    /// Compass degrees the rider moves in, when known.
    var course: Double?
    var camera = Camera.free
}

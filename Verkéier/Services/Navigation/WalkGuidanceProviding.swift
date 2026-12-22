import Foundation

/// How a guided path is travelled.
nonisolated enum GuidedTransport: String, Codable, Hashable, Sendable {
    case walking, bicycle
}

/// Calculates a path with turns on this phone, from the installed street map.
nonisolated protocol WalkGuidanceProviding: Sendable {
    func guidance(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport
    ) async throws -> WalkGuidance
}

nonisolated struct UnavailableWalkGuidanceProvider: WalkGuidanceProviding {
    func guidance(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport
    ) async throws -> WalkGuidance {
        throw WalkingRoutingError.datasetUnavailable
    }
}

/// A straight walk without turns, for previews and tests.
nonisolated struct FixtureWalkGuidanceProvider: WalkGuidanceProviding {
    func guidance(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport
    ) async throws -> WalkGuidance {
        let path = PathGeometry([RouteMapCoordinate(origin), RouteMapCoordinate(destination)])
        return WalkGuidance(
            path: path,
            duration: path.length / 1.2,
            turns: [],
            firstStreet: nil,
            destinationSide: nil
        )
    }
}

nonisolated enum WalkGuidanceRequest {
    /// The planner asks for no instructions, which is faster. Guidance asks for
    /// them in English, only to recognise crossings.
    static func json(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport,
        minimumReachability: Int,
        avoiding avoided: [RouteMapCoordinate] = []
    ) throws -> String {
        struct Waypoint: Encodable {
            let lat: Double
            let lon: Double
            let minimum_reachability: Int
        }
        struct Point: Encodable {
            let lat: Double
            let lon: Double
        }
        struct Bicycle: Encodable {
            // Rental bikes on city streets: moderate speed, few hills, small roads.
            var bicycle_type = "City"
            var cycling_speed = 15
            var use_hills = 0.2
            var use_roads = 0.25
        }
        struct Options: Encodable { var bicycle = Bicycle() }
        struct Request: Encodable {
            let locations: [Waypoint]
            let costing: String
            let costing_options: Options?
            let exclude_locations: [Point]?
            var units = "kilometers"
            var language = "en-US"
            var directions_type = "instructions"
            var shape_format = "polyline6"
        }
        func waypoint(_ point: LocationPoint) -> Waypoint {
            Waypoint(lat: point.latitude, lon: point.longitude, minimum_reachability: minimumReachability)
        }
        let request = Request(
            locations: [waypoint(origin), waypoint(destination)],
            costing: transport == .walking ? "pedestrian" : "bicycle",
            costing_options: transport == .bicycle ? Options() : nil,
            exclude_locations: avoided.isEmpty ? nil : avoided.map { Point(lat: $0.latitude, lon: $0.longitude) }
        )
        return String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
    }
}

extension LocalFirstWalkingRouter: WalkGuidanceProviding {
    func guidance(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport
    ) async throws -> WalkGuidance {
        try await withLocalRouter {
            try await $0.guidance(from: origin, to: destination, by: transport)
        }
    }
}

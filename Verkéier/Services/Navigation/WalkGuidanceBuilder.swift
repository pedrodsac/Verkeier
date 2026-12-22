import Foundation

/// The part of a Valhalla answer that describes turns.
nonisolated struct WalkGuidanceResponse: Decodable {
    struct Maneuver: Decodable {
        let type: Int
        let instruction: String?
        let streetNames: [String]?
        let beginShapeIndex: Int

        enum CodingKeys: String, CodingKey {
            case type, instruction
            case streetNames = "street_names"
            case beginShapeIndex = "begin_shape_index"
        }
    }

    struct Leg: Decodable {
        let shape: String
        let maneuvers: [Maneuver]
    }

    struct Summary: Decodable { let time: Double }

    struct Trip: Decodable {
        let status: Int
        let summary: Summary
        let legs: [Leg]
    }

    let trip: Trip
}

/// Turns Valhalla's maneuvers into the turns a rider needs.
nonisolated enum WalkGuidanceBuilder {
    static func guidance(from data: Data, for transport: GuidedTransport) throws -> WalkGuidance {
        let trip = try JSONDecoder().decode(WalkGuidanceResponse.self, from: data).trip
        guard trip.status == 0, let leg = trip.legs.first else { throw WalkingRoutingError.noRoute }
        let coordinates = try ValhallaWalkingRouter.decodePolyline6(leg.shape)
        guard coordinates.count >= 2 else { throw WalkingRoutingError.invalidResponse }
        return guidance(
            coordinates: coordinates,
            duration: trip.summary.time,
            maneuvers: leg.maneuvers,
            for: transport
        )
    }

    /// - Parameter duration: Valhalla's own walking time, before calibration.
    static func guidance(
        coordinates: [RouteMapCoordinate],
        duration: TimeInterval,
        maneuvers: [WalkGuidanceResponse.Maneuver],
        for transport: GuidedTransport = .walking
    ) -> WalkGuidance {
        let path = PathGeometry(coordinates)
        var turns: [WalkTurn] = []
        for maneuver in maneuvers {
            guard let kind = kind(of: maneuver), path.distances.indices.contains(maneuver.beginShapeIndex) else {
                continue
            }
            turns.append(
                WalkTurn(
                    id: turns.count,
                    kind: kind,
                    distance: path.distances[maneuver.beginShapeIndex],
                    // The crossed street has no name in the data, and naming the
                    // next one would send the rider the wrong way.
                    street: kind == .crossing ? nil : streetName(in: maneuver.streetNames)
                )
            )
        }
        return WalkGuidance(
            path: path,
            duration: transport == .walking
                ? WalkingDurationCalibration.adjusted(duration) : path.length / BikeShareRoutePlanner.ridingSpeed,
            turns: turns,
            firstStreet: maneuvers.first.flatMap { streetName(in: $0.streetNames) },
            destinationSide: maneuvers.last.flatMap { side(ofDestination: $0.type) }
        )
    }

    /// Nil for what is not a turn: the start, the destination, and going on.
    private static func kind(of maneuver: WalkGuidanceResponse.Maneuver) -> WalkTurn.Kind? {
        if (4...6).contains(maneuver.type) { return nil }
        // Valhalla has no field for a crossing. This English sentence, which
        // riders never see, is the only sign of one. `WalkGuidanceBuilderTests`
        // fails if the wording changes; the step then becomes a normal turn.
        if maneuver.instruction?.localizedCaseInsensitiveContains("crosswalk") == true { return .crossing }
        return switch maneuver.type {
        case 9, 18, 20, 23, 37: .slightRight
        case 10: .right
        case 11: .sharpRight
        case 12, 13: .turnAround
        case 14: .sharpLeft
        case 15: .left
        case 16, 19, 21, 24, 38: .slightLeft
        case 39: .lift
        case 40: .stairs
        case 41: .escalator
        default: nil
        }
    }

    private static func side(ofDestination type: Int) -> WalkGuidance.Side? {
        switch type {
        case 5: .right
        case 6: .left
        default: nil
        }
    }

    /// The first real name. Road numbers such as "N 7" are not on street signs
    /// a walker can read.
    private static func streetName(in names: [String]?) -> String? {
        names?.first { $0.wholeMatch(of: /[A-Z]{1,3} ?\d+[A-Za-z]?/) == nil && !$0.isEmpty }
    }
}

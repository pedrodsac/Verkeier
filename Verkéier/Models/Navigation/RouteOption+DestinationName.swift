import Foundation

nonisolated extension RouteOption {
    /// Planned routes end at a point without a name. The name of the place the
    /// rider chose says where the trip goes.
    func namingDestination(_ name: String?) -> RouteOption {
        guard plan.destination.name == nil, let name, !name.isEmpty else { return self }
        let destination = LocationPoint(
            id: plan.destination.id,
            name: name,
            latitude: plan.destination.latitude,
            longitude: plan.destination.longitude,
            transitStopID: plan.destination.transitStopID
        )
        return RouteOption(
            id: id,
            plan: RoutePlan(
                id: plan.id,
                origin: plan.origin,
                destination: destination,
                expectedTravelTime: plan.expectedTravelTime,
                distanceMeters: plan.distanceMeters,
                legs: plan.legs,
                dataSource: plan.dataSource
            ),
            mapOverlay: mapOverlay,
            feasibility: feasibility,
            statusEvidence: statusEvidence,
            validationContext: validationContext,
            refinementToken: refinementToken
        )
    }
}

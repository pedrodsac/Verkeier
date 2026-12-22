import Foundation

/// A walk between two points of the route.
nonisolated struct NavigationWalk: Codable, Hashable, Sendable {
    let origin: LocationPoint
    let destination: LocationPoint
    /// The planner's figures, used until a fresh path is measured.
    let plannedDuration: TimeInterval
    let plannedPath: [RouteMapCoordinate]
}

/// A vel'OH! ride from one station to another.
nonisolated struct NavigationBike: Codable, Hashable, Sendable {
    var pickup: BikeShareStation
    var dropoff: BikeShareStation
    /// Bicycle route once measured, the planner's line until then.
    var path: PathGeometry
    var duration: TimeInterval
}

/// One part of the route the rider has to do.
nonisolated enum NavigationStep: Codable, Hashable, Sendable {
    case walk(NavigationWalk)
    case ride(NavigationRide)
    case bike(NavigationBike)

    var ride: NavigationRide? {
        if case let .ride(ride) = self { ride } else { nil }
    }

    var walk: NavigationWalk? {
        if case let .walk(walk) = self { walk } else { nil }
    }

    var bike: NavigationBike? {
        if case let .bike(bike) = self { bike } else { nil }
    }
}

/// The route being followed.
nonisolated struct NavigationTrip: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let startedAt: Date
    /// The route as the planner knows it, with the latest live times.
    private(set) var option: RouteOption
    private(set) var steps: [NavigationStep]
    let destination: LocationPoint

    init?(id: UUID = UUID(), option: RouteOption, startedAt: Date) {
        var steps = Self.steps(from: option.plan.legs)
        guard let first = steps.first else { return nil }
        if first.walk == nil {
            // The rider may be somewhere else than where the route begins.
            let start =
                switch first {
                case let .ride(ride): ride.firstLeg.origin
                case let .bike(bike): bike.pickup.location
                case let .walk(walk): walk.destination
                }
            steps.insert(
                .walk(.init(origin: start, destination: start, plannedDuration: 0, plannedPath: [])),
                at: 0
            )
        }
        self.id = id
        self.startedAt = startedAt
        self.option = option
        self.steps = steps
        destination = option.plan.destination
    }

    static func steps(from legs: [RoutePlan.Leg]) -> [NavigationStep] {
        var steps: [NavigationStep] = []
        var joined: [RoutePlan.Leg] = []
        func finishRide() {
            if let ride = NavigationRide(legs: joined) { steps.append(.ride(ride)) }
            joined = []
        }
        for leg in legs {
            switch leg.transportKind {
            case .transit:
                if let previous = joined.last,
                    leg.continuesInSeatFromTripID == nil || leg.continuesInSeatFromTripID != previous.tripId
                {
                    finishRide()
                }
                joined.append(leg)
            case .bikeShare:
                finishRide()
                guard let details = leg.bikeShareDetails else { continue }
                steps.append(
                    .bike(
                        NavigationBike(
                            pickup: details.pickupStation,
                            dropoff: details.returnStation,
                            path: PathGeometry(leg.mapCoordinates),
                            duration: leg.plannedDuration
                        )
                    )
                )
            case .walking, .automobile, .unknown:
                finishRide()
                steps.append(
                    .walk(
                        NavigationWalk(
                            origin: leg.origin,
                            destination: leg.destination,
                            plannedDuration: leg.plannedDuration,
                            plannedPath: leg.mapCoordinates
                        )
                    )
                )
            }
        }
        finishRide()
        return steps
    }

    /// The first ride at or after a step.
    func nextRide(from index: Int) -> (index: Int, ride: NavigationRide)? {
        for (offset, step) in steps.enumerated() where offset >= index {
            if let ride = step.ride { return (offset, ride) }
        }
        return nil
    }

    var arrival: Date? { option.arrivalTime }
}

// MARK: - Updating

nonisolated extension NavigationTrip {
    /// Takes new live times. The steps stay the same.
    /// `passedStop` tells how far the ride at a step has come.
    mutating func update(with refreshed: RouteOption, passedStop: (Int) -> Int, at now: Date) {
        option = refreshed
        let legs = Dictionary(refreshed.plan.legs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in steps.indices {
            guard var ride = steps[index].ride else { continue }
            ride.update(with: legs, passedStop: passedStop(index), at: now)
            steps[index] = .ride(ride)
        }
    }

    mutating func updateRide(at index: Int, _ change: (inout NavigationRide) -> Void) {
        guard steps.indices.contains(index), var ride = steps[index].ride else { return }
        change(&ride)
        steps[index] = .ride(ride)
    }

    mutating func updateBike(at index: Int, _ change: (inout NavigationBike) -> Void) {
        guard steps.indices.contains(index), var bike = steps[index].bike else { return }
        change(&bike)
        steps[index] = .bike(bike)
    }

    /// Keeps the steps before `index` and follows `replacement` from there.
    mutating func replaceSteps(from index: Int, with replacement: RouteOption) {
        let kept = Array(steps.prefix(index))
        let keptLegs = kept.flatMap { step in
            step.ride?.legs ?? []
        }
        steps = kept + Self.steps(from: replacement.plan.legs)
        // Finished rides stay in the route so the whole trip can be shown.
        let legs = keptLegs + replacement.plan.legs
        option = RouteOption(
            id: replacement.id,
            plan: RoutePlan(
                id: replacement.plan.id,
                origin: option.plan.origin,
                destination: destination,
                expectedTravelTime: replacement.plan.expectedTravelTime,
                distanceMeters: replacement.plan.distanceMeters,
                legs: legs,
                dataSource: replacement.plan.dataSource
            ),
            mapOverlay: RouteMapOverlayBuilder.itinerary(legs: legs)
        )
    }
}

nonisolated extension RoutePlan.Leg {
    fileprivate var plannedDuration: TimeInterval {
        guard let departureTime, let arrivalTime else { return (distanceMeters ?? 0) / 1.2 }
        return max(0, arrivalTime.timeIntervalSince(departureTime))
    }
}

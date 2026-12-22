import Foundation

/// Noticing that the route no longer works, and following another one.
nonisolated extension NavigationReducer {
    // MARK: Detecting

    static func cancelledID(_ leg: RoutePlan.Leg) -> String { "cancelled-\(leg.id)" }

    /// Looks for a cancelled ride, then for one that leaves too early.
    mutating func detectLostConnections() {
        guard state.phase != .arrived, state.problem?.kind.endsWithStep != true else { return }
        if let cancelled = cancelledRide() {
            state.missingSince = nil
            return raise(cancelled)
        }
        guard let lost = state.connections(at: now).first(where: { $0.spare < -tuning.missMargin }) else {
            state.missingSince = nil
            state.missingLegID = nil
            state.problem = nil
            return
        }
        let leg = lost.ride.firstLeg
        if state.missingLegID != leg.id || state.missingSince == nil {
            state.missingLegID = leg.id
            state.missingSince = now
        }
        guard let since = state.missingSince, now.timeIntervalSince(since) >= tuning.missTime else { return }
        raise(
            .init(
                id: "missed-\(leg.id)",
                kind: .missedConnection,
                subject: lost.ride.lineName,
                subjectMode: lost.ride.mode,
                subjectTime: lost.ride.departure,
                place: lost.ride.boardingStop.name,
                reachedAt: lost.reachedAt,
                severity: -lost.spare
            )
        )
    }

    private func cancelledRide() -> NavigationProblem? {
        let first = state.phase == .riding ? state.stepIndex + 1 : state.stepIndex
        guard let lost = state.trip.steps.dropFirst(first).compactMap(\.ride).first(where: \.isCancelled) else {
            return nil
        }
        return .init(
            id: Self.cancelledID(lost.firstLeg),
            kind: .cancelled,
            subject: lost.lineName,
            subjectMode: lost.mode,
            subjectTime: lost.firstLeg.scheduledDepartureTime ?? lost.departure,
            place: lost.boardingStop.name,
            reachedAt: nil,
            severity: 0
        )
    }

    mutating func raiseMissedRide(_ ride: NavigationRide) {
        raise(
            .init(
                id: "left-\(ride.firstLeg.id)",
                kind: .missedRide,
                subject: ride.lineName,
                subjectMode: ride.mode,
                subjectTime: ride.departure,
                place: ride.boardingStop.name,
                reachedAt: nil,
                severity: 0
            )
        )
    }

    mutating func raisePassedStop(planned: NavigationRide, next: NavigationRide) {
        state.problem = nil
        raise(
            .init(
                id: "passed-\(planned.lastLeg.id)",
                kind: .passedStop,
                subject: planned.leg(afterPassing: planned.stops.count - 1).navigationLineName,
                subjectMode: planned.mode,
                subjectTime: nil,
                place: planned.alightingStop.name,
                reachedAt: next.alightingStop.time,
                severity: 0
            )
        )
    }

    mutating func raiseFullStation(_ bike: NavigationBike) {
        raise(
            .init(
                id: "full-\(bike.dropoff.id)",
                kind: .stationFull,
                subject: "vel’OH!",
                subjectMode: .bicycle,
                subjectTime: nil,
                place: bike.dropoff.shortName,
                reachedAt: nil,
                severity: 0
            )
        )
    }

    // MARK: Raising

    mutating func raise(_ problem: NavigationProblem) {
        if let accepted = state.acceptedProblems[problem.id],
            problem.severity < accepted + tuning.problemReturns
        {
            if state.problem?.id == problem.id { state.problem = nil }
            return
        }
        if let current = state.problem, current.id == problem.id {
            let changed = abs(problem.severity - current.severity) >= tuning.problemReturns
            var updated = problem
            updated.search = current.search
            if !changed { updated.severity = current.severity }
            state.problem = updated
            if changed {
                state.problem?.search = .searching
                search(for: updated)
            }
            return
        }
        state.problem = problem
        if problem.search == .searching { search(for: problem) }
        alert("problem-\(problem.id)-\(Int(problem.severity / tuning.problemReturns))", .problems)
    }

    mutating func search(for problem: NavigationProblem) {
        var origin = state.location == .good ? state.fix?.point : nil
        var departure = now
        var index = state.stepIndex
        var goal = NavigationSearch.Goal.route
        switch state.step {
        case .ride where problem.kind.isOffRide:
            origin = state.fix?.point
        case let .ride(ride) where state.phase == .riding:
            origin = LocationPoint(ride.alightingStop)
            departure = max(now, ride.alightingStop.time ?? ride.arrival ?? now)
            index += 1
        case let .ride(ride):
            origin = origin ?? ride.firstLeg.origin
        case let .walk(walk):
            origin = origin ?? walk.origin
        case let .bike(bike):
            if problem.kind == .stationFull {
                goal = .station(full: bike.dropoff)
                origin = origin ?? bike.pickup.location
            } else {
                origin = bike.dropoff.location
                departure = now.addingTimeInterval(state.remainingDuration(at: now))
                index += 1
            }
        case nil:
            return
        }
        guard let origin else { return }
        // After another vehicle, the planned one may still come.
        let isRunLost = problem.kind != .passedStop && problem.kind != .otherVehicle
        let lostRuns = state.trip.steps.dropFirst(state.stepIndex).compactMap(\.ride)
            .filter { isRunLost && problem.id.hasSuffix($0.firstLeg.id) }
            .flatMap(\.legs).compactMap(\.tripInstance)
        effects.append(
            .search(
                .init(
                    problemID: problem.id,
                    goal: goal,
                    origin: origin,
                    departure: departure,
                    destination: state.trip.destination,
                    stepIndex: index,
                    excludedRuns: Set(lostRuns),
                    plannedArrival: state.arrival(at: now)
                )
            )
        )
    }

    // MARK: Switching

    mutating func apply(_ alternative: NavigationAlternative) {
        state.problem = nil
        state.missingSince = nil
        state.missingLegID = nil
        switch alternative.change {
        case let .route(option, stepIndex):
            state.trip.replaceSteps(from: stepIndex, with: option)
            // A new route from a later step leaves the ride under way alone.
            if stepIndex <= state.stepIndex { begin(stepIndex) }
        case let .station(station, path, duration):
            state.trip.updateBike(at: state.stepIndex) {
                $0.dropoff = station
                $0.path = path
                $0.duration = duration
            }
            state.guide.number += 1
            state.guide.isLoading = false
            state.guide.guidance = state.step?.bike?.guidance
            state.guide.along = 0
            state.guide.offPathFixes = 0
            state.guide.offPathSince = nil
        }
    }
}

nonisolated extension NavigationProblem.Kind {
    /// These belong to the step under way and end with it. The others are
    /// checked again with every change.
    var endsWithStep: Bool {
        switch self {
        case .passedStop, .missedRide, .leftEarly, .otherVehicle, .stationFull: true
        case .missedConnection, .cancelled: false
        }
    }
}

nonisolated extension LocationPoint {
    init(_ stop: NavigationRideStop) {
        self.init(name: stop.name, latitude: stop.coordinate.latitude, longitude: stop.coordinate.longitude)
    }
}

import Foundation

/// Noticing that the rider is not on the ride the route is about. They got off
/// too early, or they sit in another vehicle.
nonisolated extension NavigationReducer {
    /// The rider is known not to be on the ride. Stops are not counted meanwhile.
    var isOffRide: Bool { state.problem?.kind.isOffRide == true }

    /// Looks at every position while waiting and riding.
    mutating func checkVehicle(_ fix: NavigationFix, ride: NavigationRide) {
        // Staying on past the stop has rules of its own.
        guard !state.ride.hasStayedOn else { return }
        noteSlowness(fix)
        let match = ride.path.match(fix.coordinate)
        if isBack(fix, ride: ride, match: match) {
            state.problem = nil
            state.ride.farSince = nil
        } else if isInOtherVehicle(fix, ride: ride, match: match) {
            if state.problem?.kind != .otherVehicle { raiseOffRide(.otherVehicle, ride: ride) }
        } else if !isOffRide, state.phase == .riding, let kind = kindOfWalkingOff(fix, ride: ride, match: match) {
            raiseOffRide(kind, ride: ride)
        }
        if state.problem?.kind == .otherVehicle { searchOnceOff(fix) }
    }

    /// Since when, and from where, the rider moves no faster than on foot.
    private mutating func noteSlowness(_ fix: NavigationFix) {
        guard let speed = fix.speed else { return }
        if speed >= tuning.slowBoardedSpeed {
            state.ride.slowSince = nil
            state.ride.slowFrom = nil
        } else if state.ride.slowSince == nil {
            state.ride.slowSince = now
            state.ride.slowFrom = fix.coordinate
        }
    }

    // MARK: Another vehicle

    /// Fast, and far from the ride's line for a while. A detour through the next
    /// street is not far enough.
    private mutating func isInOtherVehicle(
        _ fix: NavigationFix,
        ride: NavigationRide,
        match: PathGeometry.Match?
    ) -> Bool {
        guard ride.hasDrawnLine, let match, match.offset > tuning.otherVehicleDistance + fix.accuracy else {
            state.ride.farSince = nil
            return false
        }
        state.ride.farDate = now
        // Beyond the last stop, the rider stayed on in the right vehicle.
        let hasReachedEnd =
            state.phase == .riding && (state.ride.along ?? match.along) >= ride.path.length - tuning.lineTolerance
        guard let speed = fix.speed, speed > tuning.boardedSpeed, !hasReachedEnd else { return false }
        let since = state.ride.farSince ?? now
        state.ride.farSince = since
        return now.timeIntervalSince(since) >= tuning.otherVehicleTime
    }

    /// The way out starts wherever the rider gets off, so it is searched for then,
    /// and again when they were only standing at a light.
    private mutating func searchOnceOff(_ fix: NavigationFix) {
        guard let problem = state.problem else { return }
        if let since = state.ride.slowSince {
            guard problem.search == .postponed, now.timeIntervalSince(since) >= tuning.offVehicleTime else { return }
            state.ride.searchedFrom = fix.coordinate
            state.problem?.search = .searching
            search(for: problem)
        } else if let start = state.ride.searchedFrom,
            PathGeometry.meters(from: start, to: fix.coordinate) > tuning.otherVehicleDistance
        {
            state.ride.searchedFrom = nil
            state.problem?.search = .postponed
        }
    }

    // MARK: On foot

    /// The vehicle stopped, and since then the rider got well away from there
    /// without ever being faster than on foot.
    private func kindOfWalkingOff(
        _ fix: NavigationFix,
        ride: NavigationRide,
        match: PathGeometry.Match?
    ) -> NavigationProblem.Kind? {
        guard let since = state.ride.slowSince, let start = state.ride.slowFrom else { return nil }
        let time = now.timeIntervalSince(since)
        let distance = PathGeometry.meters(from: start, to: fix.coordinate)
        // Below that pace, it is the vehicle in a traffic jam.
        guard time >= tuning.leftEarlyTime, distance > tuning.leftEarlyDistance + fix.accuracy,
            distance / time >= tuning.leftEarlyPace,
            PathGeometry.meters(from: start, to: ride.alightingStop.coordinate) > tuning.offVehicleRadius
        else { return nil }
        let stop = ride.stops.lastIndex {
            PathGeometry.meters(from: $0.coordinate, to: start) <= tuning.offVehicleRadius
        }
        if let stop { return stop == 0 ? .otherVehicle : .leftEarly }
        // Between two stops, only someone away from the line got off.
        guard ride.hasDrawnLine, let match, match.offset > tuning.lineTolerance + fix.accuracy else { return nil }
        return .leftEarly
    }

    // MARK: Problem

    /// The app was wrong, or the rider found their way back.
    private mutating func isBack(_ fix: NavigationFix, ride: NavigationRide, match: PathGeometry.Match?) -> Bool {
        guard isOffRide else { return false }
        guard state.phase == .riding else {
            return PathGeometry.meters(from: fix.coordinate, to: ride.boardingStop.coordinate) < tuning.boardedDistance
        }
        // Another line may cross this one, or share a street with it for a moment.
        let hasBeenFar = state.ride.farDate.map { now.timeIntervalSince($0) < tuning.otherVehicleTime } ?? false
        guard let speed = fix.speed, speed > tuning.boardedSpeed, !hasBeenFar, let match,
            match.offset <= tuning.lineTolerance + fix.accuracy
        else {
            state.ride.fastFixes = 0
            return false
        }
        state.ride.fastFixes += 1
        return state.ride.fastFixes >= tuning.boardedFixes
    }

    private mutating func raiseOffRide(_ kind: NavigationProblem.Kind, ride: NavigationRide) {
        let isMoving = state.ride.slowSince == nil
        if !isMoving { state.ride.searchedFrom = state.fix?.coordinate }
        state.ride.fastFixes = 0
        raise(
            .init(
                id: "\(kind.rawValue)-\(ride.firstLeg.id)",
                kind: kind,
                subject: ride.leg(afterPassing: state.ride.passedStop).navigationLineName,
                subjectMode: ride.mode,
                subjectTime: nil,
                place: ride.alightingStop.name,
                reachedAt: nil,
                severity: 0,
                search: isMoving ? .postponed : .searching
            )
        )
    }
}

nonisolated extension NavigationProblem.Kind {
    /// The ride goes on, or comes, without the rider in it.
    var isOffRide: Bool {
        switch self {
        case .leftEarly, .otherVehicle: true
        case .missedConnection, .cancelled, .passedStop, .missedRide, .stationFull: false
        }
    }
}

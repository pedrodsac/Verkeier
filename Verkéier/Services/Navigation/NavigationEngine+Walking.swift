import Foundation

/// Walking along a path, and noticing when the rider leaves it.
nonisolated extension NavigationReducer {
    // MARK: Paths

    /// Asks for a path from where the rider is now.
    mutating func loadWalk(isCorrection: Bool = false) {
        guard let walk = state.step?.walk else { return }
        let position = state.location == .good ? state.fix?.point : nil
        load(
            from: position ?? walk.origin,
            to: walk.destination,
            by: .walking,
            startsAtRider: position != nil,
            isCorrection: isCorrection
        )
    }

    mutating func load(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport,
        startsAtRider: Bool,
        isCorrection: Bool
    ) {
        state.guide.number += 1
        state.guide.isLoading = true
        state.guide.startsAtRider = startsAtRider
        state.guide.isCorrection = isCorrection
        state.guide.offPathSince = nil
        state.guide.offPathFixes = 0
        effects.append(.loadPath(from: origin, to: destination, by: transport, number: state.guide.number))
    }

    mutating func receive(_ guidance: WalkGuidance?, number: Int) {
        guard number == state.guide.number, state.phase == .walking || state.phase == .biking else { return }
        state.guide.isLoading = false
        guard let guidance = guidance ?? (state.guide.guidance == nil ? plannedGuidance : nil) else { return }
        state.guide.guidance = guidance
        state.guide.along = 0
        state.guide.awayFixes = 0
        state.guide.isFacingAway = false
        if state.guide.isCorrection { state.newPathUntil = now.addingTimeInterval(tuning.newPathNotice) }
        // The rider kept moving while the path was calculated.
        guard state.location == .good, let fix = state.fix,
            let match = guidance.path.match(fix.coordinate), match.offset <= tolerance(for: fix)
        else { return }
        state.guide.along = match.along
    }

    /// The planner's line, without turns, when no path can be calculated.
    private var plannedGuidance: WalkGuidance? {
        guard let walk = state.step?.walk else { return nil }
        let line =
            walk.plannedPath.count >= 2
            ? walk.plannedPath : [RouteMapCoordinate(walk.origin), RouteMapCoordinate(walk.destination)]
        return .init(
            path: PathGeometry(line),
            duration: walk.plannedDuration,
            turns: [],
            firstStreet: nil,
            destinationSide: nil
        )
    }

    private func tolerance(for fix: NavigationFix) -> Double { max(tuning.pathTolerance, fix.accuracy) }

    // MARK: Moving

    mutating func walk(_ fix: NavigationFix) {
        if !state.guide.startsAtRider {
            // The first path began where the plan does. Start again from here.
            loadWalk()
        } else {
            follow(fix) { $0.loadWalk(isCorrection: true) }
        }
        finishWalkIfThere(fix)
        if state.phase == .walking { announceTurn() }
    }

    /// Moves along the current path, or asks for a new one after leaving it.
    mutating func follow(_ fix: NavigationFix, orCorrect correct: (inout NavigationReducer) -> Void) {
        guard let path = state.guide.guidance?.path,
            let match = path.match(
                fix.coordinate,
                after: .init(
                    along: state.guide.along,
                    backtrack: tuning.pathBacktrack,
                    jumpPenalty: tuning.pathJumpPenalty
                )
            )
        else { return }
        let progress = match.along - state.guide.along
        noticeFacing(fix, on: path, progress: progress)
        if match.offset <= tolerance(for: fix) {
            state.guide.along = match.along
            state.guide.offPathSince = nil
            state.guide.offPathFixes = 0
            if progress > 0 {
                if state.phase == .walking { state.walkedDistance += progress }
                state.progressDate = now
            }
        } else if match.offset > tuning.offPathDistance + fix.accuracy {
            let since = state.guide.offPathSince ?? now
            state.guide.offPathSince = since
            state.guide.offPathFixes += 1
            guard state.guide.offPathFixes >= tuning.offPathFixes, !state.guide.isLoading,
                now.timeIntervalSince(since) >= tuning.offPathTime
            else { return }
            correct(&self)
        }
    }

    /// Walking the wrong way: the direction is opposite and nothing gets closer.
    private mutating func noticeFacing(_ fix: NavigationFix, on path: PathGeometry, progress: Double) {
        guard let course = fix.course, let speed = fix.speed, speed >= 0.6,
            let bearing = path.bearing(at: state.guide.along)
        else { return }
        let angle = PathGeometry.angle(between: course, and: bearing)
        if angle > tuning.wrongWayAngle, progress <= 0.5 {
            state.guide.awayFixes += 1
            if state.guide.awayFixes >= tuning.wrongWayFixes { state.guide.isFacingAway = true }
        } else if angle < 90 || progress > 0.5 {
            state.guide.awayFixes = 0
            state.guide.isFacingAway = false
        }
    }

    // MARK: Turns and the end

    private mutating func announceTurn() {
        guard state.location == .good, !state.guide.isFacingAway, let guidance = state.guide.guidance,
            let turn = guidance.nextTurn(after: state.guide.along, tolerance: tuning.turnPassed),
            turn.distance - state.guide.along <= tuning.turnAlertDistance
        else { return }
        alert(turnAlertID(turn), .turns)
        if let joined = guidance.joinedTurn(after: turn, within: tuning.joinedTurnDistance) {
            state.sentAlerts.insert(turnAlertID(joined))
        }
    }

    private func turnAlertID(_ turn: WalkTurn) -> String { "turn-\(state.guide.number)-\(turn.id)" }

    /// Ends the walk close to its goal: the stop, the bike station or the destination.
    mutating func finishWalkIfThere(_ fix: NavigationFix) {
        guard state.phase == .walking, let walk = state.step?.walk else { return }
        let isLast = state.stepIndex == state.trip.steps.count - 1
        let distance = PathGeometry.meters(from: fix.coordinate, to: RouteMapCoordinate(walk.destination))
        let isNear = distance <= (isLast ? tuning.arrivedRadius : tuning.stopRadius)
        let isAtEnd =
            state.guide.startsAtRider && !state.guide.isLoading && state.guide.offPathFixes == 0
            && state.guide.guidance.map {
                $0.remainingDistance(from: state.guide.along)
                    <= (isLast ? tuning.arrivedPathLeft : tuning.stopPathLeft)
            } == true
        if isNear || isAtEnd { advance() }
    }

    /// Without location, a walk that only checks where the rider stands is over.
    mutating func skipEmptyWalk() {
        guard state.location == .off, let walk = state.step?.walk, walk.plannedPath.isEmpty,
            walk.plannedDuration <= 0
        else { return }
        advance()
    }
}

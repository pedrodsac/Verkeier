import Foundation

/// Waiting at a stop, riding, and getting off.
nonisolated extension NavigationReducer {
    // MARK: Waiting

    mutating func wait(_ fix: NavigationFix) {
        guard let ride = state.step?.ride, !state.ride.isDenied else { return }
        if ride.isUnscheduled {
            let end = PathGeometry.meters(from: fix.coordinate, to: ride.alightingStop.coordinate)
            if end <= tuning.offVehicleCloseRadius { getOff() }
            return
        }
        if PathGeometry.meters(from: fix.coordinate, to: ride.boardingStop.coordinate) < tuning.boardedDistance {
            state.ride.atStopDate = now
        }
        guard ride.departure.map({ now >= $0.addingTimeInterval(-tuning.boardingWindow) }) ?? true,
            isMoving(fix, along: ride) || isCarried(fix, along: ride)
        else {
            state.ride.fastFixes = 0
            return checkVehicle(fix, ride: ride)
        }
        state.ride.fastFixes += 1
        if state.ride.fastFixes >= tuning.boardedFixes {
            board()
            self.ride(fix)
        }
    }

    /// Fast, on the ride's line, and already past the stop. All together, because
    /// waiting beside a road can look like any one of them.
    private func isMoving(_ fix: NavigationFix, along ride: NavigationRide) -> Bool {
        guard let speed = fix.speed, speed > tuning.boardedSpeed,
            PathGeometry.meters(from: fix.coordinate, to: ride.boardingStop.coordinate) >= tuning.boardedDistance,
            let match = ride.path.match(fix.coordinate)
        else { return false }
        return match.offset <= tuning.lineTolerance && match.along >= tuning.boardedDistance / 2
    }

    /// Slowly along the line, but faster than on foot since the stop.
    private func isCarried(_ fix: NavigationFix, along ride: NavigationRide) -> Bool {
        guard let left = state.ride.atStopDate, let match = ride.path.match(fix.coordinate),
            match.offset <= tuning.lineTolerance, match.along >= tuning.slowBoardedDistance
        else { return false }
        let time = max(1, now.timeIntervalSince(left))
        return (match.along - tuning.boardedDistance) / time >= tuning.slowBoardedSpeed
    }

    mutating func waitTick() {
        guard let ride = state.step?.ride else { return }
        if ride.isUnscheduled {
            guard state.location == .off, let start = ride.departure, let end = ride.arrival else { return }
            let time = end.timeIntervalSince(start) + tuning.boardNowLead
            if now.timeIntervalSince(state.phaseStartedAt) >= time { getOff() }
            return
        }
        guard let departure = ride.departure, !ride.isCancelled else { return }
        let late = now.timeIntervalSince(departure)
        if late >= -tuning.boardNowLead, late < tuning.boardNowLead {
            alert(boardingAlertID(for: ride), .boarding)
        }
        if !locationDecides, !state.ride.isDenied {
            if late >= tuning.assumedBoarding { board() }
            return
        }
        let limit = ride.hasLiveDeparture ? tuning.missedAfterReport : tuning.missedWithoutReport
        // In another vehicle, the rider first has to get off.
        if !isOffRide, late >= limit || (state.ride.isDenied && late >= 0) { raiseMissedRide(ride) }
    }

    mutating func board() {
        enter(.riding)
        state.ride = .init()
        if isOffRide || state.problem?.kind == .missedRide || state.problem.map(concernsCurrentRide) == true {
            state.problem = nil
        }
        state.platformChange = nil
        noticeStopNear()
    }

    private func concernsCurrentRide(_ problem: NavigationProblem) -> Bool {
        guard let leg = state.step?.ride?.firstLeg else { return false }
        return problem.kind == .cancelled && problem.id == Self.cancelledID(leg)
    }

    /// "I'm not on board", or "I'm not on this tram" after passing the stop.
    mutating func deny() {
        guard state.phase == .riding else { return }
        if let planned = state.ride.plannedRide {
            state.leftLegID = planned.lastLeg.id
            state.trip.updateRide(at: state.stepIndex) { $0 = planned }
            state.problem = nil
            advance()
        } else {
            enter(.waiting)
            state.ride = .init(isDenied: true)
            waitTick()
        }
    }

    // MARK: Riding

    mutating func ride(_ fix: NavigationFix) {
        guard let ride = state.step?.ride else { return }
        let tolerance = tuning.lineTolerance + fix.accuracy
        let match = ride.path.match(
            fix.coordinate,
            after: state.ride.along.map {
                .init(along: $0, backtrack: tuning.lineBacktrack, jumpPenalty: tuning.lineJumpPenalty)
            }
        )
        if let match, match.offset <= tolerance {
            let passed = ride.stops.lastIndex { $0.along + tuning.stopPassed <= match.along } ?? 0
            if state.ride.along == nil { correctClock(passed, ride: ride) }
            if match.along > (state.ride.along ?? 0) { state.progressDate = now }
            state.ride.along = match.along
            state.ride.matchDate = now
            pass(passed, of: ride)
        }
        noticeStopNear()
        if noticeStayingOnBoard(fix, ride: ride) { return }
        noticeGettingOff(fix, ride: ride, lineOffset: match?.offset)
        if state.phase == .riding { checkVehicle(fix, ride: ride) }
    }

    /// The clock counted stops while there was no position, but the vehicle is
    /// late. "Next stop" then has to come again, at the right moment.
    private mutating func correctClock(_ passed: Int, ride: NavigationRide) {
        guard passed < state.ride.passedStop, !state.ride.hasStayedOn else { return }
        state.ride.passedStop = passed
        guard state.ride.isStopNear, passed < ride.stops.count - 2 else { return }
        state.ride.isStopNear = false
        state.sentAlerts.remove(getOffAlertID(for: ride))
    }

    private func getOffAlertID(for ride: NavigationRide) -> String { "off-\(ride.lastLeg.id)" }

    /// Stops only ever count down. The last one is reached by getting off.
    private mutating func pass(_ index: Int, of ride: NavigationRide) {
        state.ride.passedStop = max(state.ride.passedStop, min(index, max(0, ride.stops.count - 2)))
    }

    mutating func rideTick() {
        guard let ride = state.step?.ride, !isOffRide else { return }
        let isStanding = (state.fix?.speed ?? 1) < 0.5
        let silence = isStanding ? tuning.standingSilence : tuning.rideSilence
        let last = state.ride.matchDate ?? state.phaseStartedAt
        if locationDecides, now.timeIntervalSince(last) <= silence {
            noticeStopNear()
            if let fix = state.fix, state.ride.nearStopSince != nil {
                noticeGettingOff(fix, ride: ride, lineOffset: nil)
            }
            return
        }
        state.ride.along = nil
        pass(ride.stopPassed(at: now, margin: tuning.clockMargin), of: ride)
        noticeStopNear()
        guard let arrival = ride.arrival, now >= arrival.addingTimeInterval(tuning.assumedArrival),
            !isKnownToBeFar(from: ride.alightingStop)
        else { return }
        getOff()
    }

    /// A recent position contradicts the clock, for example during a detour.
    private func isKnownToBeFar(from stop: NavigationRideStop) -> Bool {
        guard state.location == .good, let fix = state.fix, now.timeIntervalSince(fix.time) < 60 else { return false }
        return PathGeometry.meters(from: fix.coordinate, to: stop.coordinate) > 300
    }

    /// "Next stop" appears when leaving the stop before, or later on long gaps.
    private mutating func noticeStopNear() {
        guard state.phase == .riding, let ride = state.step?.ride, !state.ride.isStopNear, !isOffRide,
            state.ride.passedStop >= ride.stops.count - 2
        else { return }
        let byClock = ride.arrival?.timeIntervalSince(now) ?? 0
        if let along = state.ride.along {
            let left = ride.path.length - along
            let speed = state.fix?.speed ?? 0
            let time = speed > 2 ? min(byClock, left / speed) : byClock
            guard left <= tuning.getOffCertainDistance || (left <= tuning.getOffDistance && time <= tuning.getOffTime)
            else { return }
        } else {
            guard byClock <= tuning.getOffTime else { return }
        }
        state.ride.isStopNear = true
        // Staying on past the stop has its own alert.
        if !state.ride.hasStayedOn { alert(getOffAlertID(for: ride), .yourStop) }
    }

    // MARK: Getting off

    private mutating func noticeGettingOff(_ fix: NavigationFix, ride: NavigationRide, lineOffset: Double?) {
        // Someone who got off early can also walk there.
        guard state.ride.passedStop >= ride.stops.count - 2 || isOffRide else { return }
        let isSlow = (fix.speed ?? 0) < tuning.offVehicleSpeed
        let distance = PathGeometry.meters(from: fix.coordinate, to: ride.alightingStop.coordinate)
        if isSlow, fix.speed != nil, distance <= tuning.offVehicleCloseRadius { return getOff() }
        if isSlow, isOnNextWalk(fix, lineOffset: lineOffset) { return getOff() }
        guard isSlow, distance <= tuning.offVehicleRadius else {
            state.ride.nearStopSince = nil
            return
        }
        let since = state.ride.nearStopSince ?? now
        state.ride.nearStopSince = since
        if now.timeIntervalSince(since) >= tuning.offVehicleTime { getOff() }
    }

    private func isOnNextWalk(_ fix: NavigationFix, lineOffset: Double?) -> Bool {
        guard let lineOffset, lineOffset > tuning.offLineDistance + fix.accuracy / 2,
            state.trip.steps.indices.contains(state.stepIndex + 1),
            let walk = state.trip.steps[state.stepIndex + 1].walk,
            let match = PathGeometry(walk.plannedPath).match(fix.coordinate)
        else { return false }
        return match.offset <= tuning.pathTolerance
    }

    mutating func getOff() {
        if state.problem?.kind == .passedStop { state.problem = nil }
        advance()
    }

    /// Without a signal on board, the last position is where the signal was lost.
    /// The next walk begins at the stop instead.
    mutating func forgetOldFix() {
        guard let fix = state.fix, now.timeIntervalSince(fix.time) > tuning.walkSilence else { return }
        state.fix = nil
    }

    /// The last stop passed of the ride at `stepIndex`. Its time is history.
    func passedStop(at stepIndex: Int) -> Int {
        state.phase == .riding && stepIndex == state.stepIndex ? state.ride.passedStop : 0
    }

    // MARK: Staying on

    /// Still on the vehicle and past the stop.
    private mutating func noticeStayingOnBoard(_ fix: NavigationFix, ride: NavigationRide) -> Bool {
        guard state.ride.passedStop >= ride.stops.count - 2, let along = onwardDistance(fix, ride: ride) else {
            return false
        }
        stayOn(ride: ride, onwardAlong: along)
        return true
    }

    /// The app thought the rider got off, but the vehicle took them along.
    mutating func noticeStayingOn(_ fix: NavigationFix) {
        let index = state.stepIndex - 1
        guard state.trip.steps.indices.contains(index), let ride = state.trip.steps[index].ride,
            state.leftLegID != ride.lastLeg.id,
            now.timeIntervalSince(state.phaseStartedAt) <= tuning.stayedOnWindow,
            let along = onwardDistance(fix, ride: ride)
        else {
            state.ride.onwardFixes = 0
            return
        }
        state.ride.onwardFixes += 1
        guard state.ride.onwardFixes >= tuning.boardedFixes else { return }
        state.stepIndex = index
        enter(.riding)
        stayOn(ride: ride, onwardAlong: along)
    }

    private func onwardDistance(_ fix: NavigationFix, ride: NavigationRide) -> Double? {
        guard let speed = fix.speed, speed > tuning.boardedSpeed, let path = ride.onwardPath,
            let match = path.match(fix.coordinate),
            match.offset <= tuning.lineTolerance + fix.accuracy, match.along > tuning.passedStopDistance
        else { return nil }
        return match.along
    }

    private mutating func stayOn(ride: NavigationRide, onwardAlong: Double) {
        guard let next = ride.onwardStops.firstIndex(where: { $0.along > onwardAlong }) else { return }
        let extended = ride.extended(toOnwardStop: next)
        state.trip.updateRide(at: state.stepIndex) { $0 = extended }
        state.ride = .init(
            passedStop: extended.stops.count - 2,
            along: ride.path.length + onwardAlong,
            matchDate: now,
            isStopNear: true,
            plannedRide: ride
        )
        raisePassedStop(planned: ride, next: extended)
    }
}

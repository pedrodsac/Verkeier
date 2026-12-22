import Foundation

/// Decides which step the rider is on and what to do next. It reads no clock,
/// network or sensor, so every rule can be tested with plain values.
nonisolated enum NavigationEngine {
    typealias Result = (state: NavigationState, effects: [NavigationEffect])

    /// Begins at the first step of a route. Nil when the route has none.
    static func start(
        _ option: RouteOption,
        at now: Date,
        id: UUID = UUID(),
        tuning: NavigationTuning = .standard
    ) -> Result? {
        guard let trip = NavigationTrip(id: id, option: option, startedAt: now) else { return nil }
        var reducer = NavigationReducer(state: .init(trip: trip, now: now), now: now, tuning: tuning)
        reducer.begin(0)
        return (reducer.state, reducer.effects)
    }

    /// Continues a saved trip after the app was closed. Nil when it is long over.
    static func resume(
        _ saved: NavigationState,
        at now: Date,
        tuning: NavigationTuning = .standard
    ) -> Result? {
        var reducer = NavigationReducer(state: saved, now: now, tuning: tuning)
        guard !saved.isFinished, saved.phase != .arrived, !reducer.isAbandoned else { return nil }
        reducer.resume()
        return (reducer.state, reducer.effects)
    }

    static func reduce(
        _ state: NavigationState,
        _ event: NavigationEvent,
        at now: Date,
        tuning: NavigationTuning = .standard
    ) -> Result {
        guard !state.isFinished else { return (state, []) }
        var reducer = NavigationReducer(state: state, now: now, tuning: tuning)
        reducer.handle(event)
        return (reducer.state, reducer.effects)
    }
}

/// The state being changed by one event, and what the event asks for.
nonisolated struct NavigationReducer {
    var state: NavigationState
    var effects: [NavigationEffect] = []
    let now: Date
    let tuning: NavigationTuning

    init(state: NavigationState, now: Date, tuning: NavigationTuning) {
        self.state = state
        self.now = now
        self.tuning = tuning
    }

    mutating func handle(_ event: NavigationEvent) {
        switch event {
        case .tick:
            tick()
        case let .location(fix):
            receive(fix)
        case let .locationAvailable(isAvailable):
            setLocation(isAvailable ? .searching : .off)
            skipEmptyWalk()
        case let .path(guidance, number):
            receive(guidance, number: number)
        case let .live(option):
            receive(option)
        case .liveFailed:
            state.isLiveFailing = true
        case let .details(details, stepIndex):
            let (now, passed) = (now, passedStop(at: stepIndex))
            state.trip.updateRide(at: stepIndex) { $0.update(with: details, passedStop: passed, at: now) }
        case let .stations(stations):
            receive(stations)
        case let .alternative(alternative, problemID):
            guard let problem = state.problem, problem.id == problemID, problem.search != .postponed else { return }
            state.problem?.search = alternative.map(NavigationProblem.Search.found) ?? .nothingFound
        case let .action(action):
            perform(action)
        }
    }

    // MARK: Steps

    /// Starts a step. After the last one, the rider has arrived.
    mutating func begin(_ index: Int) {
        if state.phase == .riding { forgetOldFix() }
        state.stepIndex = index
        state.phaseStartedAt = now
        state.progressDate = now
        state.ride = .init()
        state.bike = .init()
        state.guide = .init(number: state.guide.number)
        state.newPathUntil = nil
        state.missingSince = nil
        state.missingLegID = nil
        switch state.step {
        case .walk:
            state.phase = .walking
            loadWalk()
            skipEmptyWalk()
        case .ride:
            state.phase = .waiting
        case let .bike(bike):
            state.phase = .takingBike
            state.guide.guidance = bike.guidance
        case nil:
            state.stepIndex = state.trip.steps.count
            state.phase = .arrived
            state.arrivedAt = now
            state.problem = nil
            state.platformChange = nil
        }
        if state.problem?.kind.endsWithStep == true { state.problem = nil }
        if state.location == .good, let fix = state.fix { finishWalkIfThere(fix) }
    }

    mutating func advance() { begin(state.stepIndex + 1) }

    mutating func enter(_ phase: NavigationState.Phase) {
        state.phase = phase
        state.phaseStartedAt = now
        state.progressDate = now
    }

    mutating func resume() {
        setLocation(state.location == .off ? .off : .searching)
        state.guide.isLoading = false
        if state.phase == .walking { loadWalk() }
        if let problem = state.problem, problem.search == .searching { search(for: problem) }
    }

    // MARK: Time

    /// A trip nobody finished ends by itself.
    var isAbandoned: Bool {
        let planned = state.trip.arrival ?? state.trip.startedAt
        return now >= max(planned, state.progressDate).addingTimeInterval(tuning.abandonedAfter)
    }

    private mutating func tick() {
        if state.phase == .arrived {
            guard let arrivedAt = state.arrivedAt, now >= arrivedAt.addingTimeInterval(tuning.arrivedScreenTime)
            else { return }
            return finish()
        }
        if isAbandoned { return finish() }
        if let until = state.platformChange?.until, now >= until { state.platformChange = nil }
        if let until = state.newPathUntil, now >= until { state.newPathUntil = nil }
        switch state.phase {
        case .walking: noticeSilence()
        case .waiting: waitTick()
        case .riding: rideTick()
        case .biking:
            noticeSilence()
            finishBikeRideIfStill()
        case .takingBike, .arrived: break
        }
        detectLostConnections()
    }

    private mutating func finish() {
        state.isFinished = true
        effects.append(.finish)
    }

    // MARK: Location

    mutating func setLocation(_ quality: NavigationState.LocationQuality) {
        guard state.location != quality else { return }
        state.location = quality
        state.locationChangedAt = now
    }

    /// Whether positions can be trusted now. If not, the clock decides.
    var locationDecides: Bool {
        switch state.location {
        case .good: true
        case .searching: now.timeIntervalSince(state.locationChangedAt) < tuning.searchTime
        case .weak, .off: false
        }
    }

    private mutating func noticeSilence() {
        guard state.location == .good, let last = state.fixDate,
            now.timeIntervalSince(last) > tuning.walkSilence
        else { return }
        setLocation(.weak)
    }

    private mutating func receive(_ received: NavigationFix) {
        guard received.accuracy >= 0, state.fix.map({ received.time >= $0.time }) ?? true else { return }
        state.fixDate = now
        let isOnVehicle = state.phase == .waiting || state.phase == .riding
        guard received.accuracy <= (isOnVehicle ? tuning.rideWeakAccuracy : tuning.weakAccuracy) else {
            return setLocation(.weak)
        }
        var fix = received
        fix.speed = received.speed ?? estimatedSpeed(to: received)
        state.fix = fix
        setLocation(.good)

        switch state.phase {
        case .walking: walk(fix)
        case .waiting: wait(fix)
        case .riding: ride(fix)
        case .takingBike: takeBike(fix)
        case .biking: cycle(fix)
        case .arrived: return
        }
        if state.phase == .walking || state.phase == .waiting { noticeStayingOn(fix) }
        detectLostConnections()
    }

    /// Vehicles often report no speed. Two positions far enough apart give one.
    private func estimatedSpeed(to fix: NavigationFix) -> Double? {
        guard let last = state.fix else { return nil }
        let time = fix.time.timeIntervalSince(last.time)
        let distance = PathGeometry.meters(from: last.coordinate, to: fix.coordinate)
        guard time >= 1, time <= 60, distance > max(30, fix.accuracy, last.accuracy) else { return nil }
        return distance / time
    }

    // MARK: Live times

    private mutating func receive(_ option: RouteOption) {
        // A new route may have replaced the one these times were read for.
        guard option.plan.legs.map(\.id) == state.trip.option.plan.legs.map(\.id) else { return }
        let before = state.rideToBoard?.ride
        state.trip.update(with: option, passedStop: passedStop, at: now)
        state.liveDate = now
        state.isLiveFailing = false
        if let before, let after = state.rideToBoard?.ride { compare(before, with: after) }
        if state.problem?.kind == .missedRide, let departure = state.step?.ride?.departure, departure > now {
            // It has not left after all.
            state.problem = nil
        }
        detectLostConnections()
    }

    private mutating func compare(_ before: NavigationRide, with after: NavigationRide) {
        let legID = after.firstLeg.id
        if state.phase != .riding, let old = before.firstLeg.platform, let new = after.firstLeg.platform, old != new {
            state.platformChange = .init(
                legID: legID,
                old: old,
                new: new,
                until: now.addingTimeInterval(tuning.platformNotice)
            )
            alert("platform-\(legID)-\(new)", .boarding)
        }
        // "Board now" was too early: say it again when the ride really leaves.
        if let departure = after.departure, departure.timeIntervalSince(now) > tuning.tightMargin {
            state.sentAlerts.remove(boardingAlertID(for: after))
        }
    }

    // MARK: Alerts

    mutating func alert(_ id: String, _ kind: NavigationAlert.Kind) {
        guard state.sentAlerts.insert(id).inserted else { return }
        effects.append(.alert(.init(id: id, kind: kind)))
    }

    func boardingAlertID(for ride: NavigationRide) -> String { "board-\(ride.firstLeg.id)" }

    // MARK: Taps

    private mutating func perform(_ action: NavigationAction) {
        switch action {
        case .boarded:
            if state.phase == .waiting { board() }
        case .gotOff:
            if state.phase == .riding { getOff() }
        case .notOnBoard:
            deny()
        case .tookBike:
            if state.phase == .takingBike { enter(.biking) }
        case .returnedBike:
            if state.phase == .biking { advance() }
        case .next:
            goForward()
        case .back:
            goBack()
        case let .takeAlternative(id):
            guard let alternative = state.problem?.alternative, alternative.id == id else { return }
            apply(alternative)
        case let .keepRoute(problemID):
            guard let problem = state.problem, problem.id == problemID else { return }
            state.acceptedProblems[problemID] = problem.severity
            // "I'm on bus 211"
            if problem.kind == .otherVehicle, state.phase == .waiting { board() }
            state.problem = nil
        }
    }

    private mutating func goForward() {
        switch state.phase {
        case .walking, .biking: advance()
        case .waiting: board()
        case .riding: getOff()
        case .takingBike: enter(.biking)
        case .arrived: break
        }
    }

    private mutating func goBack() {
        switch state.phase {
        case .riding:
            begin(state.stepIndex)
        case .biking:
            begin(state.stepIndex)
        case .walking, .waiting, .takingBike:
            guard state.stepIndex > 0 else { return }
            begin(state.stepIndex - 1)
            if state.phase == .waiting { board() } else if state.phase == .takingBike { enter(.biking) }
        case .arrived:
            break
        }
    }
}

nonisolated extension NavigationBike {
    /// The ride as a path to follow. Turns are not announced on a bike.
    var guidance: WalkGuidance {
        .init(path: path, duration: duration, turns: [], firstStreet: nil, destinationSide: nil)
    }
}

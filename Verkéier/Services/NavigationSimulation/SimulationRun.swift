#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Plays one scenario second by second. Navigation runs unchanged in a
/// ``NavigationGuidanceService`` of its own, with its own clock and trip file.
@MainActor
final class SimulationRun {
    /// What is real while a scenario plays.
    struct Surroundings {
        var streetMap: (any WalkGuidanceProviding)?
        var background: (any NavigationLocationProviding)?
        var presenter: any NavigationActivityPresenting = UnavailableNavigationPresenter()
        var feedback: any NavigationFeedbackPlaying = UnavailableNavigationPresenter()
        var isAppActive: () -> Bool = { true }
        var searchTime: Duration = .zero
    }

    let scenario: SimulationScenario
    let world: SimulatedWorld
    let store: NavigationTripStore
    private(set) var now: Date
    /// New moments, one set for every second that had any.
    private(set) var log: [Set<SimulationMoment>] = []
    private(set) var remark: String? { didSet { remarkDate = now } }
    /// Nothing changes any more. The last screen stays.
    private(set) var isFinished = false
    /// Off, the viewer makes every tap.
    var tapsForRider = true
    /// Time is being skipped. Nobody has to see what happens meanwhile.
    var isSilent = false

    var onChange: ((NavigationState?, Date) -> Void)?
    var onShow: ((SimulationScreen) -> Void)?

    private let surroundings: Surroundings
    private let preferences: AppPreferences
    private let location: SimulatedLocation
    private let rider: SimulatedRider
    private var service: NavigationGuidanceService?
    private var isStepping = false

    private var nextEvent = 0
    private var eventDate: Date
    private var remarkDate = Date.distantPast
    private var reopensAt: Date?
    private var problem: (id: String, since: Date)?
    private var offer: (id: String, since: Date)?
    private var showing: Set<SimulationMoment> = []
    private var sentAlerts: Set<String> = []
    /// Until then something is worth seeing slowly.
    private var busyUntil = Date.distantPast

    init(_ scenario: SimulationScenario, at start: Date, preferences: AppPreferences, surroundings: Surroundings) {
        self.scenario = scenario
        self.surroundings = surroundings
        self.preferences = preferences
        // On the minute, so times on the screen and in the timetable agree.
        now = .init(timeIntervalSinceReferenceDate: (start.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60)
        eventDate = now
        world = SimulatedWorld(builder: .init(trip: scenario.trip, start: now))
        world.searchTime = surroundings.searchTime
        store = NavigationTripStore(url: Self.savedTrips.appending(path: "\(UUID().uuidString).json"))
        location = SimulatedLocation(background: surroundings.background)
        rider = SimulatedRider(at: RouteMapCoordinate(world.builder.option.plan.origin))
    }

    /// Apart from the rider's own trip.
    private static let savedTrips = URL.temporaryDirectory.appending(path: "NavigationSimulation")
    static func clearSavedTrips() { try? FileManager.default.removeItem(at: savedTrips) }

    var state: NavigationState? { service?.state }
    /// Where the map shows the rider. Nil without location.
    var riderPosition: RouteMapCoordinate? { state?.location == .off ? nil : rider.position }

    // MARK: - Playing

    func start() {
        service = makeService()
        service?.start(world.builder.option, usesLocation: scenario.usesLocation)
        note()
    }

    /// Lets one second pass.
    func step() {
        guard !isFinished else { return }
        isStepping = true
        now += 1
        reopenIfDue()
        runNextEvent()
        rider.move(state, in: world, at: now)
        location.move(to: rider.position, at: now)
        service?.tick()
        takeOffer()
        note()
        isStepping = false
        if !isSilent { onChange?(state, now) }
    }

    /// Waits for paths, searches and live times that were asked for.
    func settle() async {
        var tries = 0
        while service?.isWorking == true, tries < 2_000, !Task.isCancelled {
            tries += 1
            if tries % 20 == 0 { try? await Task.sleep(for: .milliseconds(5)) } else { await Task.yield() }
        }
    }

    func send(_ action: NavigationAction) {
        if action == .notOnBoard {
            rider.isBackAtPlannedStop()
            location.move(to: rider.position, at: now)
        }
        record([.tap(.init(action))])
        switch action {
        case .takeAlternative: remark = "You take the offer"
        case .keepRoute: remark = "You keep your route"
        default: break
        }
        service?.send(action)
        note()
    }

    func appDidBecomeActive() { service?.appDidBecomeActive() }

    func end() {
        isFinished = true
        service?.onChange = nil
        service?.end()
        service = nil
        location.stop()
        store.clear()
    }

    private func makeService() -> NavigationGuidanceService {
        let bikes = SimulatedBikes(world: world)
        let paths = SimulatedPaths(world: world, streetMap: surroundings.streetMap)
        let service = NavigationGuidanceService(
            services: .init(
                location: location,
                paths: paths,
                rerouter: NavigationRerouter(
                    routeService: SimulatedPlanner(world: world),
                    bikeShareService: bikes,
                    paths: paths
                ),
                realtime: SimulatedRealtime(world: world),
                details: SimulatedTripDetails(world: world),
                stations: bikes,
                presenter: surroundings.presenter,
                feedback: surroundings.feedback
            ),
            preferences: preferences,
            store: store,
            clock: { [unowned self] in now },
            ticksEverySecond: false,
            isAppActive: surroundings.isAppActive
        )
        service.onChange = { [weak self] state, now in
            // A step reports once, at its end.
            guard let self, !isStepping, !isSilent else { return }
            onChange?(state, now)
        }
        return service
    }

    private func reopenIfDue() {
        guard let date = reopensAt, now >= date else { return }
        reopensAt = nil
        service = makeService()
        service?.resume()
        record([.appReopened])
    }

    /// Takes a new route after a few seconds, like a rider who read it first.
    private func takeOffer() {
        guard let alternative = state?.problem?.alternative else {
            offer = nil
            return
        }
        if offer?.id != alternative.id { offer = (alternative.id, now) }
        guard tapsForRider, scenario.takesOffers, let offer, now.timeIntervalSince(offer.since) >= 6 else { return }
        send(.takeAlternative(id: alternative.id))
    }

    // MARK: - Script

    private func runNextEvent() {
        guard scenario.events.indices.contains(nextEvent), let state else { return }
        if problem?.id != state.problem?.id { problem = state.problem.map { ($0.id, now) } }
        let event = scenario.events[nextEvent]
        guard isDue(event.trigger, in: state) else { return }
        nextEvent += 1
        eventDate = now
        remark = event.remark
        busyUntil = now + 10
        event.actions.forEach(perform)
    }

    private func isDue(_ trigger: SimulationEvent.Trigger, in state: NavigationState) -> Bool {
        switch trigger {
        case let .phase(phase, after):
            return state.phase == phase && now.timeIntervalSince(state.phaseStartedAt) >= after
        case let .walked(distance):
            return state.phase == .walking && rider.walked >= distance
        case let .departure(lead):
            guard state.phase == .waiting, let leg = state.step?.ride?.firstLeg,
                let run = SimulatedRun(tripID: leg.tripId), let stop = leg.boardingStopSequence,
                let departure = world.departure(of: run, from: stop)
            else { return false }
            return departure.timeIntervalSince(now) <= lead
        case let .end(lead):
            let isMoving = state.phase == .riding || state.phase == .biking || state.phase == .walking
            return isMoving && state.remainingDuration(at: now) <= lead
        case let .stopsLeft(count):
            guard state.phase == .riding, let ride = state.step?.ride else { return false }
            return ride.stopsLeft(afterPassing: state.ride.passedStop) <= count
        case let .problem(after):
            return problem.map { now.timeIntervalSince($0.since) >= after } ?? false
        case let .next(after):
            return now.timeIntervalSince(eventDate) >= after
        }
    }

    private func perform(_ action: SimulationAction) {
        switch action {
        case let .turnAround(time): rider.turnsBackUntil = now + time
        case .missTurn: rider.missesTurn = true
        case let .walk(speed): rider.walkingSpeed = speed
        case .missRide: rider.missesRide = true
        case let .stayOn(stops): rider.stopsTooFar = stops
        case let .getOffEarly(stops): rider.stopsTooEarly = stops
        case let .boardWrong(line): rider.wrongLine = line
        case let .delay(line, time):
            world[run(of: line)].delay = time
            world[run(of: line)].reported = time
        case let .hiddenDelay(line, time): world[run(of: line)].delay = time
        case let .platform(line, platform): world[run(of: line)].platform = platform
        case let .cancel(line): world[run(of: line)].isCancelled = true
        case let .signal(signal): location.signal = signal
        case let .offline(isOffline): world.isOffline = isOffline
        case let .fillStation(station):
            world.stations = world.stations.map { $0.id == station.id ? $0.withoutDocks : $0 }
        case .noWaysOut: world.hasWaysOut = false
        case let .tap(tap):
            if tapsForRider, let state, let action = tap.action(in: state) { send(action) }
        case let .show(screen):
            record([.screen(screen)])
            onShow?(screen)
        case let .closeApp(time):
            // As when iOS closes the app: nobody ends the trip.
            service?.onChange = nil
            service = nil
            location.stop()
            reopensAt = now + time
            record([.appClosed])
        case .finish: isFinished = true
        }
    }

    /// The vehicle of this line the rider is about to take, or sits in.
    private func run(of line: SimulatedLine) -> SimulatedRun {
        let legs = state?.trip.steps.dropFirst(state?.stepIndex ?? 0).compactMap(\.ride).flatMap(\.legs) ?? []
        return legs.compactMap { SimulatedRun(tripID: $0.tripId) }.first { $0.lineID == line.id } ?? .init(line)
    }

    // MARK: - Moments

    private func record(_ moments: Set<SimulationMoment>) {
        guard !moments.isEmpty else { return }
        log.append(moments)
        if moments.contains(where: \.isMajor) { busyUntil = max(busyUntil, now + 8) }
    }

    private func note() {
        guard let state else {
            showing = []
            return
        }
        let current = SimulationMoment.moments(in: state, at: now)
        let alerts = Set(state.sentAlerts.subtracting(sentAlerts).map(SimulationMoment.alert(id:)))
        let isNewPhase = !showing.contains(.phase(state.phase))
        let isStillTrue = rider.isStraying || current.contains(.newPath)
        if now > remarkDate + (isNewPhase ? 2 : 150), !isStillTrue { remark = nil }
        record(current.subtracting(showing).union(alerts))
        showing = current
        sentAlerts = state.sentAlerts
        if state.phase == .arrived { isFinished = true }
    }

    // MARK: - Pace

    /// Simulated seconds per real second: slow while something happens, fast
    /// while nothing does.
    var naturalSpeed: Double {
        guard let state else { return 1 }
        if state.problem?.alternative != nil { return 1 }
        if now < busyUntil || state.problem?.search == .searching { return 2 }
        if state.problem?.kind.isOffRide == true { return 4 }
        if rider.isStraying { return 3 }
        switch state.phase {
        case .walking:
            let along = state.guide.along
            let turn = state.guide.guidance?.nextTurn(after: along, tolerance: 5)
            return turn.map { $0.distance - along < 25 } == true ? 4 : 8
        case .waiting:
            let departure = state.step?.ride?.departure ?? .distantFuture
            return abs(departure.timeIntervalSince(now)) < 30 ? 4 : 20
        case .riding: return state.ride.isStopNear ? 6 : 20
        case .takingBike: return 5
        case .biking: return 8
        case .arrived: return 1
        }
    }
}

extension SimulationRun {
    /// What happens now: the script's words, or what the rider is doing.
    var caption: String {
        if let remark { return remark }
        guard let state else { return "The app is closed" }
        switch state.phase {
        case .walking:
            let next = state.nextRide?.ride.lineName
            return next.map { "You walk to the \($0)" } ?? "You walk to your destination"
        case .waiting: return "You wait for the \(state.step?.ride?.lineName ?? "next ride")"
        case .riding:
            // A joined ride goes on under another number.
            let leg = state.step?.ride?.leg(afterPassing: state.ride.passedStop)
            return "You ride the \(leg?.navigationLineName ?? "")"
        case .takingBike: return "You take a bike"
        case .biking: return "You ride the bike"
        case .arrived: return "You have arrived"
        }
    }
}

nonisolated extension BikeShareStation {
    fileprivate var withoutDocks: BikeShareStation {
        .init(
            id: id,
            name: name,
            location: location,
            bikesAvailable: capacity,
            docksAvailable: 0,
            capacity: capacity,
            isOpen: isOpen
        )
    }
}
#endif

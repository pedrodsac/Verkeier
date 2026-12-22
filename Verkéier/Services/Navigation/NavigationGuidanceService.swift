import Foundation

/// Guides the rider along a route until they arrive or end it.
@MainActor
protocol NavigationGuiding: AnyObject {
    var state: NavigationState? { get }
    var access: NavigationLocationAccess { get }
    func requestAccess() async -> NavigationLocationAccess
    func start(_ option: RouteOption, usesLocation: Bool)
    func send(_ action: NavigationAction)
    func end()
}

final class UnavailableNavigationGuidance: NavigationGuiding {
    let state: NavigationState? = nil
    let access = NavigationLocationAccess.denied
    func requestAccess() async -> NavigationLocationAccess { access }
    func start(_: RouteOption, usesLocation _: Bool) {}
    func send(_: NavigationAction) {}
    func end() {}
}

/// Owns the trip under way. It feeds the engine with positions, live times and
/// taps, and does what the engine asks for.
///
/// It is created once at launch and needs no screen: background location and
/// the buttons of the Live Activity reach it when none exists.
@MainActor
final class NavigationGuidanceService: NavigationGuiding {
    struct Services {
        var location: any NavigationLocationProviding = UnavailableNavigationLocationService()
        var paths: any WalkGuidanceProviding = UnavailableWalkGuidanceProvider()
        var rerouter: any NavigationRerouting = UnavailableNavigationRerouter()
        var realtime: any RouteRealtimeService = UnavailableRouteRealtimeService()
        var details: any TripDetailService = UnavailableTripDetailService()
        var stations: any BikeShareService = UnavailableBikeShareService()
        var presenter: any NavigationActivityPresenting = UnavailableNavigationPresenter()
        var feedback: any NavigationFeedbackPlaying = UnavailableNavigationPresenter()
    }

    private(set) var state: NavigationState?
    /// Told after every change, with the time it belongs to.
    var onChange: ((NavigationState?, Date) -> Void)?
    #if targetEnvironment(simulator)
    /// Lets the trip player set its clock to the route, or go on from a saved trip.
    var willStart: ((RouteOption, NavigationState?) -> Void)?
    #endif
    #if DEBUG || targetEnvironment(simulator)
    /// Answers are still on their way. The simulator waits for them before it
    /// lets more time pass.
    var isWorking: Bool { !work.isEmpty }
    #endif

    private let services: Services
    private let preferences: AppPreferences
    private let store: NavigationTripStore
    private let tuning: NavigationTuning
    private let clock: () -> Date
    private let isAppActive: () -> Bool
    /// Tests call ``tick()`` themselves.
    private let ticksEverySecond: Bool

    private var loop: Task<Void, Never>?
    private var work: [Work: Task<Void, Never>] = [:]
    private var lastDone: [Work: Date] = [:]
    private var activity = NavigationActivityPace()
    private var demand: NavigationLocationDemand?

    /// Things that run beside the engine, at most once at a time.
    private enum Work: Hashable { case path, search, live, details, stations }

    init(
        services: Services,
        preferences: AppPreferences,
        store: NavigationTripStore = .standard,
        tuning: NavigationTuning = .standard,
        clock: @escaping () -> Date = { .now },
        ticksEverySecond: Bool = true,
        isAppActive: @escaping () -> Bool
    ) {
        self.services = services
        self.preferences = preferences
        self.store = store
        self.tuning = tuning
        self.clock = clock
        self.ticksEverySecond = ticksEverySecond
        self.isAppActive = isAppActive
    }

    var access: NavigationLocationAccess { services.location.access }

    func requestAccess() async -> NavigationLocationAccess { await services.location.requestAccess() }

    private var composer: NavigationInstructionComposer {
        .init(format: .init(usesMiles: preferences.distanceUnit == .imperial), tuning: tuning)
    }

    // MARK: - Starting and ending

    func start(_ option: RouteOption, usesLocation: Bool) {
        end()
        #if targetEnvironment(simulator)
        willStart?(option, nil)
        #endif
        guard let result = NavigationEngine.start(option, at: clock(), tuning: tuning) else { return }
        begin(result, usesLocation: usesLocation)
    }

    /// Goes on with the trip from before the app was closed.
    func resume() {
        guard state == nil, let saved = store.load() else { return }
        #if targetEnvironment(simulator)
        willStart?(saved.trip.option, saved)
        #endif
        guard let result = NavigationEngine.resume(saved, at: clock(), tuning: tuning) else {
            store.clear()
            services.presenter.end(nil, linger: 0)
            return
        }
        begin(result, usesLocation: saved.location != .off && access == .full)
    }

    private func begin(_ result: NavigationEngine.Result, usesLocation: Bool) {
        state = result.state
        lastDone = [:]
        activity = NavigationActivityPace()
        perform(result.effects)
        if !usesLocation, result.state.location != .off { apply(.locationAvailable(false)) }
        guard let state else { return }
        let now = clock()
        let content = composer.activity(for: state, at: now)
        services.presenter.begin(tripID: state.trip.id, content: content, staleDate: activity.staleDate(at: now))
        activity.didSend(content, at: now)
        save()
        followLocation()
        publish()
        startLoop()
    }

    func send(_ action: NavigationAction) {
        apply(.action(action))
        advance()
    }

    func end() {
        guard state != nil else { return }
        state = nil
        loop?.cancel()
        loop = nil
        work.values.forEach { $0.cancel() }
        work = [:]
        followLocation()
        services.presenter.end(nil, linger: 0)
        store.clear()
        publish()
    }

    // MARK: - Every second

    private func startLoop() {
        loop?.cancel()
        guard ticksEverySecond else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Advances the clock and does whatever has become due.
    func tick() {
        guard state != nil else { return }
        apply(.tick)
        advance()
    }

    private func advance() {
        refreshIfDue()
        updateActivity()
    }

    private func receive(_ update: NavigationLocationUpdate) {
        switch update {
        case let .fix(fix): apply(.location(fix))
        case let .access(access):
            guard let state, access != .notAsked else { return }
            let isOff = state.location == .off
            if access == .full, isOff { apply(.locationAvailable(true)) }
            if access != .full, !isOff { apply(.locationAvailable(false)) }
        }
        updateActivity()
    }

    private func apply(_ event: NavigationEvent) {
        guard let current = state else { return }
        let result = NavigationEngine.reduce(current, event, at: clock(), tuning: tuning)
        state = result.state
        if result.state.differsWorthSaving(from: current) { save() }
        perform(result.effects)
        if state?.phase == .arrived, current.phase != .arrived { didArrive() }
        followLocation()
        publish()
    }

    private func publish() { onChange?(state, clock()) }

    private func save() {
        guard let state else { return }
        try? store.save(state)
    }

    private func didArrive() {
        guard let state else { return }
        // Location stops now and iOS may suspend the app, so finish here.
        services.presenter.end(composer.activity(for: state, at: clock()), linger: tuning.arrivedScreenTime)
        store.clear()
    }

    private func followLocation() {
        let wanted = state?.locationDemand(at: clock())
        guard wanted != demand else { return }
        switch (demand, wanted) {
        case (_, nil): services.location.stop()
        case let (nil, wanted?): services.location.start(wanted) { [weak self] in self?.receive($0) }
        case let (_, wanted?): services.location.change(to: wanted)
        }
        demand = wanted
    }

    /// Restarts positions after the app was relaunched in the background, where
    /// iOS does not let a trip begin to follow the rider.
    func appDidBecomeActive() {
        guard let wanted = demand else { return }
        services.location.start(wanted) { [weak self] in self?.receive($0) }
        tick()
    }

    // MARK: - What the engine asks for

    private func perform(_ effects: [NavigationEffect]) {
        for effect in effects {
            switch effect {
            case let .loadPath(origin, destination, transport, number):
                run(.path, replacing: true) { [paths = services.paths] in
                    let guidance = try? await paths.guidance(from: origin, to: destination, by: transport)
                    return .path(guidance, number: number)
                }
            case let .search(search):
                let filters = preferences.defaultRouteFilters
                run(.search, replacing: true) { [rerouter = services.rerouter] in
                    let found = await rerouter.alternative(for: search, filters: filters)
                    return .alternative(found, problemID: search.problemID)
                }
            case let .alert(alert): announce(alert)
            case .finish: end()
            }
        }
    }

    /// Runs something slow, then hands its answer to the engine.
    private func run(
        _ kind: Work,
        replacing: Bool = false,
        _ operation: @escaping @Sendable () async -> NavigationEvent?
    ) {
        if replacing { work[kind]?.cancel() }
        guard replacing || work[kind] == nil else { return }
        lastDone[kind] = clock()
        work[kind] = Task { [weak self] in
            let event = await operation()
            guard !Task.isCancelled, let self else { return }
            work[kind] = nil
            if let event { apply(event) }
            updateActivity()
        }
    }

    private func announce(_ alert: NavigationAlert) {
        guard let state, preferences.navigationAlerts.contains(alert.kind) else { return }
        if isAppActive() {
            services.feedback.play(alert.kind)
            return
        }
        let now = clock()
        let words = composer.alert(for: state, at: now)
        guard services.presenter.isShowing else {
            services.feedback.notify(title: words.title, body: words.body)
            return
        }
        let content = composer.activity(for: state, at: now)
        services.presenter.update(content, staleDate: activity.staleDate(at: now), alert: words)
        activity.didSend(content, at: now)
    }

    // MARK: - Live data

    private func refreshIfDue() {
        guard let state, state.phase != .arrived else { return }
        let now = clock()
        let interval = state.refreshInterval(at: now)
        if isDue(.live, every: interval), !preferences.offlineMode, services.realtime.isAvailable,
            state.nextRide != nil
        {
            let option = state.trip.option
            run(.live) { [realtime = services.realtime] in
                guard let refreshed = try? await realtime.refreshedOption(option) else { return .liveFailed }
                return .live(refreshed)
            }
        }
        if let ride = state.step?.ride, !ride.isUnscheduled, isDue(.details, every: state.detailsInterval(at: now)) {
            let index = state.stepIndex
            if let selection = TripDetailSelection(leg: ride.firstLeg, followingLegs: Array(ride.legs.dropFirst())) {
                let policy: RouteRealtimeRefreshPolicy = state.phase == .riding ? .forceRefresh : .useCache
                run(.details) { [details = services.details] in
                    let snapshot = try? await details.tripDetail(for: selection, refreshPolicy: policy)
                    return snapshot.flatMap { NavigationRideDetailsBuilder.details(for: ride, from: $0) }
                        .map { .details($0, stepIndex: index) }
                }
            }
        }
        if let bike = state.upcomingBike, isDue(.stations, every: 60) {
            run(.stations) { [stations = services.stations] in
                await stations.refreshAvailability()
                let near = await stations.bikeShareStations(near: bike.dropoff.location)
                return .stations(near + (await stations.bikeShareStations(near: bike.pickup.location)))
            }
        }
    }

    private func isDue(_ kind: Work, every interval: TimeInterval) -> Bool {
        guard work[kind] == nil else { return false }
        return lastDone[kind].map { clock().timeIntervalSince($0) >= interval } ?? true
    }

    // MARK: - Live Activity

    private func updateActivity() {
        guard let state, state.phase != .arrived, services.presenter.isShowing else { return }
        let now = clock()
        let content = composer.activity(for: state, at: now)
        guard activity.shouldSend(content, at: now) else { return }
        services.presenter.update(content, staleDate: activity.staleDate(at: now), alert: nil)
        activity.didSend(content, at: now)
    }
}

nonisolated extension NavigationState {
    /// The bike ride under way, or the next step after this walk.
    fileprivate var upcomingBike: NavigationBike? {
        if let bike = step?.bike { return bike }
        guard trip.steps.indices.contains(stepIndex + 1) else { return nil }
        return trip.steps[stepIndex + 1].bike
    }

    /// Live times matter most on board and shortly before a departure.
    fileprivate func refreshInterval(at now: Date) -> TimeInterval {
        if phase == .riding || missingLegID != nil || problem != nil { return 30 }
        let departure = nextRide?.ride.departure ?? .distantFuture
        return departure.timeIntervalSince(now) < 10 * 60 ? 30 : 60
    }

    /// The stops of the ride. Before boarding they rarely change.
    fileprivate func detailsInterval(at now: Date) -> TimeInterval { phase == .riding ? 30 : 180 }

    /// A new position alone is not worth writing a file for.
    fileprivate func differsWorthSaving(from other: NavigationState) -> Bool {
        stepIndex != other.stepIndex || phase != other.phase || trip != other.trip || problem != other.problem
            || sentAlerts != other.sentAlerts || acceptedProblems != other.acceptedProblems
            || ride.passedStop != other.ride.passedStop || location != other.location
            || guide.number != other.guide.number || (guide.guidance == nil) != (other.guide.guidance == nil)
    }
}

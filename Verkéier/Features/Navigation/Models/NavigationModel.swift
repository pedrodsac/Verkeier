import Foundation
import Observation

/// What the navigation screens show. The trip itself runs in
/// ``NavigationGuidanceService``, which reports every change here.
@MainActor @Observable
final class NavigationModel {
    enum Sheet: String, Identifiable {
        case allSteps, end
        var id: Self { self }
    }

    /// How much of the map the panel and the card cover.
    struct MapInsets: Equatable {
        var top = 0.0, leading = 0.0, bottom = 0.0
    }

    private(set) var state: NavigationState?
    private(set) var instruction: NavigationInstruction?
    private(set) var content = NavigationSheetContent()
    private(set) var problem: NavigationProblemPresentation?
    private(set) var steps: [NavigationStepRow] = []
    private(set) var map: NavigationMapState?
    /// Later departures of the ride being waited for.
    private(set) var laterDepartures: [String] = []

    /// Shrunk to a bar above the rest of the app.
    var isMinimised = false {
        didSet { if isMinimised != oldValue { updateMap() } }
    }
    var camera = NavigationMapBuilder.CameraMode.following {
        didSet { if camera != oldValue { updateMap() } }
    }
    var sheet: Sheet? {
        didSet { sheetDidChange(from: oldValue) }
    }
    var mapInsets = MapInsets()
    /// How much of the map the list of all steps covers at half height.
    var stepsHeight = 0.0
    /// The part of the map that is covered now.
    var visibleInsets: MapInsets {
        guard sheet == .allSteps else { return mapInsets }
        var insets = mapInsets
        insets.bottom = max(insets.bottom, stepsHeight)
        return insets
    }

    #if DEBUG || targetEnvironment(simulator)
    /// Where the simulated rider is. Nil outside a simulation.
    @ObservationIgnored var simulatedRider: SimulatedRiderPosition?
    #endif

    @ObservationIgnored private var turnsMap = true
    @ObservationIgnored private var composer = NavigationInstructionComposer()
    @ObservationIgnored private var now = Date.distantPast

    var isActive: Bool { state != nil }
    /// The navigation screen covers the app.
    var isOnScreen: Bool { isActive && !isMinimised }
    /// The ride whose later departures are worth showing.
    var waitingRideID: String? {
        state?.phase == .waiting ? state?.step?.ride?.firstLeg.id : nil
    }

    func update(_ state: NavigationState?, at now: Date, usesMiles: Bool, turnsMap: Bool) {
        let isNewTrip = state?.trip.id != self.state?.trip.id
        self.state = state
        self.now = now
        self.turnsMap = turnsMap
        composer = NavigationInstructionComposer(format: .init(usesMiles: usesMiles))
        guard let state else {
            reset()
            return
        }
        if isNewTrip { camera = .following }
        // Equal values are not written, so a screen redraws only for its own news.
        set(\.instruction, composer.instruction(for: state, at: now))
        set(\.content, composer.sheet(for: state, at: now))
        set(\.problem, state.problem.map { composer.presentation(of: $0, in: state) })
        if sheet == .allSteps { set(\.steps, composer.steps(of: state, at: now)) }
        updateMap()
    }

    private func reset() {
        instruction = nil
        content = .init()
        problem = nil
        steps = []
        map = nil
        laterDepartures = []
        sheet = nil
        isMinimised = false
    }

    private func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<NavigationModel, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    private func updateMap() {
        guard let state else { return }
        var map = NavigationMapBuilder(turnsMap: turnsMap).map(for: state, camera: isMinimised ? .free : camera)
        #if DEBUG || targetEnvironment(simulator)
        map.simulatedRider = simulatedRider
        #endif
        set(\.map, map)
    }

    private func sheetDidChange(from old: Sheet?) {
        if sheet == .allSteps, let state {
            steps = composer.steps(of: state, at: now)
            camera = .wholeRoute
        } else if old == .allSteps, camera == .wholeRoute {
            camera = .following
        }
    }

    // MARK: - Rider

    func start(_ option: RouteOption, usesLocation: Bool, using guidance: any NavigationGuiding) {
        isMinimised = false
        sheet = nil
        // The trip on screen goes on instead of starting over.
        guard state?.trip.option.id != option.id || state?.phase == .arrived else { return }
        guidance.start(option, usesLocation: usesLocation)
    }

    func send(_ action: NavigationAction, using guidance: any NavigationGuiding) {
        guidance.send(action)
    }

    func end(using guidance: any NavigationGuiding) {
        guidance.end()
    }

    /// The next rides of the same line in the same direction, from the timetable.
    func loadLaterDepartures(using gtfsService: any GTFSService) async {
        laterDepartures = []
        guard state?.phase == .waiting, let ride = state?.step?.ride, !ride.isUnscheduled,
            let stopID = ride.firstLeg.originStopId, let departure = ride.firstLeg.scheduledDepartureTime
        else { return }
        let stop = Stop(
            id: stopID,
            name: ride.boardingStop.name,
            location: ride.firstLeg.origin,
            modes: [ride.mode],
            dataSource: .gtfs,
            gtfsStopID: stopID
        )
        let departures = await gtfsService.scheduledDepartures(
            for: stop,
            at: departure.addingTimeInterval(60),
            limit: 60
        )
        guard !Task.isCancelled else { return }
        laterDepartures =
            departures
            .filter { $0.lineName == ride.lineName && $0.mode == ride.mode }
            .filter { $0.destination.stationDisplayName == ride.firstLeg.headsign?.stationDisplayName }
            .prefix(3)
            .map { composer.format.clock($0.departureDate) }
    }
}

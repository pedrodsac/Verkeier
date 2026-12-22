#if DEBUG || targetEnvironment(simulator)
import SwiftUI

/// Plays made-up trips in the real navigation screens, so every situation can be
/// watched without going outside.
///
/// It stands in front of the real guidance and passes everything on while
/// nothing is played. A real trip is never touched: while one is under way no
/// scenario starts, and a scenario keeps its trip in a file of its own.
///
/// Launch the app with `NAVIGATION_SCENARIO=<id>` or `NAVIGATION_SCENARIO=all`
/// to begin at once. Release builds for a phone have none of this.
@MainActor @Observable
final class NavigationSimulator: NavigationGuiding {
    enum Speed: String, CaseIterable, Identifiable {
        case auto = "Auto"
        case real = "1×"
        case five = "5×"
        case twenty = "20×"
        var id: Self { self }

        /// Nil lets the scenario decide.
        var factor: Double? {
            switch self {
            case .auto: nil
            case .real: 1
            case .five: 5
            case .twenty: 20
            }
        }
    }

    private(set) var playing: SimulationScenario?
    /// What happens now, in a few words.
    private(set) var caption = ""
    private(set) var playsAll = false
    private(set) var isSkipping = false
    /// The scenario is over. Its last screen stays until the viewer moves on.
    private(set) var hasEnded = false
    var isPaused = false
    var speed = Speed.auto
    /// Takes the offered route when the viewer does not tap first.
    var tapsForRider = true {
        didSet { run?.tapsForRider = tapsForRider }
    }

    @ObservationIgnored private let guidance: any NavigationGuiding
    @ObservationIgnored private let model: NavigationModel
    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored private let surroundings: SimulationRun.Surroundings
    @ObservationIgnored private let output: SimulatedOutput
    @ObservationIgnored private var run: SimulationRun?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var hasPlayedRequest = false
    /// Settings of the simulation, apart from the rider's own.
    @ObservationIgnored private let defaults = UserDefaults(suiteName: "NavigationSimulation") ?? .standard
    private static let isPlayingKey = "isPlaying"

    init(
        guidance: any NavigationGuiding,
        model: NavigationModel,
        preferences: AppPreferences,
        surroundings: SimulationRun.Surroundings
    ) {
        self.guidance = guidance
        self.model = model
        self.preferences = preferences
        output = SimulatedOutput(presenter: surroundings.presenter, feedback: surroundings.feedback)
        var surroundings = surroundings
        surroundings.presenter = output
        surroundings.feedback = output
        self.surroundings = surroundings
    }

    /// "Next T1" on the waiting screen comes from the simulated timetable.
    var timetable: (any GTFSService)? { playing == nil ? nil : run.map { SimulatedTimetable(world: $0.world) } }

    /// Position in the list, such as "3 of 28".
    var progress: String? {
        guard playsAll, let index = index(of: playing) else { return nil }
        return "\(index + 1) of \(SimulationScenario.all.count)"
    }

    private func index(of scenario: SimulationScenario?) -> Int? {
        SimulationScenario.all.firstIndex { $0.id == scenario?.id }
    }

    // MARK: - Playing

    func play(_ scenario: SimulationScenario) {
        guard guidance.state == nil else { return }
        stopRun()
        let run = SimulationRun(scenario, at: .now, preferences: simulatedPreferences(), surroundings: surroundings)
        run.tapsForRider = tapsForRider
        run.onChange = { [weak self] in self?.show($0, at: $1) }
        run.onShow = { [weak self] in self?.open($0) }
        self.run = run
        playing = scenario
        hasEnded = false
        isPaused = false
        model.isMinimised = false
        model.sheet = nil
        defaults.set(true, forKey: Self.isPlayingKey)
        run.start()
        report()
        loop = Task { [weak self] in await self?.playToEnd(run) }
    }

    func playAll() {
        guard guidance.state == nil, let first = SimulationScenario.all.first else { return }
        playsAll = true
        play(first)
    }

    /// The scenario after this one, or the end.
    func next() {
        let scenarios = SimulationScenario.all
        guard let index = index(of: playing), index + 1 < scenarios.count else { return stop() }
        play(scenarios[index + 1])
    }

    func replay() {
        if let playing { play(playing) }
    }

    func stop() {
        stopRun()
        playing = nil
        playsAll = false
        hasEnded = false
        caption = ""
        show(nil, at: .now)
        defaults.set(false, forKey: Self.isPlayingKey)
    }

    private func stopRun() {
        loop?.cancel()
        loop = nil
        isSkipping = false
        output.isMuted = false
        run?.end()
        run = nil
    }

    /// Runs ahead to the next thing worth seeing.
    func skip() {
        isPaused = false
        isSkipping = true
    }

    func playRequested() {
        guard !hasPlayedRequest else { return }
        hasPlayedRequest = true
        guard let id = ProcessInfo.processInfo.environment["NAVIGATION_SCENARIO"] else { return }
        if id == "all" { playAll() } else if let scenario = SimulationScenario.named(id) { play(scenario) }
    }

    /// Removes what a simulation left behind that was cut off with the app.
    func clearLeftovers() {
        guard defaults.bool(forKey: Self.isPlayingKey) else { return }
        defaults.set(false, forKey: Self.isPlayingKey)
        SimulationRun.clearSavedTrips()
        if guidance.state == nil { surroundings.presenter.end(nil, linger: 0) }
    }

    func appDidBecomeActive() { run?.appDidBecomeActive() }

    private func playToEnd(_ run: SimulationRun) async {
        if let moment = run.scenario.opensAt { await runAhead(run) { $0.contains(moment) } }
        while !Task.isCancelled, !run.isFinished {
            if isPaused {
                try? await Task.sleep(for: .milliseconds(100))
                continue
            }
            if isSkipping {
                await runAhead(run) { $0.contains(where: \.isMajor) }
                continue
            }
            let pace = speed.factor ?? run.naturalSpeed
            // Otherwise a path would arrive long after it was needed.
            if pace > 4 { await run.settle() }
            guard !Task.isCancelled else { return }
            run.step()
            report()
            try? await Task.sleep(for: .seconds(1 / pace))
        }
        guard !Task.isCancelled else { return }
        hasEnded = true
        report()
        guard playsAll else { return }
        try? await Task.sleep(for: .seconds(5))
        if !Task.isCancelled { next() }
    }

    private func runAhead(_ run: SimulationRun, until isThere: (Set<SimulationMoment>) -> Bool) async {
        isSkipping = true
        output.isMuted = true
        run.isSilent = true
        run.world.searchTime = .zero
        let start = run.log.count
        var seconds = 0
        while !Task.isCancelled, !run.isFinished, !run.log.dropFirst(start).contains(where: isThere) {
            await run.settle()
            guard !Task.isCancelled else { return }
            run.step()
            seconds += 1
            // Leaves the screen time to answer taps.
            if seconds % 60 == 0 { try? await Task.sleep(for: .milliseconds(1)) }
        }
        guard !Task.isCancelled else { return }
        run.world.searchTime = surroundings.searchTime
        run.isSilent = false
        output.isMuted = false
        isSkipping = false
        show(run.state, at: run.now)
        report()
    }

    // MARK: - Screens

    private func show(_ state: NavigationState?, at now: Date) {
        model.simulatedRider = run.map { .init(coordinate: $0.riderPosition) }
        model.update(
            state,
            at: now,
            usesMiles: preferences.distanceUnit == .imperial,
            turnsMap: preferences.navigationTurnsMap
        )
    }

    private func report() {
        let text = hasEnded ? "That was it" : run?.caption ?? ""
        if caption != text { caption = text }
    }

    private func open(_ screen: SimulationScreen) {
        withAnimation(.snappy(duration: 0.3)) {
            model.sheet =
                switch screen {
                case .allSteps: .allSteps
                case .endQuestion: .end
                case .navigation, .bar: nil
                }
            model.isMinimised = screen == .bar
        }
    }

    /// The rider's own choices, but nothing a scenario could change for them.
    private func simulatedPreferences() -> AppPreferences {
        let copy = AppPreferences(defaults: defaults)
        copy.distanceUnit = preferences.distanceUnit
        copy.navigationAlerts = preferences.navigationAlerts
        copy.offlineMode = false
        return copy
    }

    // MARK: - Guidance

    var state: NavigationState? { run == nil ? guidance.state : run?.state }
    var access: NavigationLocationAccess { guidance.access }
    func requestAccess() async -> NavigationLocationAccess { await guidance.requestAccess() }

    func start(_ option: RouteOption, usesLocation: Bool) {
        if run != nil { stop() }
        guidance.start(option, usesLocation: usesLocation)
    }

    func send(_ action: NavigationAction) {
        guard let run else { return guidance.send(action) }
        run.send(action)
        report()
    }

    func end() {
        guard let run else { return guidance.end() }
        if playsAll, run.state?.phase == .arrived { next() } else { stop() }
    }
}

extension EnvironmentValues {
    /// Nil in previews and where no simulator was made.
    @Entry var navigationSimulator: NavigationSimulator?
}
#endif

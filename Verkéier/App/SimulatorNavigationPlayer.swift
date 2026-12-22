#if targetEnvironment(simulator)
import Foundation

/// Travels along the trip under way faster than real time, so navigation can be
/// looked at without going outside, at any time of the day.
///
/// Launch the app in the simulator with `NAVIGATION_PLAYER=10` for ten times the
/// normal speed. Starting a route then moves the clock to its departure.
/// `NAVIGATION_PLAYER_PROBLEM` adds `late`, `platform`, `cancelled` or `missed`
/// to the first ride, and `NAVIGATION_PLAYER_ACCESS` pretends that location is
/// `denied` or `reduced`. The routes and times are real ones the rider planned; only
/// the position, the clock and the problem are made up. Device builds have none
/// of this.
@MainActor
final class SimulatorNavigationPlayer: NavigationLocationProviding {
    enum Problem: String { case late, platform, cancelled, missed }

    static var requested: SimulatorNavigationPlayer? {
        let environment = ProcessInfo.processInfo.environment
        guard let speed = environment["NAVIGATION_PLAYER"].flatMap(Double.init), speed > 0 else { return nil }
        let access: NavigationLocationAccess =
            switch environment["NAVIGATION_PLAYER_ACCESS"] {
            case "denied": .denied
            case "reduced": .reduced
            default: .full
            }
        let problem = environment["NAVIGATION_PLAYER_PROBLEM"].flatMap(Problem.init)
        return .init(speed: speed, problem: problem, access: access)
    }

    let access: NavigationLocationAccess
    weak var guidance: NavigationGuidanceService?
    private(set) var now = Date.now

    /// Its positions are ignored. It keeps the app running with the screen locked.
    private let background = CoreNavigationLocationService()
    private let speed: Double
    private let problem: Problem?
    private var loop: Task<Void, Never>?
    private var onUpdate: ((NavigationLocationUpdate) -> Void)?

    private var position: RouteMapCoordinate?
    private var pathNumber = -1
    private var along = 0.0
    /// The ride the player sits in, which may differ from what the engine thinks.
    private var vehicle: (step: Int, ride: NavigationRide)?
    private var stoppedAt: Date?

    init(speed: Double, problem: Problem?, access: NavigationLocationAccess) {
        self.speed = speed
        self.problem = problem
        self.access = access
    }

    // MARK: Clock

    func prepare(for option: RouteOption, from saved: NavigationState?) {
        now = saved?.fix?.time ?? saved?.phaseStartedAt ?? option.departureTime ?? .now
        position = saved?.fix?.coordinate ?? option.plan.legs.first.map { RouteMapCoordinate($0.origin) }
        pathNumber = -1
        vehicle = nil
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                step()
                try? await Task.sleep(for: .seconds(1 / speed))
            }
        }
    }

    private func step() {
        guard let state = guidance?.state else {
            loop?.cancel()
            return
        }
        now += 1
        let before = position
        move(state)
        if let position, onUpdate != nil {
            let moved = before.map { PathGeometry.meters(from: $0, to: position) } ?? 0
            let course = before.flatMap { moved > 0.3 ? PathGeometry([$0, position]).bearing(at: 0) : nil }
            onUpdate?(
                .fix(
                    .init(
                        latitude: position.latitude,
                        longitude: position.longitude,
                        accuracy: 6,
                        speed: moved,
                        course: course,
                        time: now
                    )
                )
            )
        }
        guidance?.tick()
    }

    // MARK: Rider

    private func move(_ state: NavigationState) {
        if let vehicle {
            ride(vehicle.ride, step: vehicle.step, state: state)
            return
        }
        switch state.step {
        case .walk: follow(state.guide.guidance?.path, number: state.guide.number, speed: 1.4)
        case .bike where state.phase == .biking:
            follow(state.guide.guidance?.path, number: state.guide.number, speed: 4.5)
        case let .bike(bike):
            // Half a minute to unlock a bike, then away with it.
            if now.timeIntervalSince(state.phaseStartedAt) > 30 { along += 4.5 }
            position = bike.path.coordinate(at: along)
        case let .ride(ride):
            position = ride.boardingStop.coordinate
            if let departure = ride.departure, now >= departure, !ride.isCancelled, problem != .missed {
                vehicle = (state.stepIndex, ride)
            }
        case nil: return
        }
    }

    private func follow(_ path: PathGeometry?, number: Int, speed: Double) {
        guard let path else { return }
        if number != pathNumber {
            pathNumber = number
            along = position.flatMap { path.match($0)?.along } ?? 0
        }
        along = min(path.length, along + speed)
        position = path.coordinate(at: along)
    }

    /// Between two stops with the times of the ride, leaving late from each so it
    /// stands at stops and drives at a real speed.
    private func ride(_ ride: NavigationRide, step: Int, state: NavigationState) {
        let current = state.trip.steps.indices.contains(step) ? state.trip.steps[step].ride ?? ride : ride
        guard let departure = current.departure, let arrival = current.arrival, now < arrival else {
            position = current.alightingStop.coordinate
            if state.stepIndex != step { vehicle = nil }
            return
        }
        let share = now.timeIntervalSince(departure) / max(1, arrival.timeIntervalSince(departure))
        let even = current.path.length * min(1, max(0, share))
        let times = current.stops.compactMap { stop in stop.time.map { ($0, stop.along) } }
        var along = even
        for (start, end) in zip(times, times.dropFirst()) where start.0 <= now && now < end.0 {
            let time = end.0.timeIntervalSince(start.0)
            let drive = max(1, min(time, (end.1 - start.1) / 9))
            let part = max(0, 1 - end.0.timeIntervalSince(now) / drive)
            along = start.1 + (end.1 - start.1) * part
        }
        position = current.path.coordinate(at: along)
    }

    // MARK: Location

    func requestAccess() async -> NavigationLocationAccess { access }
    func start(_ demand: NavigationLocationDemand, onUpdate: @escaping (NavigationLocationUpdate) -> Void) {
        self.onUpdate = onUpdate
        background.start(demand) { _ in }
    }
    func change(to demand: NavigationLocationDemand) { background.change(to: demand) }
    func stop() {
        onUpdate = nil
        background.stop()
    }

    // MARK: Live times

    /// Times as planned, with the chosen problem on the first ride.
    func realtime() -> any RouteRealtimeService { Realtime(problem: problem) }

    private struct Realtime: RouteRealtimeService {
        let problem: Problem?
        nonisolated var isAvailable: Bool { true }

        nonisolated func refreshedOption(_ option: RouteOption) async throws -> RouteOption {
            await MainActor.run { refresh(option) }
        }

        private func refresh(_ option: RouteOption) -> RouteOption {
            var isFirst = true
            let legs = option.plan.legs.map { leg -> RoutePlan.Leg in
                guard leg.transportKind == .transit else { return leg }
                defer { isFirst = false }
                let delay: TimeInterval = isFirst && problem == .late ? 180 : 0
                let departure = leg.scheduledDepartureTime?.addingTimeInterval(delay)
                let arrival = leg.scheduledArrivalTime?.addingTimeInterval(delay)
                return leg.replacingTimes(
                    departure: departure,
                    arrival: arrival,
                    realtimeDeparture: .some(departure),
                    realtimeArrival: .some(arrival),
                    platform: isFirst && problem == .platform ? .some("9") : nil,
                    liveStatus: isFirst && problem == .cancelled ? .cancelled : .live
                )
            }
            return option.replacingLegs(legs)
        }
    }
}
#endif

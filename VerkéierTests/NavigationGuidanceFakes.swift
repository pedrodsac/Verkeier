import Foundation
@testable import Verkeier

/// Runs ``NavigationGuidanceService`` with a clock, positions and a Live
/// Activity that a test controls.
@MainActor
final class NavigationBench {
    final class Location: NavigationLocationProviding {
        var access = NavigationLocationAccess.full
        private(set) var demands: [NavigationLocationDemand] = []
        private(set) var isRunning = false
        var onUpdate: ((NavigationLocationUpdate) -> Void)?

        func requestAccess() async -> NavigationLocationAccess { access }
        func start(_ demand: NavigationLocationDemand, onUpdate: @escaping (NavigationLocationUpdate) -> Void) {
            self.onUpdate = onUpdate
            isRunning = true
            demands.append(demand)
        }
        func change(to demand: NavigationLocationDemand) { demands.append(demand) }
        func stop() {
            onUpdate = nil
            isRunning = false
        }
    }

    final class Presenter: NavigationActivityPresenting, NavigationFeedbackPlaying {
        var isShowing = false
        /// False when Live Activities are switched off.
        var isAllowed = true
        private(set) var tripIDs: [UUID] = []
        private(set) var updates: [NavigationActivityAttributes.ContentState] = []
        private(set) var alerts: [String] = []
        private(set) var last: NavigationActivityAttributes.ContentState?
        private(set) var linger: TimeInterval?
        private(set) var played: [NavigationAlert.Kind] = []
        private(set) var notified: [String] = []

        func begin(tripID: UUID, content: NavigationActivityAttributes.ContentState, staleDate _: Date) {
            tripIDs.append(tripID)
            isShowing = isAllowed
            updates.append(content)
        }
        func update(
            _ content: NavigationActivityAttributes.ContentState, staleDate _: Date,
            alert: (title: String, body: String)?
        ) {
            updates.append(content)
            if let alert { alerts.append("\(alert.title): \(alert.body)") }
        }
        func end(_ content: NavigationActivityAttributes.ContentState?, linger: TimeInterval) {
            isShowing = false
            last = content
            self.linger = linger
        }
        func play(_ kind: NavigationAlert.Kind) { played.append(kind) }
        func notify(title: String, body _: String) { notified.append(title) }
    }

    /// Straight to the goal along the planned walk.
    private struct Paths: WalkGuidanceProviding {
        nonisolated func guidance(
            from origin: LocationPoint, to destination: LocationPoint, by _: GuidedTransport
        ) async throws -> WalkGuidance {
            await MainActor.run {
                let goal = RouteMapCoordinate(destination)
                let start = RouteMapCoordinate(origin)
                for walk in [NavigationFixtures.firstWalk, NavigationFixtures.change, NavigationFixtures.lastWalk]
                where walk.mapCoordinates.last == goal {
                    let line = PathGeometry(walk.mapCoordinates)
                    guard let match = line.match(start) else { continue }
                    let rest = line.slice(from: match.along, to: line.length)
                    return NavigationFixtures.guidance(match.offset < 3 ? rest : [start] + rest)
                }
                return NavigationFixtures.guidance([start, goal])
            }
        }
    }

    struct Rerouter: NavigationRerouting {
        var answer: NavigationAlternative?
        nonisolated func alternative(
            for _: NavigationSearch, filters _: RoutePlannerFilters
        ) async -> NavigationAlternative? { await answer }
    }

    struct Realtime: RouteRealtimeService {
        var option: RouteOption?
        nonisolated var isAvailable: Bool { true }
        nonisolated func refreshedOption(_ current: RouteOption) async throws -> RouteOption {
            guard let option = await option else { throw RouteRealtimeError.unavailable }
            return option
        }
    }

    let location = Location()
    let presenter = Presenter()
    let preferences: AppPreferences
    let store: NavigationTripStore
    private(set) var service: NavigationGuidanceService!
    var now = NavigationFixtures.anchor
    var isAppActive = false

    init(
        store: NavigationTripStore? = nil,
        realtime: any RouteRealtimeService = UnavailableRouteRealtimeService(),
        rerouter: Rerouter = Rerouter()
    ) {
        let suite = "NavigationBench-\(UUID().uuidString)"
        preferences = AppPreferences(defaults: UserDefaults(suiteName: suite)!)
        self.store =
            store
            ?? NavigationTripStore(
                url: URL.temporaryDirectory.appending(path: "NavigationBench/\(UUID().uuidString).json")
            )
        service = NavigationGuidanceService(
            services: .init(
                location: location, paths: Paths(), rerouter: rerouter, realtime: realtime,
                presenter: presenter, feedback: presenter
            ),
            preferences: preferences,
            store: self.store,
            clock: { [unowned self] in now },
            ticksEverySecond: false,
            isAppActive: { [unowned self] in isAppActive }
        )
    }

    var phase: NavigationState.Phase? { service.state?.phase }

    /// Lets the answers of paths and live times arrive.
    func settle() async {
        for _ in 0..<20 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(5))
        for _ in 0..<20 { await Task.yield() }
    }

    func fix(_ position: (Double, Double), speed: Double = 0, course: Double? = nil) {
        now += 1
        let point = NavigationFixtures.point(position.0, position.1)
        location.onUpdate?(
            .fix(
                .init(
                    latitude: point.latitude, longitude: point.longitude, accuracy: 8,
                    speed: speed, course: course, time: now
                )
            )
        )
        service.tick()
    }

    func move(from start: (Double, Double), to end: (Double, Double), speed: Double) {
        let length = ((end.0 - start.0) * (end.0 - start.0) + (end.1 - start.1) * (end.1 - start.1)).squareRoot()
        let course = (atan2(end.0 - start.0, end.1 - start.1) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        var travelled = 0.0
        while travelled < length {
            travelled = min(length, travelled + speed)
            let share = travelled / length
            fix(
                (start.0 + (end.0 - start.0) * share, start.1 + (end.1 - start.1) * share),
                speed: speed, course: course
            )
        }
    }

    func stand(at position: (Double, Double), until time: TimeInterval) {
        while now < NavigationFixtures.at(time) { fix(position) }
    }

    func walkToTram() async {
        await settle()
        move(from: (0, 0), to: (0, 100), speed: 1.4)
        move(from: (0, 100), to: (-190, 100), speed: 1.4)
        await settle()
    }
}

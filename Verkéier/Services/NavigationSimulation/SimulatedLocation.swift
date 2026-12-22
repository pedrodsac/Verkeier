#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Reports the simulated rider's position the way Core Location would: only
/// after the distance navigation asked for, and as precisely as the signal allows.
@MainActor
final class SimulatedLocation: NavigationLocationProviding {
    enum Signal: Sendable { case good, weak, none }

    let access = NavigationLocationAccess.full
    var signal = Signal.good

    /// Its positions are ignored. It keeps the app running with the screen locked.
    private let background: (any NavigationLocationProviding)?
    private var demand: NavigationLocationDemand?
    private var onUpdate: ((NavigationLocationUpdate) -> Void)?
    private var lastPosition: RouteMapCoordinate?
    private var lastSent: RouteMapCoordinate?

    init(background: (any NavigationLocationProviding)?) { self.background = background }

    /// Call it every simulated second.
    func move(to position: RouteMapCoordinate, at now: Date) {
        let line = lastPosition.map { PathGeometry([$0, position]) }
        lastPosition = position
        guard signal != .none, let demand, let onUpdate else { return }
        if demand.distance > 0, let lastSent,
            PathGeometry.meters(from: lastSent, to: position) < demand.distance
        {
            return
        }
        lastSent = position
        // Nobody is that fast: the phone has only corrected itself.
        let speed = line.flatMap { $0.length < 60 ? $0.length : nil }
        onUpdate(
            .fix(
                .init(
                    latitude: position.latitude,
                    longitude: position.longitude,
                    accuracy: signal == .weak ? 90 : 6,
                    speed: speed,
                    course: (speed ?? 0) > 0.3 ? line?.bearing(at: 0) : nil,
                    time: now
                )
            )
        )
    }

    func requestAccess() async -> NavigationLocationAccess { access }

    func start(_ demand: NavigationLocationDemand, onUpdate: @escaping (NavigationLocationUpdate) -> Void) {
        self.demand = demand
        self.onUpdate = onUpdate
        lastSent = nil
        background?.start(demand) { _ in }
    }

    func change(to demand: NavigationLocationDemand) {
        self.demand = demand
        background?.change(to: demand)
    }

    func stop() {
        demand = nil
        onUpdate = nil
        background?.stop()
    }
}
#endif

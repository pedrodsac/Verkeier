import CoreLocation
import Foundation

/// How much of the rider's location the app may use.
nonisolated enum NavigationLocationAccess: Hashable, Sendable {
    case notAsked, denied
    /// Allowed, but only roughly.
    case reduced
    case full
}

/// How precise positions have to be right now. Less saves battery.
nonisolated struct NavigationLocationDemand: Hashable, Sendable {
    enum Accuracy: Hashable, Sendable { case best, tenMeters, hundredMeters }

    let accuracy: Accuracy
    /// Metres to move before the next position. 0 reports every one.
    let distance: Double
}

nonisolated enum NavigationLocationUpdate: Sendable {
    case fix(NavigationFix)
    case access(NavigationLocationAccess)
}

/// Follows the rider during a trip, also with the screen off.
@MainActor
protocol NavigationLocationProviding: AnyObject {
    var access: NavigationLocationAccess { get }
    /// Asks for whatever is still missing, and waits for the answer.
    func requestAccess() async -> NavigationLocationAccess
    func start(_ demand: NavigationLocationDemand, onUpdate: @escaping (NavigationLocationUpdate) -> Void)
    func change(to demand: NavigationLocationDemand)
    func stop()
}

/// Used in previews, where there is no rider.
final class UnavailableNavigationLocationService: NavigationLocationProviding {
    let access = NavigationLocationAccess.denied
    func requestAccess() async -> NavigationLocationAccess { access }
    func start(_: NavigationLocationDemand, onUpdate _: @escaping (NavigationLocationUpdate) -> Void) {}
    func change(to _: NavigationLocationDemand) {}
    func stop() {}
}

final class CoreNavigationLocationService: NSObject, NavigationLocationProviding {
    /// Named in `NSLocationTemporaryUsageDescriptionDictionary`.
    private static let precisePurpose = "Navigation"

    private let manager = CLLocationManager()
    private var session: CLBackgroundActivitySession?
    private var onUpdate: ((NavigationLocationUpdate) -> Void)?
    private var waiting: [CheckedContinuation<Void, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
    }

    var access: NavigationLocationAccess {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.accuracyAuthorization == .fullAccuracy ? .full : .reduced
        case .notDetermined: .notAsked
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    func requestAccess() async -> NavigationLocationAccess {
        if access == .notAsked {
            manager.requestWhenInUseAuthorization()
            await withCheckedContinuation { waiting.append($0) }
        }
        if access == .reduced {
            try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: Self.precisePurpose)
        }
        return access
    }

    func start(_ demand: NavigationLocationDemand, onUpdate: @escaping (NavigationLocationUpdate) -> Void) {
        self.onUpdate = onUpdate
        change(to: demand)
        if session == nil { session = CLBackgroundActivitySession() }
        // Needs the `location` background mode in `Info.plist`, or it ends the app.
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
    }

    func change(to demand: NavigationLocationDemand) {
        manager.desiredAccuracy =
            switch demand.accuracy {
            case .best: kCLLocationAccuracyBest
            case .tenMeters: kCLLocationAccuracyNearestTenMeters
            case .hundredMeters: kCLLocationAccuracyHundredMeters
            }
        manager.distanceFilter = demand.distance > 0 ? demand.distance : kCLDistanceFilterNone
    }

    func stop() {
        onUpdate = nil
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        session?.invalidate()
        session = nil
    }

    private func accessDidChange() {
        if access != .notAsked {
            waiting.forEach { $0.resume() }
            waiting = []
        }
        onUpdate?(.access(access))
    }
}

extension CoreNavigationLocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_: CLLocationManager) {
        Task { @MainActor in accessDidChange() }
    }

    nonisolated func locationManager(_: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let fixes = locations.map(NavigationFix.init)
        Task { @MainActor in fixes.forEach { onUpdate?(.fix($0)) } }
    }

    nonisolated func locationManager(_: CLLocationManager, didFailWithError _: any Error) {
        // The engine notices silence by itself.
    }
}

nonisolated extension NavigationFix {
    init(_ location: CLLocation) {
        self.init(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            // Core Location marks an unusable position with a negative accuracy.
            accuracy: location.horizontalAccuracy >= 0 ? location.horizontalAccuracy : 10_000,
            speed: location.speed >= 0 ? location.speed : nil,
            course: location.course >= 0 ? location.course : nil,
            time: location.timestamp
        )
    }
}

nonisolated extension NavigationState {
    /// Nil when the step needs no location.
    func locationDemand(at now: Date) -> NavigationLocationDemand? {
        guard location != .off, !isFinished else { return nil }
        switch phase {
        case .arrived: return nil
        case .walking, .biking: return .init(accuracy: .best, distance: 0)
        case .waiting where problem?.kind.isOffRide == true: return .init(accuracy: .tenMeters, distance: 0)
        case .waiting, .takingBike: return .init(accuracy: .tenMeters, distance: 15)
        case .riding:
            // Getting off shows in positions that stand still.
            guard let step = step?.ride, !ride.isStopNear, problem?.kind.isOffRide != true else {
                return .init(accuracy: .tenMeters, distance: 0)
            }
            // Far from the stop a rough position is enough. Near it, or when only
            // the clock is known and time is running out, it is not.
            let left = ride.along.map { step.alightingStop.along - $0 } ?? .infinity
            let timeLeft = (step.arrival ?? now).timeIntervalSince(now)
            return left > 3_000 && timeLeft > 4 * 60
                ? .init(accuracy: .hundredMeters, distance: 50) : .init(accuracy: .tenMeters, distance: 25)
        }
    }
}

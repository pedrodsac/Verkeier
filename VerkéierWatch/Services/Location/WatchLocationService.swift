import CoreLocation
import Observation

/// One-off location fixes for nearby stops. The watch never tracks the rider
/// continuously: a fix is taken when the list appears or is refreshed.
@MainActor @Observable
final class WatchLocationService: NSObject {
    enum Authorization: Equatable {
        case notDetermined
        case denied
        case allowed
    }

    private(set) var authorization: Authorization = .notDetermined

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var pending: [CheckedContinuation<CLLocation?, Never>] = []
    @ObservationIgnored private var authorizationWaiters: [CheckedContinuation<Void, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorization = Self.authorization(for: manager.authorizationStatus)
    }

    /// The wrist's location, asking for permission first if needed. `nil`
    /// when location is denied or unavailable.
    func currentLocation() async -> CLLocation? {
        if authorization == .notDetermined {
            await withCheckedContinuation { continuation in
                authorizationWaiters.append(continuation)
                manager.requestWhenInUseAuthorization()
            }
        }
        guard authorization == .allowed else { return nil }
        if let recent = manager.location, recent.timestamp.timeIntervalSinceNow > -60 {
            return recent
        }
        return await withCheckedContinuation { continuation in
            pending.append(continuation)
            if pending.count == 1 { manager.requestLocation() }
        }
    }

    private func finish(_ location: CLLocation?) {
        let waiting = pending
        pending = []
        waiting.forEach { $0.resume(returning: location) }
    }

    private static func authorization(for status: CLAuthorizationStatus) -> Authorization {
        switch status {
        case .notDetermined: .notDetermined
        case .authorizedAlways, .authorizedWhenInUse: .allowed
        default: .denied
        }
    }
}

extension WatchLocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            authorization = Self.authorization(for: status)
            guard authorization != .notDetermined else { return }
            let waiters = authorizationWaiters
            authorizationWaiters = []
            waiters.forEach { $0.resume() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last
        Task { @MainActor in finish(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in finish(nil) }
    }
}

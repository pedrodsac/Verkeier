import CoreLocation
import UIKit

/// Wakes the app when the rider moves, so a pending commute reminder can be
/// replanned from where they are.
///
/// Phase 3 of `docs/CALENDAR_COMMUTE_REMINDERS.md`. Uses significant-change
/// monitoring (about 500 m), which needs Always location but not the
/// `location` background mode, and relaunches the app if it was not running.
protocol CommuteLocationWaking: AnyObject {
    var isAuthorizedAlways: Bool { get }
    var isMonitoring: Bool { get }
    func requestAlwaysAuthorization()
    func startMonitoring()
    func stopMonitoring()
}

/// Production monitor. Create it at launch: after a relaunch iOS delivers the
/// new location only once monitoring is started again.
final class SignificantChangeLocationWakes: NSObject, CommuteLocationWaking {
    /// Called with each new location, in the foreground or background.
    var onMove: ((CLLocation) async -> Void)?
    private(set) var isMonitoring = false
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
    }

    var isAuthorizedAlways: Bool { manager.authorizationStatus == .authorizedAlways }

    func requestAlwaysAuthorization() {
        manager.requestAlwaysAuthorization()
    }

    func startMonitoring() {
        guard isAuthorizedAlways, CLLocationManager.significantLocationChangeMonitoringAvailable() else { return }
        manager.startMonitoringSignificantLocationChanges()
        isMonitoring = true
    }

    func stopMonitoring() {
        manager.stopMonitoringSignificantLocationChanges()
        isMonitoring = false
    }

    private func handle(_ location: CLLocation) async {
        guard let onMove else { return }
        // A location wake gives the app only a few seconds; ask for the usual
        // extra background time and give it back when done.
        let backgroundTask = BackgroundTaskToken(name: "CommuteReminderLocationWake")
        await onMove(location)
        backgroundTask.end()
    }
}

extension SignificantChangeLocationWakes: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in await self.handle(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
}

/// Extra background time from `UIApplication`, ended exactly once.
private final class BackgroundTaskToken {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}

/// For previews, tests and devices without Always location: never wakes the app.
nonisolated final class UnavailableCommuteLocationWakes: CommuteLocationWaking {
    var isAuthorizedAlways: Bool { false }
    var isMonitoring: Bool { false }
    func requestAlwaysAuthorization() {}
    func startMonitoring() {}
    func stopMonitoring() {}
}

/// When moving should wake the app.
nonisolated enum CommuteLocationWakePolicy {
    /// Only while a leave reminder is still ahead: afterwards a new origin
    /// cannot change when to leave.
    static func shouldMonitor(settings: CommuteReminderSettings, record: CommuteReminderRecord?, now: Date) -> Bool {
        guard settings.isEnabled, settings.updatesWhenMoving, let leaveBy = record?.leaveBy else { return false }
        return leaveBy > now
    }
}

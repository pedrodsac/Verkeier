#if DEBUG
import ActivityKit
import CoreLocation
import Observation
import UIKit

/// Runs a navigation field test: records location and updates a bare Live
/// Activity until it is stopped, also while the phone is locked.
///
/// Phase 0 of `docs/navigation/NAVIGATION_PLAN.md`. Debug builds only, because
/// it is a measuring tool.
@Observable
@MainActor
final class NavigationTestRecorder: NSObject {
    enum Problem: Error, Equatable {
        case liveActivitiesOff, locationDenied, locationImprecise, notStarted
    }

    static let shared = NavigationTestRecorder(store: .standard)
    static let alertDelay = 10

    private(set) var recordingID: String?
    private(set) var startedAt: Date?
    private(set) var fixCount = 0
    private(set) var lastAccuracy: Double?
    private(set) var updateCount = 0
    private(set) var currentInterval: Int?
    private(set) var markCount = 0
    private(set) var movement = NavigationTestMovement.walk
    private(set) var problem: Problem?

    @ObservationIgnored let store: NavigationTestStore
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var backgroundSession: CLBackgroundActivitySession?
    @ObservationIgnored private var activity: Activity<NavigationTestActivityAttributes>?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var pace = NavigationTestPace.rotating
    @ObservationIgnored private var travelled = 0.0
    @ObservationIgnored private var lastLocation: CLLocation?

    var isRecording: Bool { recordingID != nil }

    init(store: NavigationTestStore) {
        self.store = store
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
        NavigationTestIntentActions.mark = { [weak self] in await self?.mark() }
        NavigationTestIntentActions.alertSoon = { [weak self] in self?.alertSoon() }
    }

    // MARK: - Starting and stopping

    func start(movement: NavigationTestMovement, pace: NavigationTestPace) async {
        guard !isRecording else { return }
        do {
            try checkRequirements()
            try await begin(movement: movement, pace: pace)
            problem = nil
        } catch {
            problem = error as? Problem ?? .notStarted
        }
    }

    private func checkRequirements() throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw Problem.liveActivitiesOff }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: break
        default:
            manager.requestWhenInUseAuthorization()
            throw Problem.locationDenied
        }
        guard manager.accuracyAuthorization == .fullAccuracy else { throw Problem.locationImprecise }
    }

    private func begin(movement: NavigationTestMovement, pace: NavigationTestPace) async throws {
        await cleanUpInterruptedTests()
        let start = Date.now
        let id = try store.prepareRecording(at: start)
        activity = try Activity.request(
            attributes: NavigationTestActivityAttributes(recordingID: id),
            content: content(sequence: 0, interval: pace.interval(at: 0), at: start),
            pushType: nil
        )
        recordingID = id
        startedAt = start
        self.movement = movement
        self.pace = pace
        fixCount = 0
        updateCount = 0
        markCount = 0
        travelled = 0
        lastLocation = nil
        lastAccuracy = nil

        var record = NavigationTestRecord(.start, at: start)
        record.note = movement.rawValue
        write(record)

        UIDevice.current.isBatteryMonitoringEnabled = true
        backgroundSession = CLBackgroundActivitySession()
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
        tasks = [
            Task { await self.sendUpdates(from: start) },
            Task { await self.recordBattery() },
            Task { await self.watchForRemoval() },
        ]
    }

    func stop() async {
        guard let id = recordingID else { return }
        tasks.forEach { $0.cancel() }
        tasks = []
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        backgroundSession?.invalidate()
        backgroundSession = nil
        writeBattery()
        write(NavigationTestRecord(.stop))
        UIDevice.current.isBatteryMonitoringEnabled = false
        recordingID = nil
        startedAt = nil
        currentInterval = nil
        await activity?.end(nil, dismissalPolicy: .immediate)
        activity = nil
        collectDrawnUpdates(recordingID: id)
    }

    /// Ends what a test left behind when iOS or a crash ended the app.
    func cleanUpInterruptedTests() async {
        guard !isRecording else { return }
        for activity in Activity<NavigationTestActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        store.recordingIDs().forEach(collectDrawnUpdates)
    }

    private func collectDrawnUpdates(recordingID: String) {
        try? store.collectDrawnUpdates(
            recordingID: recordingID,
            from: NavigationTestDrawLog.url(recordingID: recordingID)
        )
    }

    // MARK: - During the test

    func setMovement(_ movement: NavigationTestMovement) {
        guard isRecording, movement != self.movement else { return }
        self.movement = movement
        var record = NavigationTestRecord(.movement)
        record.note = movement.rawValue
        write(record)
    }

    func mark() async {
        guard isRecording else { return }
        markCount += 1
        var record = NavigationTestRecord(.mark)
        record.sequence = markCount
        record.isLocked = isLocked
        record.note = movement.rawValue
        write(record)
        // Shows the new count at once, so the rider sees that the button worked.
        await sendUpdate()
    }

    func alertSoon() {
        guard isRecording else { return }
        tasks.append(
            Task {
                try? await Task.sleep(for: .seconds(Self.alertDelay))
                guard !Task.isCancelled else { return }
                var record = NavigationTestRecord(.alert)
                record.isLocked = isLocked
                write(record)
                await sendUpdate(
                    alert: AlertConfiguration(
                        title: LocalizedStringResource("Navigation test", table: "NavigationTest"),
                        body: LocalizedStringResource("Turn left now", table: "NavigationTest"),
                        sound: .default
                    )
                )
            }
        )
    }

    private func sendUpdates(from start: Date) async {
        let clock = ContinuousClock()
        var next = clock.now
        while !Task.isCancelled {
            let interval = pace.interval(at: Date.now.timeIntervalSince(start))
            currentInterval = interval
            // Not awaited together with the next one: a slow call must not hide
            // behind a steady rhythm, so the wait starts from the planned time.
            await sendUpdate()
            next = max(next.advanced(by: .seconds(interval)), clock.now)
            try? await Task.sleep(until: next, clock: clock)
        }
    }

    private func sendUpdate(alert: AlertConfiguration? = nil) async {
        guard let activity, let interval = currentInterval else { return }
        updateCount += 1
        let sentAt = Date.now
        var record = NavigationTestRecord(.sent, at: sentAt)
        record.sequence = updateCount
        record.interval = interval
        record.isLocked = isLocked
        await activity.update(
            content(sequence: updateCount, interval: interval, at: sentAt),
            alertConfiguration: alert
        )
        record.callDuration = Date.now.timeIntervalSince(sentAt)
        write(record)
    }

    private func content(
        sequence: Int,
        interval: Int,
        at date: Date
    ) -> ActivityContent<NavigationTestActivityAttributes.ContentState> {
        ActivityContent(
            state: .init(
                sequence: sequence,
                sentAt: date,
                intervalSeconds: interval,
                distanceMeters: NavigationTestDistance.toNextTurn(travelled: travelled),
                marks: markCount
            ),
            staleDate: date.addingTimeInterval(90)
        )
    }

    private func recordBattery() async {
        while !Task.isCancelled {
            writeBattery()
            try? await Task.sleep(for: .seconds(60))
        }
    }

    private func writeBattery() {
        let device = UIDevice.current
        var record = NavigationTestRecord(.battery)
        record.battery = device.batteryLevel >= 0 ? Double(device.batteryLevel) : nil
        record.isCharging = device.batteryState == .charging || device.batteryState == .full
        record.isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        write(record)
    }

    private func watchForRemoval() async {
        guard let activity else { return }
        for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
            guard !Task.isCancelled else { return }
            writeProblem("Live Activity removed")
            return
        }
    }

    private func record(_ locations: [CLLocation]) {
        guard isRecording else { return }
        for location in locations {
            fixCount += 1
            lastAccuracy = location.horizontalAccuracy
            if let lastLocation, location.speed >= 0.5 {
                travelled += location.distance(from: lastLocation)
            }
            lastLocation = location
            var record = NavigationTestRecord(.location)
            record.fixTime = location.timestamp
            record.latitude = location.coordinate.latitude
            record.longitude = location.coordinate.longitude
            record.accuracy = location.horizontalAccuracy
            record.altitude = location.altitude
            record.speed = location.speed
            record.speedAccuracy = location.speedAccuracy
            record.course = location.course
            record.courseAccuracy = location.courseAccuracy
            write(record)
        }
    }

    private func writeProblem(_ text: String) {
        var record = NavigationTestRecord(.problem)
        record.note = text
        write(record)
    }

    private func write(_ record: NavigationTestRecord) {
        guard let recordingID else { return }
        try? store.append(record, recordingID: recordingID)
    }

    /// True once iOS has locked the phone's files, about ten seconds after the
    /// screen is locked. Always false on a phone without a passcode.
    private var isLocked: Bool { !UIApplication.shared.isProtectedDataAvailable }
}

extension NavigationTestRecorder: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in record(locations) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let text = "Location: \(error.localizedDescription)"
        Task { @MainActor in writeProblem(text) }
    }
}
#endif

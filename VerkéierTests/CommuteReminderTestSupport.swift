import CoreLocation
import Foundation
import UserNotifications

@testable import Verkeier

/// Shared values and fakes for the calendar commute reminder suites.
enum CommuteFixtures {
    /// 2027-01-15 08:00 UTC.
    nonisolated static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static let content = CommuteReminderContent(timeText: { date in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    })

    static let origin = LocationPoint(name: "Home", latitude: 49.6000, longitude: 6.1100)
    static let destination = CommuteDestination(name: "Dentist Kirchberg", latitude: 49.6300, longitude: 6.1600)

    static func minutes(_ value: Double) -> Date {
        now.addingTimeInterval(value * 60)
    }

    static func event(
        id: String = "dentist",
        title: String = "Dentist",
        startsIn minutesFromNow: Double = 60,
        locationText: String? = "Dentist Kirchberg\nAvenue J.F. Kennedy",
        coordinate: LocationPoint? = nil,
        calendarID: String = "home",
        isAllDay: Bool = false,
        isDeclined: Bool = false,
        isCancelled: Bool = false
    ) -> CalendarEventSnapshot {
        CalendarEventSnapshot(
            id: id,
            title: title,
            start: minutes(minutesFromNow),
            end: minutes(minutesFromNow + 60),
            locationText: locationText,
            coordinate: coordinate,
            calendarID: calendarID,
            isAllDay: isAllDay,
            isDeclined: isDeclined,
            isCancelled: isCancelled
        )
    }

    /// Walk to the stop, one ride, walk to the door. Times in minutes from ``now``.
    static func option(
        _ id: String,
        leave: Double,
        board: Double? = nil,
        alight: Double? = nil,
        arrive: Double,
        line: String = "16",
        stop: String = "Gare Centrale",
        tripID: String? = nil,
        liveStatus: RouteLegLiveStatus = .live,
        delayMinutes: Int? = nil,
        transit: Bool = true
    ) -> RouteOption {
        let board = board ?? leave + 4
        let alight = alight ?? arrive - 3
        let stopPoint = LocationPoint(name: stop, latitude: 49.6005, longitude: 6.1340)
        let exitPoint = LocationPoint(name: "Kirchberg", latitude: 49.6290, longitude: 6.1590)
        let legs: [RoutePlan.Leg] =
            transit
            ? [
                .init(
                    id: "\(id)-walk-1",
                    mode: .walking,
                    transportKind: .walking,
                    origin: origin,
                    destination: stopPoint,
                    departureTime: minutes(leave),
                    arrivalTime: minutes(board)
                ),
                .init(
                    id: "\(id)-ride",
                    mode: .bus,
                    transportKind: .transit,
                    tripId: tripID ?? "\(id)-trip",
                    origin: stopPoint,
                    destination: exitPoint,
                    departureTime: minutes(board),
                    arrivalTime: minutes(alight),
                    delayMinutes: delayMinutes,
                    liveStatus: liveStatus,
                    routeShortName: line
                ),
                .init(
                    id: "\(id)-walk-2",
                    mode: .walking,
                    transportKind: .walking,
                    origin: exitPoint,
                    destination: destination.locationPoint,
                    departureTime: minutes(alight),
                    arrivalTime: minutes(arrive)
                ),
            ]
            : [
                .init(
                    id: "\(id)-walk",
                    mode: .walking,
                    transportKind: .walking,
                    origin: origin,
                    destination: destination.locationPoint,
                    departureTime: minutes(leave),
                    arrivalTime: minutes(arrive)
                )
            ]
        return RouteOption(
            id: id,
            plan: RoutePlan(
                id: id,
                origin: origin,
                destination: destination.locationPoint,
                expectedTravelTime: (arrive - leave) * 60,
                distanceMeters: nil,
                legs: legs,
                dataSource: .local
            ),
            mapOverlay: nil
        )
    }

    static func settings(
        lead: Int = 10,
        arriveEarly: Int = 5,
        lookAhead: Int = 4,
        excluded: Set<String> = []
    ) -> CommuteReminderSettings {
        CommuteReminderSettings(
            isEnabled: true,
            leadTimeMinutes: lead,
            arriveEarlyMinutes: arriveEarly,
            lookAheadHours: lookAhead,
            excludedCalendarIDs: excluded
        )
    }

    static func temporaryStore() -> CommuteReminderStore {
        let suite = "CommuteReminderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return CommuteReminderStore(defaults: defaults)
    }
}

/// Records what the service schedules instead of using the system centre.
nonisolated final class FakeCommuteNotificationCenter: CommuteNotificationCenter, @unchecked Sendable {
    private let lock = NSLock()
    private var _added: [UNNotificationRequest] = []
    private var _removed: [String] = []
    var authorization: UNAuthorizationStatus = .authorized

    var added: [UNNotificationRequest] { lock.withLock { _added } }
    var removed: [String] { lock.withLock { _removed } }

    func notificationAuthorization() async -> UNAuthorizationStatus { authorization }
    func requestAuthorization(options _: UNAuthorizationOptions) async throws -> Bool {
        authorization == .authorized
    }
    func add(_ request: UNNotificationRequest) async throws { lock.withLock { _added.append(request) } }
    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        lock.withLock { _removed += identifiers }
    }
}

/// Returns a fixed result and counts calls.
nonisolated final class CountingRouteService: RouteService, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [RoutePlanningTime] = []
    private var _policies: [RouteRealtimeRefreshPolicy] = []
    var result: Result<RouteCalculation, RoutingError>
    /// How long a request with live data takes; the timetable answers at once.
    let liveDelay: Duration?

    init(_ result: Result<RouteCalculation, RoutingError>, liveDelay: Duration? = nil) {
        self.result = result
        self.liveDelay = liveDelay
    }

    var calls: [RoutePlanningTime] { lock.withLock { _calls } }
    var policies: [RouteRealtimeRefreshPolicy] { lock.withLock { _policies } }

    func calculateRoute(
        from _: LocationPoint,
        to _: LocationPoint,
        time: RoutePlanningTime,
        filters _: RoutePlannerFilters,
        realtimeRefreshPolicy: RouteRealtimeRefreshPolicy,
        page _: RouteSearchPage
    ) async throws -> RouteCalculation {
        lock.withLock {
            _calls.append(time)
            _policies.append(realtimeRefreshPolicy)
        }
        if let liveDelay, realtimeRefreshPolicy != .scheduleOnly {
            try await Task.sleep(for: liveDelay)
        }
        return try result.get()
    }

    @MainActor func openInAppleMaps(from _: LocationPoint, to _: LocationPoint) {}
}

nonisolated final class FakeGeocoder: PlaceGeocoding, @unchecked Sendable {
    private let lock = NSLock()
    private var _queries: [String] = []
    let result: LocationPoint?
    let fails: Bool

    init(_ result: LocationPoint?, fails: Bool = false) {
        self.result = result
        self.fails = fails
    }

    var queries: [String] { lock.withLock { _queries } }

    func coordinate(for text: String) async throws -> LocationPoint? {
        lock.withLock { _queries.append(text) }
        if fails { throw URLError(.notConnectedToInternet) }
        return result
    }
}

/// Records the background refresh requests the service makes.
final class FakeCommuteRefreshScheduler: CommuteRefreshScheduling {
    private(set) var requests: [Date] = []
    private(set) var cancelCount = 0

    func schedule(earliestBegin date: Date) { requests.append(date) }
    func cancel() { cancelCount += 1 }
}

/// A location monitor whose Always permission the test decides.
final class FakeCommuteLocationWakes: CommuteLocationWaking {
    var isAuthorizedAlways: Bool
    private(set) var isMonitoring = false
    private(set) var authorizationRequests = 0

    init(alwaysAllowed: Bool) {
        isAuthorizedAlways = alwaysAllowed
    }

    func requestAlwaysAuthorization() { authorizationRequests += 1 }
    func startMonitoring() { isMonitoring = true }
    func stopMonitoring() { isMonitoring = false }
}

nonisolated struct FixedCoverage: TransitCoverage {
    let covered: Bool?
    func covers(_: LocationPoint) async -> Bool? { covered }
}

import CoreLocation
import Foundation
import Observation
import UserNotifications

/// The slice of `UNUserNotificationCenter` that ``CommuteReminderService`` uses.
protocol CommuteNotificationCenter: Sendable {
    func notificationAuthorization() async -> UNAuthorizationStatus
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: CommuteNotificationCenter {
    func notificationAuthorization() async -> UNAuthorizationStatus {
        await notificationSettings().authorizationStatus
    }
}

/// Tells the rider when to leave for their next calendar event, using live data.
///
/// Each ``refresh(origin:filters:realtimeRefreshPolicy:liveDataTimeout:allowPlaceLookup:force:)`` reads the
/// calendar, plans a journey that arrives in time and replaces the pending
/// notifications. It runs while the app is open and, when iOS allows, from a
/// background app refresh task that every refresh reschedules; see
/// `docs/CALENDAR_COMMUTE_REMINDERS.md`.
@Observable
@MainActor
final class CommuteReminderService {
    private(set) var settings: CommuteReminderSettings
    private(set) var status: CommuteReminderStatus = .off
    private(set) var calendars: [CalendarSummary] = []
    private(set) var lastRefresh: Date?
    private(set) var isRefreshing = false

    @ObservationIgnored private let calendarService: any CalendarEventService
    @ObservationIgnored private let resolver: EventDestinationResolver
    @ObservationIgnored private let routeService: any RouteService
    @ObservationIgnored private let notificationCenter: any CommuteNotificationCenter
    @ObservationIgnored private let scheduler: any CommuteRefreshScheduling
    @ObservationIgnored private let locationWakes: any CommuteLocationWaking
    @ObservationIgnored private let store: CommuteReminderStore
    @ObservationIgnored private let content: CommuteReminderContent
    @ObservationIgnored private let now: @Sendable () -> Date

    /// Refreshes closer together than this are skipped unless forced.
    static let minimumRefreshInterval: TimeInterval = 120
    /// Below this distance the rider is already there.
    static let alreadyThereMeters: CLLocationDistance = 300

    init(
        calendarService: any CalendarEventService,
        resolver: EventDestinationResolver,
        routeService: any RouteService,
        notificationCenter: any CommuteNotificationCenter = UNUserNotificationCenter.current(),
        scheduler: any CommuteRefreshScheduling = UnavailableCommuteRefreshScheduler(),
        locationWakes: any CommuteLocationWaking = UnavailableCommuteLocationWakes(),
        store: CommuteReminderStore = .shared,
        content: CommuteReminderContent = CommuteReminderContent(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.calendarService = calendarService
        self.resolver = resolver
        self.routeService = routeService
        self.notificationCenter = notificationCenter
        self.scheduler = scheduler
        self.locationWakes = locationWakes
        self.store = store
        self.content = content
        self.now = now
        settings = store.settings
    }

    /// Turns reminders on after asking for calendar and notification access.
    func enable() async {
        guard await calendarService.requestAccess() else {
            status = .needsCalendarAccess
            return
        }
        let notificationsAllowed =
            (try? await notificationCenter.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard notificationsAllowed else {
            status = .needsNotificationAccess
            return
        }
        var updated = settings
        updated.isEnabled = true
        save(updated)
        calendars = calendarService.calendars()
    }

    func disable() {
        var updated = settings
        updated.isEnabled = false
        save(updated)
        clearScheduled()
        scheduler.cancel()
        updateLocationWakes()
        status = .off
    }

    /// Saves changed choices. The caller refreshes so the plan follows them.
    func update(_ newSettings: CommuteReminderSettings) {
        guard newSettings != settings else { return }
        save(newSettings)
        lastRefresh = nil
        if newSettings.updatesWhenMoving, !locationWakes.isAuthorizedAlways {
            locationWakes.requestAlwaysAuthorization()
        }
        updateLocationWakes()
    }

    /// Reads calendars and permission state for the settings screen.
    func loadStatus() async {
        calendars = calendarService.calendars()
        guard settings.isEnabled else {
            status = .off
            return
        }
        if calendarService.access() != .granted {
            status = .needsCalendarAccess
        } else if await notificationCenter.notificationAuthorization() == .denied {
            status = .needsNotificationAccess
        }
    }

    /// Makes sure iOS has a background refresh request while reminders are on.
    func scheduleBackgroundRefresh() {
        guard settings.isEnabled else { return }
        scheduler.schedule(earliestBegin: CommuteBackgroundSchedule.nextRefresh(record: store.record, now: now()))
    }

    /// Starts or stops waking on moves to match the settings and the plan.
    /// Call at launch too: monitoring must restart for a relaunch to deliver.
    func updateLocationWakes() {
        let wanted =
            locationWakes.isAuthorizedAlways
            && CommuteLocationWakePolicy.shouldMonitor(settings: settings, record: store.record, now: now())
        if wanted, !locationWakes.isMonitoring {
            locationWakes.startMonitoring()
        } else if !wanted, locationWakes.isMonitoring {
            locationWakes.stopMonitoring()
        }
    }

    /// Stops reminders for one occurrence the rider is not going to.
    func skipEvent(withKey eventKey: String) {
        store.suppress(eventKey: eventKey)
        if store.record?.eventKey == eventKey {
            clearScheduled()
        }
        lastRefresh = nil
    }

    /// Replans the reminder for the next event.
    ///
    /// - Parameter liveDataTimeout: When set, a route that waits longer than
    ///   this for live data is planned again from the timetable. Background
    ///   runs pass one because iOS gives them about 30 seconds.
    func refresh(
        origin: CLLocation?,
        filters: RoutePlannerFilters,
        realtimeRefreshPolicy: RouteRealtimeRefreshPolicy = .forceRefresh,
        liveDataTimeout: Duration? = nil,
        allowPlaceLookup: Bool = true,
        force: Bool = false
    ) async {
        guard settings.isEnabled else {
            status = .off
            updateLocationWakes()
            return
        }
        // Every run, whatever its outcome, asks for the next background run.
        defer {
            scheduleBackgroundRefresh()
            updateLocationWakes()
        }
        guard !isRefreshing else { return }
        let startedAt = now()
        if !force, let lastRefresh, startedAt.timeIntervalSince(lastRefresh) < Self.minimumRefreshInterval {
            return
        }
        guard calendarService.access() == .granted else {
            status = .needsCalendarAccess
            return
        }
        guard await notificationCenter.notificationAuthorization() != .denied else {
            status = .needsNotificationAccess
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }

        if let origin {
            store.lastOrigin = StoredOrigin(
                latitude: origin.coordinate.latitude,
                longitude: origin.coordinate.longitude,
                savedAt: startedAt
            )
        }
        guard let originPoint = store.lastOrigin?.locationPoint else {
            clearScheduled()
            status = .needsLocation
            return
        }

        let horizon = startedAt.addingTimeInterval(TimeInterval(settings.lookAheadHours) * 3_600)
        let events = calendarService.events(from: startedAt, to: horizon)
        store.pruneSuppressions(keeping: Set(events.map(\.occurrenceKey)))
        let candidates = CommuteEventSelector.candidates(
            events,
            now: startedAt,
            settings: settings,
            suppressedKeys: store.suppressedEventKeys
        )

        var next: (event: CalendarEventSnapshot, destination: CommuteDestination)?
        candidateLoop: for event in candidates {
            switch await resolver.resolve(event, allowLookup: allowPlaceLookup) {
            case .place(let destination):
                next = (event, destination)
                break candidateLoop
            case .noPlace:
                continue
            case .needsLookup:
                // A new event that only a lookup can place: keep what is
                // scheduled until a run that may look it up.
                return
            }
        }
        guard let next, distance(from: originPoint, to: next.destination) >= Self.alreadyThereMeters else {
            clearScheduled()
            status = .noUpcomingEvent
            lastRefresh = startedAt
            return
        }

        let arriveBy = next.event.start.addingTimeInterval(-TimeInterval(settings.arriveEarlyMinutes) * 60)
        let options: [RouteOption]
        do {
            let calculation = try await calculateRoute(
                from: originPoint,
                to: next.destination.locationPoint,
                arrivingBy: arriveBy,
                filters: filters,
                realtimeRefreshPolicy: realtimeRefreshPolicy,
                liveDataTimeout: liveDataTimeout
            )
            options = (calculation.options + calculation.supplementalOptions)
                .filter { !calculation.invalidatedOptionIDs.contains($0.id) }
        } catch RoutingError.noRouteFound {
            options = []
        } catch RoutingError.timetableUnavailable {
            status = .timetableUnavailable
            return
        } catch {
            // A passing failure, such as no network: keep what is scheduled.
            return
        }

        let decision = CommuteReminderPlanner.plan(
            event: next.event,
            destination: next.destination,
            options: options,
            now: now(),
            settings: settings,
            previous: store.record,
            content: content
        )
        await apply(decision)
        if let leaveBy = decision.record?.leaveBy {
            status = .scheduled(eventTitle: next.event.displayTitle, leaveBy: leaveBy)
        } else {
            status = .noRoute(eventTitle: next.event.displayTitle)
        }
        lastRefresh = startedAt
    }

    /// Plans with live data, falling back to the timetable when live data is
    /// slower than `liveDataTimeout`.
    private func calculateRoute(
        from origin: LocationPoint,
        to destination: LocationPoint,
        arrivingBy arriveBy: Date,
        filters: RoutePlannerFilters,
        realtimeRefreshPolicy: RouteRealtimeRefreshPolicy,
        liveDataTimeout: Duration?
    ) async throws -> RouteCalculation {
        let routeService = routeService
        let calculate: @Sendable (RouteRealtimeRefreshPolicy) async throws -> RouteCalculation = { policy in
            try await routeService.calculateRoute(
                from: origin,
                to: destination,
                time: .arriveBy(arriveBy),
                filters: filters,
                realtimeRefreshPolicy: policy,
                page: .initial
            )
        }
        guard let liveDataTimeout, realtimeRefreshPolicy != .scheduleOnly else {
            return try await calculate(realtimeRefreshPolicy)
        }
        let live: RouteCalculation? = try await withThrowingTaskGroup(of: RouteCalculation?.self) { group in
            group.addTask { try await calculate(realtimeRefreshPolicy) }
            group.addTask {
                try await Task.sleep(for: liveDataTimeout)
                return nil
            }
            defer { group.cancelAll() }
            return try await group.next() ?? nil
        }
        if let live { return live }
        return try await calculate(.scheduleOnly)
    }

    private func apply(_ decision: CommuteReminderPlanner.Decision) async {
        if !decision.remove.isEmpty {
            notificationCenter.removePendingNotificationRequests(withIdentifiers: decision.remove)
        }
        store.record = decision.record
        for request in decision.add {
            try? await notificationCenter.add(CommuteReminderNotification.request(for: request))
        }
    }

    /// Removes everything scheduled for the current occurrence.
    private func clearScheduled() {
        let decision = CommuteReminderPlanner.clear(previous: store.record)
        if !decision.remove.isEmpty {
            notificationCenter.removePendingNotificationRequests(withIdentifiers: decision.remove)
        }
        store.record = nil
    }

    private func save(_ newSettings: CommuteReminderSettings) {
        settings = newSettings
        store.settings = newSettings
    }

    private func distance(from origin: LocationPoint, to destination: CommuteDestination) -> CLLocationDistance {
        CLLocation(latitude: origin.latitude, longitude: origin.longitude)
            .distance(from: CLLocation(latitude: destination.latitude, longitude: destination.longitude))
    }
}

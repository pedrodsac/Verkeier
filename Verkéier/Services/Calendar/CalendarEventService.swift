import EventKit
import Foundation

/// Whether the app may read the user's calendar events.
nonisolated enum CalendarAccess: Hashable, Sendable {
    case notDetermined
    case granted
    /// Denied, restricted, or write-only: events cannot be read.
    case denied
}

/// Reads upcoming calendar events for commute reminders.
///
/// Implementations return ``CalendarEventSnapshot`` values so EventKit types
/// never leave the service.
protocol CalendarEventService: Sendable {
    nonisolated func access() -> CalendarAccess
    /// Asks for full calendar access. Returns whether events can be read.
    nonisolated func requestAccess() async -> Bool
    nonisolated func calendars() -> [CalendarSummary]
    /// Events overlapping `start..<end`, in start order.
    nonisolated func events(from start: Date, to end: Date) -> [CalendarEventSnapshot]
}

/// Production calendar access through EventKit.
nonisolated final class EventKitCalendarEventService: CalendarEventService, @unchecked Sendable {
    /// EKEventStore is safe to use from any thread once created.
    private let store = EKEventStore()

    /// Posted by EventKit when any calendar changes.
    static let changedNotification = Notification.Name.EKEventStoreChanged

    func access() -> CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    func calendars() -> [CalendarSummary] {
        guard access() == .granted else { return [] }
        return store.calendars(for: .event)
            .map { CalendarSummary(id: $0.calendarIdentifier, title: $0.title) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func events(from start: Date, to end: Date) -> [CalendarEventSnapshot] {
        guard access() == .granted else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate)
            .map(Self.snapshot)
            .sorted { $0.start < $1.start }
    }

    private static func snapshot(_ event: EKEvent) -> CalendarEventSnapshot {
        let coordinate = event.structuredLocation?.geoLocation.map {
            LocationPoint(
                name: event.structuredLocation?.title,
                latitude: $0.coordinate.latitude,
                longitude: $0.coordinate.longitude
            )
        }
        let ownStatus = event.attendees?.first(where: \.isCurrentUser)?.participantStatus
        return CalendarEventSnapshot(
            id: event.calendarItemIdentifier,
            title: event.title ?? "",
            start: event.startDate,
            end: event.endDate,
            locationText: event.location,
            coordinate: coordinate,
            calendarID: event.calendar?.calendarIdentifier ?? "",
            isAllDay: event.isAllDay,
            isDeclined: ownStatus == .declined,
            isCancelled: event.status == .canceled
        )
    }
}

/// Used where calendar access is not available, such as previews.
nonisolated struct UnavailableCalendarEventService: CalendarEventService {
    func access() -> CalendarAccess { .denied }
    func requestAccess() async -> Bool { false }
    func calendars() -> [CalendarSummary] { [] }
    func events(from _: Date, to _: Date) -> [CalendarEventSnapshot] { [] }
}

/// Fixed events for previews and tests.
nonisolated struct FixtureCalendarEventService: CalendarEventService {
    var accessState: CalendarAccess = .granted
    var calendarList: [CalendarSummary] = [
        CalendarSummary(id: "home", title: "Home"),
        CalendarSummary(id: "work", title: "Work"),
    ]
    var eventList: [CalendarEventSnapshot] = []

    func access() -> CalendarAccess { accessState }
    func requestAccess() async -> Bool { accessState == .granted }
    func calendars() -> [CalendarSummary] { calendarList }

    func events(from start: Date, to end: Date) -> [CalendarEventSnapshot] {
        eventList
            .filter { $0.end > start && $0.start < end }
            .sorted { $0.start < $1.start }
    }
}

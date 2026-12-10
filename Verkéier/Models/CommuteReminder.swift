import Foundation

/// A calendar event as the commute reminder sees it, with no EventKit types.
nonisolated struct CalendarEventSnapshot: Codable, Hashable, Identifiable, Sendable {
    /// EventKit's `calendarItemIdentifier`. Recurring events share it.
    let id: String
    let title: String
    let start: Date
    let end: Date
    /// The location text as typed or chosen in Calendar.
    let locationText: String?
    /// The coordinate Calendar's location picker stored, when there is one.
    let coordinate: LocationPoint?
    let calendarID: String
    let isAllDay: Bool
    let isDeclined: Bool
    let isCancelled: Bool

    init(
        id: String,
        title: String,
        start: Date,
        end: Date,
        locationText: String?,
        coordinate: LocationPoint? = nil,
        calendarID: String = "default",
        isAllDay: Bool = false,
        isDeclined: Bool = false,
        isCancelled: Bool = false
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.locationText = locationText
        self.coordinate = coordinate
        self.calendarID = calendarID
        self.isAllDay = isAllDay
        self.isDeclined = isDeclined
        self.isCancelled = isCancelled
    }

    /// Identifies one occurrence: a recurring event's occurrences share
    /// ``id``, and a moved event gets a new key.
    var occurrenceKey: String {
        let safeID = id.map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return "\(String(safeID))-\(Int(start.timeIntervalSince1970))"
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "your event" : trimmed
    }
}

/// A calendar the user can include in or leave out of commute reminders.
nonisolated struct CalendarSummary: Hashable, Identifiable, Sendable {
    let id: String
    let title: String
}

/// The user's choices for calendar commute reminders.
nonisolated struct CommuteReminderSettings: Codable, Hashable, Sendable {
    var isEnabled = false
    /// Minutes before the leave-by time that the notification arrives.
    var leadTimeMinutes = 10
    /// Minutes before the event start the rider wants to arrive.
    var arriveEarlyMinutes = 5
    /// Only events starting within this many hours get a reminder.
    var lookAheadHours = 4
    /// Calendars the user turned off. New calendars are included.
    var excludedCalendarIDs: Set<String> = []
    /// Replan when the rider moves, using Always location (phase 3).
    var updatesWhenMoving = false

    static let leadTimeOptions = [5, 10, 15, 20]
    static let arriveEarlyOptions = [0, 5, 10, 15]
    static let lookAheadOptions = [2, 4, 8]
}

extension CommuteReminderSettings {
    // Settings saved by an older version lack newer keys: keep their defaults.
    nonisolated init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        let defaults = self
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        leadTimeMinutes = try container.decodeIfPresent(Int.self, forKey: .leadTimeMinutes) ?? defaults.leadTimeMinutes
        arriveEarlyMinutes =
            try container.decodeIfPresent(Int.self, forKey: .arriveEarlyMinutes) ?? defaults.arriveEarlyMinutes
        lookAheadHours = try container.decodeIfPresent(Int.self, forKey: .lookAheadHours) ?? defaults.lookAheadHours
        excludedCalendarIDs =
            try container.decodeIfPresent(Set<String>.self, forKey: .excludedCalendarIDs)
            ?? defaults.excludedCalendarIDs
        updatesWhenMoving =
            try container.decodeIfPresent(Bool.self, forKey: .updatesWhenMoving) ?? defaults.updatesWhenMoving
    }
}

/// What the reminder knows about the occurrence it last planned for.
nonisolated struct CommuteReminderRecord: Codable, Hashable, Sendable {
    let eventKey: String
    let eventTitle: String
    let eventStart: Date
    /// Leave-by time of the plan behind the scheduled notification.
    var leaveBy: Date?
    /// When the leave notification fires (or fired).
    var triggerDate: Date?
    /// The first ride's trip, to notice when the plan switches trips.
    var firstTripID: String?
    /// A "route changed" notification was already sent.
    var didNotifyChange = false
    /// A "no route found" notification was already sent.
    var didNotifyNoRoute = false
}

/// A notification the planner wants scheduled. `fireDate == nil` sends it now.
nonisolated struct CommuteNotificationRequest: Hashable, Sendable {
    let identifier: String
    let title: String
    let body: String
    let fireDate: Date?
    let destination: CommuteDestination?
    let arriveBy: Date?
    let eventKey: String
}

/// Where an event takes place, resolved to a point the router can use.
nonisolated struct CommuteDestination: Codable, Hashable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double

    var locationPoint: LocationPoint {
        LocationPoint(name: name, latitude: latitude, longitude: longitude)
    }
}

/// What the settings screen shows about the latest refresh.
nonisolated enum CommuteReminderStatus: Hashable, Sendable {
    case off
    case needsCalendarAccess
    case needsNotificationAccess
    case needsLocation
    case noUpcomingEvent
    case timetableUnavailable
    case noRoute(eventTitle: String)
    case scheduled(eventTitle: String, leaveBy: Date)
}

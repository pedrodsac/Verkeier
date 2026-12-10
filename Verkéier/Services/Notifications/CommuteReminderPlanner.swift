import Foundation
import MobiliteitKit

/// Chooses which calendar events can get a commute reminder.
nonisolated enum CommuteEventSelector {
    /// Upcoming events that could get a reminder, soonest first. The caller
    /// takes the first one whose place resolves.
    static func candidates(
        _ events: [CalendarEventSnapshot],
        now: Date,
        settings: CommuteReminderSettings,
        suppressedKeys: Set<String>
    ) -> [CalendarEventSnapshot] {
        let horizon = now.addingTimeInterval(TimeInterval(settings.lookAheadHours) * 3_600)
        return
            events
            .filter { event in
                !event.isAllDay
                    && !event.isDeclined
                    && !event.isCancelled
                    && event.start > now
                    && event.start <= horizon
                    && !settings.excludedCalendarIDs.contains(event.calendarID)
                    && !suppressedKeys.contains(event.occurrenceKey)
                    && (event.coordinate != nil
                        || !(event.locationText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .sorted { $0.start < $1.start }
    }
}

/// Decides which notifications a calendar commute reminder needs.
///
/// Pure: it sees the event, the route options and what was planned before, and
/// returns the requests to add and remove. All timing rules live here.
nonisolated enum CommuteReminderPlanner {
    struct Decision: Equatable {
        var add: [CommuteNotificationRequest] = []
        var remove: [String] = []
        var record: CommuteReminderRecord?
    }

    /// How far the leave-by time must move after the reminder went out
    /// before the rider is told again.
    static let changeThreshold: TimeInterval = 5 * 60

    /// Notifications are cleared when there is nothing to remind about.
    static func clear(previous: CommuteReminderRecord?) -> Decision {
        Decision(remove: previous.map { identifiers(for: $0.eventKey) } ?? [], record: nil)
    }

    static func plan(
        event: CalendarEventSnapshot,
        destination: CommuteDestination,
        options: [RouteOption],
        now: Date,
        settings: CommuteReminderSettings,
        previous: CommuteReminderRecord?,
        content: CommuteReminderContent
    ) -> Decision {
        var decision = Decision()
        var record: CommuteReminderRecord
        if let previous, previous.eventKey == event.occurrenceKey {
            record = previous
        } else {
            decision.remove += previous.map { identifiers(for: $0.eventKey) } ?? []
            record = CommuteReminderRecord(
                eventKey: event.occurrenceKey,
                eventTitle: event.displayTitle,
                eventStart: event.start
            )
        }

        let arriveBy = event.start.addingTimeInterval(-TimeInterval(settings.arriveEarlyMinutes) * 60)
        let lead = TimeInterval(settings.leadTimeMinutes) * 60
        let arriving = options.filter { option in
            guard option.feasibility?.isInvalid != true,
                let arrival = option.arrivalTime,
                option.departureTime != nil
            else { return false }
            return arrival <= arriveBy
        }
        let catchable = arriving.filter { ($0.departureTime ?? .distantPast) >= now }

        guard let option = bestOption(in: catchable), let leaveBy = option.departureTime else {
            // Options that left already mean the rider is on the way or late:
            // there is nothing useful to say.
            guard arriving.isEmpty, !record.didNotifyNoRoute else {
                decision.record = record
                return decision
            }
            decision.remove.append(leaveIdentifier(record.eventKey))
            let fireDate = arriveBy.addingTimeInterval(-30 * 60 - lead)
            decision.add.append(
                request(
                    noRouteIdentifier(record.eventKey),
                    title: content.noRouteTitle(event: event),
                    body: content.noRouteBody(arriveBy: arriveBy),
                    fireDate: fireDate > now ? fireDate : nil,
                    destination: destination,
                    arriveBy: arriveBy,
                    eventKey: record.eventKey
                )
            )
            record.didNotifyNoRoute = true
            record.leaveBy = nil
            record.triggerDate = nil
            decision.record = record
            return decision
        }

        let trigger = leaveBy.addingTimeInterval(-lead)
        let body = content.body(for: option, updatedAt: now)
        let alreadyDelivered = record.triggerDate.map { $0 <= now } ?? false

        if !alreadyDelivered {
            decision.remove.append(leaveIdentifier(record.eventKey))
            decision.add.append(
                request(
                    leaveIdentifier(record.eventKey),
                    title: content.leaveTitle(event: event, leaveBy: leaveBy),
                    body: body,
                    fireDate: trigger > now ? trigger : nil,
                    destination: destination,
                    arriveBy: arriveBy,
                    eventKey: record.eventKey
                )
            )
            record.triggerDate = max(trigger, now)
        } else if let previousLeaveBy = record.leaveBy,
            !record.didNotifyChange,
            abs(previousLeaveBy.timeIntervalSince(leaveBy)) >= changeThreshold
        {
            decision.add.append(
                request(
                    changeIdentifier(record.eventKey),
                    title: content.changeTitle(event: event, leaveBy: leaveBy, earlier: leaveBy < previousLeaveBy),
                    body: body,
                    fireDate: nil,
                    destination: destination,
                    arriveBy: arriveBy,
                    eventKey: record.eventKey
                )
            )
            record.didNotifyChange = true
        }

        record.leaveBy = leaveBy
        record.firstTripID = option.transitLegs.first?.tripId
        decision.record = record
        return decision
    }

    /// The latest departure that still arrives in time; fewer changes on a tie.
    static func bestOption(in options: [RouteOption]) -> RouteOption? {
        options.max { lhs, rhs in
            let left = lhs.departureTime ?? .distantPast
            let right = rhs.departureTime ?? .distantPast
            if left != right { return left < right }
            return lhs.transferCount > rhs.transferCount
        }
    }

    static func identifiers(for eventKey: String) -> [String] {
        [leaveIdentifier(eventKey), changeIdentifier(eventKey), noRouteIdentifier(eventKey)]
    }

    static let identifierPrefix = "commute-reminder."

    static func leaveIdentifier(_ key: String) -> String { "\(identifierPrefix)leave.\(key)" }
    static func changeIdentifier(_ key: String) -> String { "\(identifierPrefix)change.\(key)" }
    static func noRouteIdentifier(_ key: String) -> String { "\(identifierPrefix)noroute.\(key)" }

    private static func request(
        _ identifier: String,
        title: String,
        body: String,
        fireDate: Date?,
        destination: CommuteDestination,
        arriveBy: Date,
        eventKey: String
    ) -> CommuteNotificationRequest {
        CommuteNotificationRequest(
            identifier: identifier,
            title: title,
            body: body,
            fireDate: fireDate,
            destination: destination,
            arriveBy: arriveBy,
            eventKey: eventKey
        )
    }
}

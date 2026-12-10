import Foundation
import Testing

@testable import Verkeier

@Suite("Commute reminder planner")
struct CommuteReminderPlannerTests {
    private let event = CommuteFixtures.event()  // starts 09:00, arrive by 08:55
    private var key: String { event.occurrenceKey }

    private func plan(
        _ options: [RouteOption],
        previous: CommuteReminderRecord? = nil,
        event: CalendarEventSnapshot? = nil
    ) -> CommuteReminderPlanner.Decision {
        CommuteReminderPlanner.plan(
            event: event ?? self.event,
            destination: CommuteFixtures.destination,
            options: options,
            now: CommuteFixtures.now,
            settings: CommuteFixtures.settings(),
            previous: previous,
            content: CommuteFixtures.content
        )
    }

    @Test func schedulesTheLatestOptionThatArrivesInTime() {
        let decision = plan([
            CommuteFixtures.option("early", leave: 10, arrive: 40),
            CommuteFixtures.option("latest", leave: 20, arrive: 50),
            CommuteFixtures.option("late", leave: 30, arrive: 58),
        ])

        let leave = try! #require(decision.add.first)
        #expect(decision.add.count == 1)
        #expect(leave.identifier == CommuteReminderPlanner.leaveIdentifier(key))
        #expect(leave.fireDate == CommuteFixtures.minutes(10))
        #expect(leave.title == "Leave by 08:20 for Dentist")
        #expect(leave.arriveBy == CommuteFixtures.minutes(55))
        #expect(decision.record?.leaveBy == CommuteFixtures.minutes(20))
        #expect(decision.record?.firstTripID == "latest-trip")
    }

    @Test func sendsNowWhenTheReminderTimeHasPassed() {
        let decision = plan([CommuteFixtures.option("soon", leave: 5, arrive: 45)])

        #expect(decision.add.first?.fireDate == nil)
        #expect(decision.record?.triggerDate == CommuteFixtures.now)
    }

    @Test func reportsNoRouteOnce() {
        let tooLate = [CommuteFixtures.option("late", leave: 30, arrive: 58)]
        let first = plan(tooLate)

        let noRoute = try! #require(first.add.first)
        #expect(noRoute.identifier == CommuteReminderPlanner.noRouteIdentifier(key))
        // 30 minutes plus the lead time before the arrive-by time.
        #expect(noRoute.fireDate == CommuteFixtures.minutes(15))
        #expect(noRoute.title == "No public transport route to Dentist")
        #expect(first.remove.contains(CommuteReminderPlanner.leaveIdentifier(key)))

        let second = plan(tooLate, previous: first.record)
        #expect(second.add.isEmpty)
    }

    @Test func saysNothingWhenEveryUsefulOptionHasLeft() {
        let decision = plan([CommuteFixtures.option("gone", leave: -5, arrive: 40)])

        #expect(decision.add.isEmpty)
        #expect(decision.record?.didNotifyNoRoute == false)
    }

    @Test func refreshBeforeDeliveryReplacesTheReminder() {
        let first = plan([CommuteFixtures.option("a", leave: 20, arrive: 50)])
        let second = plan([CommuteFixtures.option("b", leave: 17, arrive: 47)], previous: first.record)

        #expect(second.remove == [CommuteReminderPlanner.leaveIdentifier(key)])
        #expect(second.add.first?.identifier == CommuteReminderPlanner.leaveIdentifier(key))
        #expect(second.add.first?.fireDate == CommuteFixtures.minutes(7))
    }

    @Test func toldOnceWhenTheLeaveTimeMovesEarlierAfterDelivery() {
        var delivered = CommuteReminderRecord(eventKey: key, eventTitle: "Dentist", eventStart: event.start)
        delivered.leaveBy = CommuteFixtures.minutes(9)
        delivered.triggerDate = CommuteFixtures.minutes(-1)
        let earlier = [CommuteFixtures.option("earlier", leave: 2, arrive: 45)]

        let first = plan(earlier, previous: delivered)
        let change = try! #require(first.add.first)
        #expect(first.add.count == 1)
        #expect(change.identifier == CommuteReminderPlanner.changeIdentifier(key))
        #expect(change.fireDate == nil)
        #expect(change.title == "Leave earlier, by 08:02, for Dentist")

        var movedAgain = try! #require(first.record)
        movedAgain.leaveBy = CommuteFixtures.minutes(20)
        #expect(plan(earlier, previous: movedAgain).add.isEmpty)
    }

    @Test func smallShiftsAfterDeliveryStayQuiet() {
        var delivered = CommuteReminderRecord(eventKey: key, eventTitle: "Dentist", eventStart: event.start)
        delivered.leaveBy = CommuteFixtures.minutes(9)
        delivered.triggerDate = CommuteFixtures.minutes(-1)

        let decision = plan([CommuteFixtures.option("close", leave: 6, arrive: 45)], previous: delivered)
        #expect(decision.add.isEmpty)
        #expect(decision.record?.leaveBy == CommuteFixtures.minutes(6))
    }

    @Test func anotherEventRemovesTheOldNotifications() {
        let old = CommuteReminderRecord(eventKey: "old-key", eventTitle: "Old", eventStart: CommuteFixtures.minutes(30))
        let decision = plan([CommuteFixtures.option("a", leave: 20, arrive: 50)], previous: old)

        #expect(Set(CommuteReminderPlanner.identifiers(for: "old-key")).isSubset(of: Set(decision.remove)))
        #expect(decision.record?.eventKey == key)
    }

    @Test func clearingRemovesEveryNotificationOfTheRecord() {
        let record = CommuteReminderRecord(eventKey: key, eventTitle: "Dentist", eventStart: event.start)
        let decision = CommuteReminderPlanner.clear(previous: record)
        #expect(decision.remove == CommuteReminderPlanner.identifiers(for: key))
        #expect(decision.record == nil)
    }
}

@Suite("Commute event selection")
struct CommuteEventSelectorTests {
    private func select(
        _ events: [CalendarEventSnapshot],
        settings: CommuteReminderSettings = CommuteFixtures.settings(),
        suppressed: Set<String> = []
    ) -> [String] {
        CommuteEventSelector.candidates(
            events,
            now: CommuteFixtures.now,
            settings: settings,
            suppressedKeys: suppressed
        ).map(\.id)
    }

    @Test func keepsTimedEventsWithAPlaceInTheWindowSoonestFirst() {
        let ids = select([
            CommuteFixtures.event(id: "later", startsIn: 180),
            CommuteFixtures.event(id: "sooner", startsIn: 45),
        ])
        #expect(ids == ["sooner", "later"])
    }

    @Test func skipsEventsThatNeedNoTrip() {
        let ids = select([
            CommuteFixtures.event(id: "all-day", isAllDay: true),
            CommuteFixtures.event(id: "declined", isDeclined: true),
            CommuteFixtures.event(id: "cancelled", isCancelled: true),
            CommuteFixtures.event(id: "no-place", locationText: "  "),
            CommuteFixtures.event(id: "started", startsIn: -10),
            CommuteFixtures.event(id: "too-far-ahead", startsIn: 5 * 60),
            CommuteFixtures.event(id: "kept"),
        ])
        #expect(ids == ["kept"])
    }

    @Test func keepsAnEventWithOnlyACoordinate() {
        let ids = select([
            CommuteFixtures.event(
                id: "pinned",
                locationText: nil,
                coordinate: CommuteFixtures.destination.locationPoint
            )
        ])
        #expect(ids == ["pinned"])
    }

    @Test func respectsExcludedCalendarsAndSkippedEvents() {
        let skipped = CommuteFixtures.event(id: "skipped")
        let ids = select(
            [skipped, CommuteFixtures.event(id: "work", calendarID: "work"), CommuteFixtures.event(id: "kept")],
            settings: CommuteFixtures.settings(excluded: ["work"]),
            suppressed: [skipped.occurrenceKey]
        )
        #expect(ids == ["kept"])
    }

    @Test func aMovedEventGetsANewKey() {
        let original = CommuteFixtures.event(startsIn: 60)
        let moved = CommuteFixtures.event(startsIn: 90)
        #expect(original.occurrenceKey != moved.occurrenceKey)
    }
}

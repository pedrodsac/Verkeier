import CoreLocation
import Foundation
import Testing

@testable import Verkeier

@Suite("Commute background refresh schedule")
struct CommuteBackgroundScheduleTests {
    private let now = CommuteFixtures.now

    private func record(trigger: Date?) -> CommuteReminderRecord {
        CommuteReminderRecord(
            eventKey: "dentist",
            eventTitle: "Dentist",
            eventStart: CommuteFixtures.minutes(120),
            leaveBy: trigger?.addingTimeInterval(600),
            triggerDate: trigger,
            firstTripID: nil
        )
    }

    @Test func refreshesTwentyMinutesBeforeTheReminder() {
        let trigger = CommuteFixtures.minutes(90)
        #expect(
            CommuteBackgroundSchedule.nextRefresh(record: record(trigger: trigger), now: now)
                == CommuteFixtures.minutes(70)
        )
    }

    @Test func aReminderDueSoonGetsOneMoreRefreshFirst() {
        let trigger = CommuteFixtures.minutes(15)
        #expect(
            CommuteBackgroundSchedule.nextRefresh(record: record(trigger: trigger), now: now)
                == CommuteFixtures.minutes(5)
        )
    }

    @Test func withNothingAheadItLooksForEventsHourly() {
        let hourly = CommuteFixtures.minutes(60)
        #expect(CommuteBackgroundSchedule.nextRefresh(record: nil, now: now) == hourly)
        // A no-route record has no trigger.
        #expect(CommuteBackgroundSchedule.nextRefresh(record: record(trigger: nil), now: now) == hourly)
        // Too late to refresh before the reminder fires.
        #expect(
            CommuteBackgroundSchedule.nextRefresh(record: record(trigger: CommuteFixtures.minutes(3)), now: now)
                == hourly
        )
    }
}

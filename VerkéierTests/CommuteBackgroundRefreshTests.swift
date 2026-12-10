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

@Suite("Commute location wake policy")
struct CommuteLocationWakePolicyTests {
    private func record(leaveBy: Date?) -> CommuteReminderRecord {
        CommuteReminderRecord(
            eventKey: "dentist",
            eventTitle: "Dentist",
            eventStart: CommuteFixtures.minutes(120),
            leaveBy: leaveBy,
            triggerDate: leaveBy?.addingTimeInterval(-600),
            firstTripID: nil
        )
    }

    private func settings(enabled: Bool = true, moving: Bool = true) -> CommuteReminderSettings {
        var settings = CommuteFixtures.settings()
        settings.isEnabled = enabled
        settings.updatesWhenMoving = moving
        return settings
    }

    @Test func wakesOnlyWhileTheLeaveTimeIsAhead() {
        let now = CommuteFixtures.now
        let ahead = record(leaveBy: CommuteFixtures.minutes(30))
        let passed = record(leaveBy: CommuteFixtures.minutes(-1))

        #expect(CommuteLocationWakePolicy.shouldMonitor(settings: settings(), record: ahead, now: now))
        #expect(!CommuteLocationWakePolicy.shouldMonitor(settings: settings(), record: passed, now: now))
        #expect(!CommuteLocationWakePolicy.shouldMonitor(settings: settings(), record: nil, now: now))
        // A no-route record has no leave time.
        #expect(!CommuteLocationWakePolicy.shouldMonitor(settings: settings(), record: record(leaveBy: nil), now: now))
    }

    @Test func needsTheOptInAndRemindersOn() {
        let ahead = record(leaveBy: CommuteFixtures.minutes(30))
        let now = CommuteFixtures.now

        #expect(!CommuteLocationWakePolicy.shouldMonitor(settings: settings(moving: false), record: ahead, now: now))
        #expect(!CommuteLocationWakePolicy.shouldMonitor(settings: settings(enabled: false), record: ahead, now: now))
    }

    @Test func settingsSavedBeforeTheOptInStillLoad() throws {
        let saved = Data(
            #"{"isEnabled":true,"leadTimeMinutes":15,"arriveEarlyMinutes":5,"lookAheadHours":4,"excludedCalendarIDs":["work"]}"#
                .utf8
        )

        let settings = try JSONDecoder().decode(CommuteReminderSettings.self, from: saved)

        #expect(settings.isEnabled)
        #expect(settings.leadTimeMinutes == 15)
        #expect(settings.excludedCalendarIDs == ["work"])
        #expect(!settings.updatesWhenMoving)
    }
}

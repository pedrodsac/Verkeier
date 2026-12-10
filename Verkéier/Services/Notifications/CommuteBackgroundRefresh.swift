import BackgroundTasks
import Foundation
import OSLog

/// Asks iOS to wake the app so the commute reminder can be replanned.
///
/// Phase 2 of `docs/CALENDAR_COMMUTE_REMINDERS.md`. iOS decides when the
/// task really runs, so the reminder must still be correct if it never does.
protocol CommuteRefreshScheduling {
    /// Replaces any pending request with one that begins no earlier than `date`.
    func schedule(earliestBegin date: Date)
    func cancel()
}

/// Production scheduler backed by `BGTaskScheduler`.
struct BackgroundTaskCommuteRefreshScheduler: CommuteRefreshScheduling {
    /// Listed in `BGTaskSchedulerPermittedIdentifiers` in Info.plist.
    static let identifier = "dev.pedrocordeiro.Verkeier.commuteRefresh"

    private static let logger = Logger(subsystem: "dev.pedrocordeiro.Verkeier", category: "CommuteReminder")

    func schedule(earliestBegin date: Date) {
        let request = BGAppRefreshTaskRequest(identifier: Self.identifier)
        request.earliestBeginDate = date
        do {
            try BGTaskScheduler.shared.submit(request)
            Self.logger.debug("Commute refresh requested from \(date, privacy: .public)")
        } catch {
            // The simulator, and devices with Background App Refresh off,
            // refuse requests. Reminders then refresh only in the foreground.
            Self.logger.notice("Commute refresh not scheduled: \(error.localizedDescription, privacy: .public)")
        }
    }

    func cancel() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.identifier)
    }
}

/// For previews and tests: never wakes the app.
nonisolated struct UnavailableCommuteRefreshScheduler: CommuteRefreshScheduling {
    func schedule(earliestBegin date: Date) {}
    func cancel() {}
}

/// When to ask for the next background refresh.
nonisolated enum CommuteBackgroundSchedule {
    /// How long before the reminder fires a refresh is most useful: late enough
    /// for live delays to be known, early enough to move the reminder.
    static let leadBeforeReminder: TimeInterval = 20 * 60
    /// The shortest wait worth asking for.
    static let minimumWait: TimeInterval = 5 * 60
    /// How often to look for a new event when nothing is planned.
    static let idleInterval: TimeInterval = 60 * 60

    static func nextRefresh(record: CommuteReminderRecord?, now: Date) -> Date {
        let soonest = now.addingTimeInterval(minimumWait)
        guard let trigger = record?.triggerDate, trigger > soonest else {
            return now.addingTimeInterval(idleInterval)
        }
        return max(trigger.addingTimeInterval(-leadBeforeReminder), soonest)
    }
}

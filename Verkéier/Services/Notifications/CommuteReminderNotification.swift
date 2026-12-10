import Foundation
import UserNotifications

/// Builds commute reminder notifications and reads them back when tapped.
nonisolated enum CommuteReminderNotification {
    static let categoryIdentifier = "commute-reminder"
    static let notGoingActionIdentifier = "commute-reminder.not-going"

    static var category: UNNotificationCategory {
        UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [
                UNNotificationAction(identifier: notGoingActionIdentifier, title: "Not Going", options: [])
            ],
            intentIdentifiers: [],
            options: []
        )
    }

    static func request(for request: CommuteNotificationRequest) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        content.categoryIdentifier = categoryIdentifier
        content.threadIdentifier = request.eventKey
        content.interruptionLevel = .timeSensitive
        content.userInfo = userInfo(for: request)

        let trigger = request.fireDate.map {
            UNTimeIntervalNotificationTrigger(timeInterval: max(1, $0.timeIntervalSinceNow), repeats: false)
        }
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: trigger)
    }

    /// What a tapped reminder opens: the planner, arriving in time.
    static func handoff(from userInfo: [AnyHashable: Any]) -> TransitIntentHandoff? {
        guard let name = userInfo[Keys.name] as? String,
            let latitude = userInfo[Keys.latitude] as? Double,
            let longitude = userInfo[Keys.longitude] as? Double,
            let arriveBy = userInfo[Keys.arriveBy] as? Double
        else { return nil }
        return .planRouteArrivingBy(
            name: name,
            latitude: latitude,
            longitude: longitude,
            arriveBy: Date(timeIntervalSince1970: arriveBy)
        )
    }

    static func eventKey(from userInfo: [AnyHashable: Any]) -> String? {
        userInfo[Keys.eventKey] as? String
    }

    static func userInfo(for request: CommuteNotificationRequest) -> [String: Any] {
        var info: [String: Any] = [Keys.eventKey: request.eventKey]
        if let destination = request.destination {
            info[Keys.name] = destination.name
            info[Keys.latitude] = destination.latitude
            info[Keys.longitude] = destination.longitude
        }
        if let arriveBy = request.arriveBy {
            info[Keys.arriveBy] = arriveBy.timeIntervalSince1970
        }
        return info
    }

    private enum Keys {
        static let eventKey = "commuteEventKey"
        static let name = "commuteDestinationName"
        static let latitude = "commuteDestinationLatitude"
        static let longitude = "commuteDestinationLongitude"
        static let arriveBy = "commuteArriveBy"
    }
}

/// Receives taps on Verkéier's notifications.
///
/// Only commute reminders are handled. Other notifications keep the
/// behaviour they had before a delegate existed: not shown in the foreground.
final class AppNotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AppNotificationResponder()

    func register(center: UNUserNotificationCenter = .current()) {
        center.delegate = self
        center.setNotificationCategories([CommuteReminderNotification.category])
    }

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        notification.request.content.categoryIdentifier == CommuteReminderNotification.categoryIdentifier
            ? [.banner, .list, .sound]
            : []
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let content = response.notification.request.content
        guard content.categoryIdentifier == CommuteReminderNotification.categoryIdentifier else { return }
        let userInfo = content.userInfo

        switch response.actionIdentifier {
        case CommuteReminderNotification.notGoingActionIdentifier:
            guard let eventKey = CommuteReminderNotification.eventKey(from: userInfo) else { return }
            CommuteReminderStore.shared.suppress(eventKey: eventKey)
            center.removePendingNotificationRequests(
                withIdentifiers: CommuteReminderPlanner.identifiers(for: eventKey)
            )
        case UNNotificationDefaultActionIdentifier:
            guard let handoff = CommuteReminderNotification.handoff(from: userInfo) else { return }
            await MainActor.run { TransitIntentHandoff.save(handoff) }
        default:
            break
        }
    }
}

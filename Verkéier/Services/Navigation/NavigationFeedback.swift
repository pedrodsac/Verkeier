import AudioToolbox
import UIKit
import UserNotifications

/// A vibration and a short sound that follows the ringer switch.
final class NavigationFeedback: NavigationFeedbackPlaying {
    private static let notificationID = "navigation"
    private let haptics = UINotificationFeedbackGenerator()

    func play(_ kind: NavigationAlert.Kind) {
        haptics.notificationOccurred(kind == .problems ? .warning : .success)
        // The two short system tones used for "new" and "attention".
        AudioServicesPlaySystemSound(kind == .problems ? 1_073 : 1_057)
    }

    func notify(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        // Does nothing unless the rider allowed notifications for reminders.
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil)
        )
    }
}

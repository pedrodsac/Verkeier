import AppIntents

/// The shortcuts that work as soon as the app is installed. The system allows
/// ten, and every phrase must contain the app's name.
///
/// Riders learn these phrases: add phrases, never remove them. Translations are
/// in `AppShortcuts.xcstrings`.
struct VerkéierShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .blue

    /// Phrases can name favourite stops and commutes. Call when those change.
    static func savedNamesDidChange() {
        updateAppShortcutParameters()
    }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetNextDeparturesIntent(),
            phrases: [
                "Get next departures with \(.applicationName)",
                "Next departures from \(\.$stop) with \(.applicationName)",
                "When is the next departure from \(\.$stop) in \(.applicationName)",
                "When is my next bus in \(.applicationName)",
            ],
            shortTitle: "Departures",
            systemImageName: "clock.fill"
        )
        AppShortcut(
            intent: TrackNextDepartureIntent(),
            phrases: [
                "Track the next departure with \(.applicationName)",
                "Start departure tracking in \(.applicationName)",
                "Track the next departure from \(\.$stop) with \(.applicationName)",
            ],
            shortTitle: "Track Departure",
            systemImageName: "livephoto"
        )
        AppShortcut(
            intent: OpenStopIntent(),
            phrases: [
                "Open a favourite stop in \(.applicationName)",
                "Show my favourite stop in \(.applicationName)",
                "Open \(\.$target) in \(.applicationName)",
            ],
            shortTitle: "Open Stop",
            systemImageName: "star.fill"
        )
        AppShortcut(
            intent: GetDirectionsToStopIntent(),
            phrases: [
                "Get directions with \(.applicationName)",
                "Get directions to \(\.$stop) with \(.applicationName)",
                "Take me to \(\.$stop) with \(.applicationName)",
            ],
            shortTitle: "Directions",
            systemImageName: "arrow.turn.up.right"
        )
        AppShortcut(
            intent: PlanRouteIntent(),
            phrases: [
                "Plan a route with \(.applicationName)"
            ],
            shortTitle: "Plan Route",
            systemImageName: "arrow.triangle.turn.up.right.diamond"
        )
        AppShortcut(
            intent: PlanCommuteIntent(),
            phrases: [
                "Plan my commute with \(.applicationName)",
                "Plan \(\.$commute) with \(.applicationName)",
            ],
            shortTitle: "Commute",
            systemImageName: "briefcase.fill"
        )
        AppShortcut(
            intent: ShowNearbyStopsIntent(),
            phrases: [
                "Show nearby stops in \(.applicationName)",
                "Open nearby stops in \(.applicationName)",
            ],
            shortTitle: "Nearby Stops",
            systemImageName: "location.fill"
        )
        AppShortcut(
            intent: GetServiceAlertsIntent(),
            phrases: [
                "Get service alerts from \(.applicationName)",
                "Are there any disruptions in \(.applicationName)",
            ],
            shortTitle: "Service Alerts",
            systemImageName: "exclamationmark.triangle.fill"
        )
        AppShortcut(
            intent: StopTrackingDepartureIntent(),
            phrases: [
                "Stop tracking with \(.applicationName)",
                "Stop departure tracking in \(.applicationName)",
            ],
            shortTitle: "Stop Tracking",
            systemImageName: "stop.fill"
        )
        AppShortcut(
            intent: EndRouteIntent(),
            phrases: [
                "End my route in \(.applicationName)"
            ],
            shortTitle: "End Route",
            systemImageName: "flag.checkered"
        )
    }
}

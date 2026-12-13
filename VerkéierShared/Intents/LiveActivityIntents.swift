import ActivityKit
import AppIntents

/// What the app does for the Live Activity intents.
///
/// The widget extension compiles these intents for its buttons and controls,
/// but the system performs them in the app, which sets these at launch.
@MainActor
enum LiveActivityIntentActions {
    /// Starts tracking the next departure from the stop with this identifier.
    static var trackNextDeparture: ((_ stopID: String) async throws -> Void)?
    static var stopTracking: (() async -> Void)?
    static var endRoute: (() async -> Void)?
}

/// Starts a Live Activity for a stop's next departure without opening the app,
/// from a control or a Siri snippet.
struct TrackNextDepartureControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Track Next Departure"
    static let isDiscoverable = false

    @Parameter(title: "Stop ID")
    var stopID: String

    init() {}

    init(stopID: String) {
        self.stopID = stopID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await LiveActivityIntentActions.trackNextDeparture?(stopID)
        return .result()
    }
}

/// Stops tracking a departure, from its Live Activity, Siri or Shortcuts.
struct StopTrackingDepartureIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Tracking Departure"
    static let description = IntentDescription("Stops tracking a departure and removes its Live Activity.")

    @MainActor
    func perform() async throws -> some IntentResult {
        if let stopTracking = LiveActivityIntentActions.stopTracking {
            await stopTracking()
        } else {
            for activity in Activity<DepartureActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        return .result()
    }
}

/// Ends the route the rider started, from its Live Activity, Siri or Shortcuts.
struct EndRouteIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "End Route"
    static let description = IntentDescription("Ends the route you started and removes its Live Activity.")

    @MainActor
    func perform() async throws -> some IntentResult {
        if let endRoute = LiveActivityIntentActions.endRoute {
            await endRoute()
        } else {
            for activity in Activity<RouteActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        return .result()
    }
}

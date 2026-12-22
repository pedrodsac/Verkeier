#if DEBUG && os(iOS)
import AppIntents

/// What the app does for the buttons of the field test's Live Activity. The
/// widget extension compiles the intents, but the system performs them in the app.
@MainActor
enum NavigationTestIntentActions {
    static var mark: (() async -> Void)?
    static var alertSoon: (() async -> Void)?
}

// The titles name a table without a String Catalog, so this debug-only text is
// not added to the strings that need translating.

/// Notes a moment such as "boarded", and shows whether a button works while locked.
struct MarkNavigationTestIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("Mark", table: "NavigationTest")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await NavigationTestIntentActions.mark?()
        return .result()
    }
}

/// Alerts shortly after, so there is time to lower the wrist or lock the phone.
struct AlertNavigationTestIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("Alert soon", table: "NavigationTest")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await NavigationTestIntentActions.alertSoon?()
        return .result()
    }
}
#endif

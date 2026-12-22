#if os(iOS)
import AppIntents
import Foundation

/// What the app does for the buttons of the navigation Live Activity. The
/// widget extension compiles the intents, but they are performed in the app,
/// which sets this at launch.
@MainActor
enum NavigationIntentActions {
    static var takeAlternative: ((_ id: String) async -> Void)?
    static var keepRoute: ((_ problemID: String) async -> Void)?
}

/// Follows the other route that was offered.
struct TakeNavigationAlternativeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = .init("Take the other route", table: "Navigation")
    static let isDiscoverable = false

    @Parameter(title: LocalizedStringResource("Route", table: "Navigation"))
    var alternativeID: String

    init() {}

    init(alternativeID: String) {
        self.alternativeID = alternativeID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await NavigationIntentActions.takeAlternative?(alternativeID)
        return .result()
    }
}

/// Goes on with the route although it has a problem.
struct KeepNavigationRouteIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = .init("Keep my route", table: "Navigation")
    static let isDiscoverable = false

    @Parameter(title: LocalizedStringResource("Problems", table: "Navigation"))
    var problemID: String

    init() {}

    init(problemID: String) {
        self.problemID = problemID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await NavigationIntentActions.keepRoute?(problemID)
        return .result()
    }
}
#endif

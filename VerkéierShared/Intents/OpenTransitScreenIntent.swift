import AppIntents

/// A main screen of the app that controls, shortcuts and Siri can open.
///
/// Saved shortcuts and handoffs store the raw values: add cases, never rename them.
nonisolated enum TransitScreen: String, AppEnum, Codable, CaseIterable, Sendable {
    case nearby
    case search
    case plan
    case alerts

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Screen")

    static let caseDisplayRepresentations: [TransitScreen: DisplayRepresentation] = [
        .nearby: DisplayRepresentation(title: "Nearby Stops", image: .init(systemName: "location.fill")),
        .search: DisplayRepresentation(title: "Search", image: .init(systemName: "magnifyingglass")),
        .plan: DisplayRepresentation(
            title: "Plan Route",
            image: .init(systemName: "arrow.triangle.turn.up.right.diamond.fill")
        ),
        .alerts: DisplayRepresentation(
            title: "Service Alerts",
            image: .init(systemName: "exclamationmark.triangle.fill")
        ),
    ]
}

/// Opens one of the app's main screens, from Control Center, Shortcuts or Siri.
///
/// Lives in both targets: the widget extension builds the controls with it and
/// the app performs it.
struct OpenTransitScreenIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Screen"
    static let description = IntentDescription("Opens a screen in Verkéier.")

    @Parameter(title: "Screen")
    var target: TransitScreen

    init() {}

    init(target: TransitScreen) {
        self.target = target
    }

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.openScreen(target))
        return .result()
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }
}

import AppIntents

/// Lets Siri search the app in the rider's own words, with no set phrase.
/// Shortcuts shows ``SearchStopsIntent`` instead, which also runs on iOS 26.
@available(iOS 27.0, *)
@AppIntent(schema: .system.searchInApp)
struct SearchInAppIntent: ShowInAppSearchResultsIntent {
    static let isAssistantOnly = true
    static let searchScopes: [StringSearchScope] = [.general]

    var criteria: StringSearchCriteria

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.search(query: criteria.term))
        return .result()
    }
}

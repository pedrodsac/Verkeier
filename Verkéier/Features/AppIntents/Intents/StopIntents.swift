import AppIntents

/// Opens a stop's departures. Spotlight runs it when a stop is tapped there.
struct OpenStopIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Stop"
    static let description = IntentDescription("Opens a stop's departures in Verkéier.", categoryName: "Departures")

    @Parameter(title: "Stop", requestValueDialog: "Which stop?")
    var target: FavouriteStopEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }

    init() {}

    init(target: FavouriteStopEntity) {
        self.target = target
    }

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.openFavouriteStop(stopId: target.id))
        return .result()
    }
}

/// Replaced by ``OpenStopIntent``. Kept for shortcuts saved with it.
struct OpenFavouriteStopIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Favourite Stop"
    static let isDiscoverable = false
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    // Before iOS 26.
    static let openAppWhenRun = true

    @Parameter(title: "Stop")
    var stop: FavouriteStopEntity

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.openFavouriteStop(stopId: stop.id))
        return .result()
    }
}

struct ShowNearbyStopsIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Nearby Stops"
    static let description = IntentDescription("Shows the stops around you in Verkéier.", categoryName: "Departures")
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    // Before iOS 26.
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.showNearbyStops)
        return .result()
    }
}

/// Opens the app's search with the text filled in.
@available(iOS 17.2, *)
struct SearchStopsIntent: ShowInAppSearchResultsIntent {
    static let title: LocalizedStringResource = "Search Stops and Places"
    static let description = IntentDescription("Searches Verkéier for a stop or place.", categoryName: "Departures")
    static let searchScopes: [StringSearchScope] = [.general]

    @Parameter(title: "Search")
    var criteria: StringSearchCriteria

    static var parameterSummary: some ParameterSummary {
        Summary("Search for \(\.$criteria)")
    }

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.search(query: criteria.term))
        return .result()
    }
}

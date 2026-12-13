import AppIntents

/// A favourite stop, as chosen when configuring a widget or control. It reads
/// the favourites the app mirrors to the App Group.
struct WidgetFavouriteStopEntity: AppEntity, Identifiable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Favourite Stop")
    static let defaultQuery = WidgetFavouriteStopEntityQuery()

    let id: String
    let name: String
    let locality: String?
    var isTramStop = false

    var displayName: String {
        name.stationDisplayName(hidingLocality: isTramStop)
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(displayName)",
            subtitle: (isTramStop ? nil : locality).map { "\($0)" }
        )
    }
}

struct WidgetFavouriteStopEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetFavouriteStopEntity] {
        Self.favourites.filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WidgetFavouriteStopEntity] {
        Self.favourites
    }

    func defaultResult() async -> WidgetFavouriteStopEntity? {
        Self.favourites.first
    }

    static var favourites: [WidgetFavouriteStopEntity] {
        SharedTransitDataStore.favouriteStops().map {
            WidgetFavouriteStopEntity(id: $0.id, name: $0.name, locality: $0.locality, isTramStop: $0.isTramStop == true)
        }
    }
}

/// Opens a favourite's departures from Control Center. Shortcuts and Siri use
/// the app's own open intent, which takes any stop.
struct OpenFavouriteDeparturesControlIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Departures"
    static let isDiscoverable = false

    @Parameter(title: "Stop")
    var target: WidgetFavouriteStopEntity

    init() {}

    init(target: WidgetFavouriteStopEntity) {
        self.target = target
    }

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.openFavouriteStop(stopId: target.id))
        return .result()
    }
}

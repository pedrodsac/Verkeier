import AppIntents
import WidgetKit

/// A favourite stop a complication can follow.
struct ComplicationStopEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Stop")
    static let defaultQuery = ComplicationStopQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(_ stop: WatchStop) {
        id = stop.id
        name = stop.displayName
    }
}

/// The favourites iPhone sent to the watch.
struct ComplicationStopQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ComplicationStopEntity] {
        WatchComplicationStore.favourites()
            .filter { identifiers.contains($0.id) }
            .map(ComplicationStopEntity.init)
    }

    func suggestedEntities() async throws -> [ComplicationStopEntity] {
        WatchComplicationStore.favourites().map(ComplicationStopEntity.init)
    }
}

/// Which stop a next-departure complication shows. Without a choice it shows
/// the first favourite.
struct NextDepartureIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Next Departure"
    static let description = IntentDescription("The next departures from a favourite stop.")

    @Parameter(title: "Stop")
    var stop: ComplicationStopEntity?

    init() {}

    init(stop: ComplicationStopEntity?) {
        self.stop = stop
    }
}

import AppIntents
import CoreSpotlight
import CoreTransferable
import Foundation
import WidgetKit

/// A stop Siri and Shortcuts can name: a favourite, a recent stop, or any stop
/// found by search.
///
/// It began as favourites only. Saved shortcuts refer to the type by name, so
/// the name stays.
struct FavouriteStopEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Stop",
        numericFormat: "\(placeholder: .int) stops"
    )
    static let defaultQuery = FavouriteStopEntityQuery()

    let id: String

    @Property(title: "Name")
    var name: String

    @Property(title: "Town")
    var locality: String?

    /// The stop's own name, when the rider calls it something else.
    let stopName: String?
    let symbolName: String
    let latitude: Double
    let longitude: Double

    init(_ intentStop: IntentStop) {
        let stop = intentStop.stop
        id = stop.id
        stopName = intentStop.label == nil ? nil : stop.displayName
        symbolName =
            if stop.modes.contains(.train) {
                "train.side.front.car"
            } else if stop.modes.contains(.tram) {
                "tram.fill"
            } else {
                "bus.fill"
            }
        latitude = stop.location.latitude
        longitude = stop.location.longitude
        name = intentStop.label ?? stop.displayName
        locality = stop.displaySubtitle
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: (stopName ?? locality).map { "\($0)" },
            image: .init(systemName: symbolName),
            synonyms: stopName.map { ["\($0)"] } ?? []
        )
    }

}

@available(iOS 18.0, *)
extension FavouriteStopEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.displayName = name
        attributes.contentDescription = [stopName, locality].compactMap(\.self).joined(separator: " · ")
        attributes.keywords = [name, stopName, locality].compactMap(\.self)
        attributes.latitude = latitude as NSNumber
        attributes.longitude = longitude as NSNumber
        return attributes
    }
}

extension FavouriteStopEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { entity in
            [entity.stopName ?? entity.name, entity.locality].compactMap(\.self).joined(separator: ", ")
        }
    }
}

struct FavouriteStopEntityQuery: EntityStringQuery {
    @Dependency private var service: TransitIntentService

    func entities(for identifiers: [FavouriteStopEntity.ID]) async throws -> [FavouriteStopEntity] {
        await service.stops(withIDs: identifiers).map(FavouriteStopEntity.init)
    }

    func entities(matching string: String) async throws -> [FavouriteStopEntity] {
        await service.stops(matching: string).map(FavouriteStopEntity.init)
    }

    func suggestedEntities() async throws -> [FavouriteStopEntity] {
        await service.suggestedStops().map(FavouriteStopEntity.init)
    }

    /// The only favourite. With several, the rider is asked.
    func defaultResult() async -> FavouriteStopEntity? {
        let favourites = await service.favourites()
        return favourites.count == 1 ? favourites.first.map(FavouriteStopEntity.init) : nil
    }
}

/// Mirrors the favourites to the App Group for widgets and controls.
nonisolated enum FavouriteStopEntityStore {
    static func save(favourites: [PersistedFavouriteStop]) {
        let entities = favourites.map { favourite in
            var shared = SharedFavouriteStop(
                id: favourite.stopId,
                name: favourite.name,
                locality: favourite.locality,
                platformIds: favourite.stop.platformIds,
                boardFilterData: favourite.boardFilterData
            )
            shared.isTramStop = favourite.stop.modes.contains(.tram)
            shared.liveStationID = favourite.stop.liveStationID
            return shared
        }
        SharedTransitDataStore.saveFavouriteStops(entities)
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
    }
}

import Foundation
import WidgetKit

/// What the watch app leaves for its complications: the favourites iPhone
/// sent and their latest departure boards, in the watch's app group. The
/// complication fetches live times itself and falls back to these boards.
nonisolated enum WatchComplicationStore {
    /// The kind of the next-departure complication.
    static let nextDepartureKind = "NextDepartureComplication"

    static func favourites() -> [WatchStop] {
        SharedTransitDataStore.favouriteStops().map(WatchStop.init(favourite:))
    }

    /// Stores the favourites and refreshes the complications when they changed.
    static func saveFavourites(_ favourites: [SharedFavouriteStop]) {
        let stored = SharedTransitDataStore.favouriteStops()
        guard favourites != stored else { return }
        SharedTransitDataStore.saveFavouriteStops(favourites)
        let kept = Set(favourites.map(\.id))
        for removed in stored.map(\.id) where !kept.contains(removed) {
            SharedTransitDataStore.removeFavouriteDepartureBoard(stopId: removed)
        }
        reloadComplications()
    }

    static func board(for stopID: String) -> SharedDepartureBoard? {
        SharedTransitDataStore.favouriteDepartureBoards()[stopID]
    }

    static func save(_ board: SharedDepartureBoard) {
        SharedTransitDataStore.saveFavouriteDepartureBoard(
            stopId: board.stopId,
            departures: board.departures,
            updatedAt: board.updatedAt,
            sourceSummary: board.sourceSummary
        )
    }

    static func reloadComplications() {
        WidgetCenter.shared.reloadTimelines(ofKind: nextDepartureKind)
    }
}

/// The link a complication opens: the watch app on that stop's board.
nonisolated enum WatchComplicationLink {
    static let scheme = "verkeier-watch"

    static func url(forStop id: String) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "stop"
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        return components.url
    }

    static func stopID(from url: URL) -> String? {
        guard url.scheme == scheme, url.host() == "stop" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "id" }?.value
    }
}

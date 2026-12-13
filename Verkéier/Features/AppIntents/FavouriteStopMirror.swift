/// Passes the rider's favourites on to the system: widgets and controls,
/// Spotlight, Siri phrases and Home Screen quick actions.
@MainActor
enum FavouriteStopMirror {
    static func update(_ favourites: [PersistedFavouriteStop]) {
        FavouriteStopEntityStore.save(favourites: favourites)
        let stops = favourites.map { IntentStop(stop: $0.stop, label: $0.displayLabel) }
        FavouriteStopSpotlightIndexer.index(stops.map(FavouriteStopEntity.init))
        VerkéierShortcuts.savedNamesDidChange()
        HomeScreenQuickActions.update(favourites: stops)
        PhoneWatchSync.shared.favouritesDidChange()
    }

    /// Takes every favourite, and the departures saved for it, back from the system.
    static func clearAll() {
        for stopID in SharedTransitDataStore.favouriteDepartureBoards().keys {
            SharedTransitDataStore.removeFavouriteDepartureBoard(stopId: stopID)
        }
        update([])
    }
}

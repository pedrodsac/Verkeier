import Foundation
import Observation
import SwiftData
import WidgetKit

/// Departure boards for the rider's favourite stops, mirrored to the widget.
@MainActor @Observable
final class FavouritesModel {
    /// The saved favourite stops, mirrored from SwiftData by the map screen
    /// through ``savedFavouritesDidChange(_:in:)``.
    var favouriteStops: [Stop] = []
    var favouriteDepartureBoards: [String: FavouriteDepartureBoardSnapshot] = [:]
    /// Favourites can always fall back to a timetable board once the GTFS feed
    /// is ready, even without the live relay.
    var gtfsFeedStatus: GTFSFeedStatus = .unavailable
    /// Stops matching the query in the change-stop picker.
    var replacementSearchResults: [Stop] = []

    var favouriteStopIDs: Set<String> {
        Set(favouriteStops.map(\.id))
    }

    /// Re-checks the timetable feed, downloading a newer one when needed or forced.
    func refreshFeedStatus(using gtfsService: any GTFSService, force: Bool = false) async {
        gtfsFeedStatus = await gtfsService.refreshIfNeeded(force: force)
    }

    /// Refreshes the boards now and every 45 seconds until the task is cancelled.
    func keepBoardsCurrent(
        using liveTransitService: any LiveTransitService,
        gtfsService: any GTFSService
    ) async {
        await loadFavouriteDepartures(favourites: favouriteStops, using: liveTransitService, gtfsService: gtfsService)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(45))
            guard !Task.isCancelled else { return }
            await loadFavouriteDepartures(
                favourites: favouriteStops,
                using: liveTransitService,
                gtfsService: gtfsService
            )
        }
    }

    func loadFavouriteDepartures(
        favourites: [Stop],
        using liveTransitService: any LiveTransitService,
        gtfsService: any GTFSService
    ) async {
        guard !favourites.isEmpty else {
            favouriteDepartureBoards = [:]
            return
        }

        await withTaskGroup(of: FavouriteDepartureBoardResult.self) { group in
            for (index, stop) in favourites.enumerated() {
                group.addTask {
                    let boardStop = await liveTransitService.resolvedStop(
                        for: stop,
                        gtfsService: gtfsService
                    )
                    do {
                        let live = try await liveTransitService.departureBoardSnapshot(
                            for: boardStop,
                            filter: TransitBoardFilter()
                        )
                        return FavouriteDepartureBoardResult(
                            stopId: stop.id,
                            departures: live.departures,
                            fetchedAt: live.fetchedAt,
                            didFail: false,
                            index: index
                        )
                    } catch {
                        let scheduled = await gtfsService.scheduledDepartures(for: boardStop, at: .now, limit: .max)
                        let fallback = scheduled.map { $0.asDeparture(stopID: stop.id) }
                        return FavouriteDepartureBoardResult(
                            stopId: stop.id,
                            departures: fallback,
                            fetchedAt: .now,
                            didFail: fallback.isEmpty,
                            index: index
                        )
                    }
                }
            }
            var results: [FavouriteDepartureBoardResult] = []
            for await value in group { results.append(value) }
            for result in results.sorted(by: { $0.index < $1.index }) {
                var snapshot = FavouriteDepartureBoardSnapshot()
                snapshot.departures = result.departures
                snapshot.lastUpdated = result.fetchedAt
                snapshot.phase = result.didFail ? .failed : .loaded
                snapshot.errorMessage = result.didFail ? "Departures could not be refreshed." : nil
                favouriteDepartureBoards[result.stopId] = snapshot
                saveFavouriteDepartureBoard(stopID: result.stopId, snapshot: snapshot)
            }
        }
        WidgetCenter.shared.reloadTimelines(ofKind: "DeparturesSummaryWidget")
    }

    func refreshFavouriteDeparture(
        stop: Stop,
        using liveTransitService: any LiveTransitService,
        gtfsService: any GTFSService,
        filter: TransitBoardFilter = TransitBoardFilter()
    ) async {
        var snapshot = favouriteDepartureBoards[stop.id] ?? FavouriteDepartureBoardSnapshot()
        snapshot.phase = .loading
        snapshot.errorMessage = nil
        favouriteDepartureBoards[stop.id] = snapshot
        let boardStop = await liveTransitService.resolvedStop(for: stop, gtfsService: gtfsService)
        do {
            let board = try await liveTransitService.departureBoardSnapshot(for: boardStop, filter: filter)
            snapshot.departures = board.departures
            snapshot.phase = .loaded
            snapshot.lastUpdated = board.fetchedAt
        } catch {
            let scheduled = await gtfsService.scheduledDepartures(for: boardStop, at: .now, limit: .max)
            snapshot.departures = scheduled.map { $0.asDeparture(stopID: stop.id) }
            snapshot.phase = snapshot.departures.isEmpty ? .failed : .loaded
            snapshot.lastUpdated = .now
            snapshot.errorMessage = snapshot.departures.isEmpty ? "Departures could not be refreshed." : nil
        }
        favouriteDepartureBoards[stop.id] = snapshot
        saveFavouriteDepartureBoard(stopID: stop.id, snapshot: snapshot)
        WidgetCenter.shared.reloadTimelines(ofKind: "DeparturesSummaryWidget")
    }

    /// Drops boards for stops that are no longer favourites.
    private func retainBoards(forStopIDs stopIDs: Set<String>) {
        favouriteDepartureBoards = favouriteDepartureBoards.filter { stopIDs.contains($0.key) }
    }

    func removeBoard(forStopID stopID: String) {
        favouriteDepartureBoards.removeValue(forKey: stopID)
        SharedTransitDataStore.removeFavouriteDepartureBoard(stopId: stopID)
    }
}

// MARK: - Saved favourites

extension FavouritesModel {
    /// Takes the saved favourites from SwiftData, drops boards for removed
    /// ones, and mirrors them to App Intents and Spotlight.
    func savedFavouritesDidChange(_ stops: [Stop], in context: ModelContext) {
        favouriteStops = stops
        retainBoards(forStopIDs: favouriteStopIDs)
        mirrorForIntents(in: context)
    }

    func isFavourite(_ stop: Stop) -> Bool {
        favouriteStops.contains { $0.id == stop.id }
    }

    /// Saves `stop` as a favourite, or updates the label and look of an existing one.
    func save(
        _ stop: Stop,
        label: String,
        colorHex: String,
        iconName: String,
        boardFilter: TransitBoardFilter,
        in context: ModelContext
    ) {
        let favourite =
            Self.favourite(stopID: stop.id, in: context)
            ?? {
                let favourite = PersistedFavouriteStop(
                    stop: stop,
                    boardFilter: boardFilter,
                    sortOrder: Self.nextSortOrder(in: context)
                )
                context.insert(favourite)
                return favourite
            }()
        favourite.displayLabel = label
        favourite.colorHex = colorHex
        favourite.iconName = iconName
        saveChanges(in: context)
    }

    func updateAppearance(stopID: String, label: String, colorHex: String, iconName: String, in context: ModelContext) {
        guard let favourite = Self.favourite(stopID: stopID, in: context) else { return }
        favourite.displayLabel = label
        favourite.colorHex = colorHex
        favourite.iconName = iconName
        saveChanges(in: context)
    }

    func remove(stopID: String, in context: ModelContext) {
        guard let favourite = Self.favourite(stopID: stopID, in: context) else { return }
        context.delete(favourite)
        removeBoard(forStopID: stopID)
        saveChanges(in: context)
    }

    /// Points the favourite saved for `stopID` at `newStop`, keeping its name,
    /// look and position. Returns `false` when `newStop` is already another
    /// favourite or the favourite no longer exists.
    @discardableResult
    func replaceStop(ofFavouriteWithStopID stopID: String, with newStop: Stop, in context: ModelContext) -> Bool {
        guard newStop.id != stopID else { return true }
        guard Self.favourite(stopID: newStop.id, in: context) == nil,
            let favourite = Self.favourite(stopID: stopID, in: context)
        else { return false }
        favourite.replaceStop(with: newStop)
        removeBoard(forStopID: stopID)
        saveChanges(in: context)
        // `@Query` arrays keep the same model objects when one is edited, so
        // observers of them miss the change; publish the new stops directly.
        let descriptor = FetchDescriptor<PersistedFavouriteStop>(sortBy: PersistedFavouriteStop.displayOrder)
        if let saved = try? context.fetch(descriptor) {
            savedFavouritesDidChange(saved.map(\.stop), in: context)
        }
        return true
    }

    /// Changes a favourite's stop like ``replaceStop(ofFavouriteWithStopID:with:in:)``,
    /// first adding the ATP station identifier a timetable search result lacks,
    /// so the favourite keeps live departures. The board refresh restarts on
    /// its own because the favourite stop IDs change.
    func replaceStop(
        ofFavouriteWithStopID stopID: String,
        with newStop: Stop,
        in context: ModelContext,
        using liveTransitService: any LiveTransitService,
        gtfsService: any GTFSService
    ) async -> Bool {
        guard newStop.id != stopID else { return true }
        guard !favouriteStopIDs.contains(newStop.id) else { return false }
        let liveStop = await liveTransitService.liveMatchedStop(for: newStop)
        return replaceStop(ofFavouriteWithStopID: stopID, with: liveStop, in: context)
    }

    /// Stores `stopIDs` as the favourites' order. Favourites missing from the
    /// list keep their relative order after the listed ones.
    func reorder(stopIDs: [String], in context: ModelContext) {
        let descriptor = FetchDescriptor<PersistedFavouriteStop>(sortBy: PersistedFavouriteStop.displayOrder)
        guard let saved = try? context.fetch(descriptor) else { return }
        PersistedFavouriteStop.applyOrder(stopIDs, to: saved)
        saveChanges(in: context)
    }

    /// Searches timetable stops for the change-stop picker.
    func searchReplacementStops(matching query: String, using gtfsService: any GTFSService) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            replacementSearchResults = []
            return
        }
        let results = await gtfsService.searchStops(query: trimmed).deduplicatedByExactName()
        guard !Task.isCancelled else { return }
        replacementSearchResults = results
    }

    /// Mirrors the saved favourites to widgets, App Intents and Spotlight.
    private func mirrorForIntents(in context: ModelContext) {
        let descriptor = FetchDescriptor<PersistedFavouriteStop>(sortBy: PersistedFavouriteStop.displayOrder)
        let favourites = (try? context.fetch(descriptor)) ?? []
        FavouriteStopMirror.update(favourites)
    }

    private func saveChanges(in context: ModelContext) {
        try? context.save()
        mirrorForIntents(in: context)
    }

    private static func nextSortOrder(in context: ModelContext) -> Int {
        let saved = (try? context.fetch(FetchDescriptor<PersistedFavouriteStop>())) ?? []
        return (saved.compactMap(\.sortOrder).max() ?? saved.count - 1) + 1
    }

    private static func favourite(stopID: String, in context: ModelContext) -> PersistedFavouriteStop? {
        let descriptor = FetchDescriptor<PersistedFavouriteStop>(predicate: #Predicate { $0.stopId == stopID })
        return try? context.fetch(descriptor).first
    }
}

private extension FavouritesModel {
    struct FavouriteDepartureBoardResult: Sendable {
        let stopId: String
        let departures: [Departure]
        let fetchedAt: Date
        let didFail: Bool
        let index: Int
    }

    func saveFavouriteDepartureBoard(
        stopID: String,
        snapshot: FavouriteDepartureBoardSnapshot
    ) {
        guard let updatedAt = snapshot.lastUpdated else { return }
        let sources = Array(Set(snapshot.departures.map { $0.dataSource.displayName }))
            .sorted()
        SharedTransitDataStore.saveFavouriteDepartureBoard(
            stopId: stopID,
            departures: snapshot.departures.map { departure in
                SharedWidgetDeparture(
                    id: departure.id,
                    lineName: departure.lineName,
                    destination: departure.destination,
                    scheduledDeparture: departure.scheduledDeparture,
                    realtimeDeparture: departure.realtimeDeparture,
                    delayMinutes: departure.delayMinutes,
                    platform: departure.platform,
                    isCancelled: departure.isCancelled,
                    sourceLabel: departure.dataSource.displayName,
                    lineKind: departure.lineKind
                )
            },
            updatedAt: updatedAt,
            sourceSummary: sources.isEmpty ? nil : sources.joined(separator: " + ")
        )
    }
}

private extension OfflineScheduleDeparture {
    nonisolated func asDeparture(stopID: String) -> Departure {
        Departure(
            id: id,
            stopId: stopID,
            lineName: lineName,
            destination: destination,
            scheduledDeparture: departureDate,
            platform: platform,
            trainNumber: trainNumber,
            dataSource: .gtfs,
            mode: mode
        )
    }
}

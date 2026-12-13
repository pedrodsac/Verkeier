import SwiftUI
import WidgetKit

/// One moment of a next-departure complication.
struct NextDepartureEntry: TimelineEntry {
    enum Content {
        /// The upcoming departures, soonest first; empty when nothing leaves soon.
        case departures([SharedWidgetDeparture])
        /// No board could be loaded and none was stored.
        case unavailable
        /// iPhone has sent no favourites yet.
        case noFavourites
    }

    let date: Date
    let stop: WatchStop?
    let content: Content

    /// The departures still to come at the entry's date, cancelled ones left out.
    var upcoming: [SharedWidgetDeparture] {
        guard case .departures(let departures) = content else { return [] }
        return departures.filter { departure in
            guard let time = departure.displayDepartureDate, !departure.isCancelled else { return false }
            return SharedDepartureTiming.isVisible(time, at: date)
        }
    }
}

/// Builds next-departure timelines: one entry each time a countdown changes,
/// from a board fetched live or, offline, the last one the app stored.
struct NextDepartureProvider: AppIntentTimelineProvider {
    /// How often to fetch live times again while the complication is shown.
    static let refreshInterval: TimeInterval = 15 * 60
    /// How far ahead entries are written.
    static let horizon: TimeInterval = 90 * 60

    func placeholder(in _: Context) -> NextDepartureEntry {
        NextDepartureEntry(
            date: .now,
            stop: WatchPreviewData.favourites.first,
            content: .departures(WatchPreviewData.departures())
        )
    }

    func snapshot(for configuration: NextDepartureIntent, in context: Context) async -> NextDepartureEntry {
        guard let stop = stop(for: configuration) else {
            return context.isPreview
                ? placeholder(in: context) : NextDepartureEntry(date: .now, stop: nil, content: .noFavourites)
        }
        if let board = WatchComplicationStore.board(for: stop.id) {
            return NextDepartureEntry(date: .now, stop: stop, content: .departures(board.departures))
        }
        if context.isPreview {
            // The gallery shows sample times under the stop being picked.
            return NextDepartureEntry(date: .now, stop: stop, content: placeholder(in: context).content)
        }
        return await entries(for: stop, now: .now).first
            ?? NextDepartureEntry(date: .now, stop: stop, content: .unavailable)
    }

    func timeline(for configuration: NextDepartureIntent, in _: Context) async -> Timeline<NextDepartureEntry> {
        let now = Date.now
        guard let stop = stop(for: configuration) else {
            // The app reloads complications when favourites arrive.
            return Timeline(entries: [NextDepartureEntry(date: now, stop: nil, content: .noFavourites)], policy: .never)
        }
        return Timeline(
            entries: await entries(for: stop, now: now),
            policy: .after(now.addingTimeInterval(Self.refreshInterval))
        )
    }

    func recommendations() -> [AppIntentRecommendation<NextDepartureIntent>] {
        let favourites = WatchComplicationStore.favourites()
        guard !favourites.isEmpty else {
            return [AppIntentRecommendation(intent: NextDepartureIntent(), description: "Next Departure")]
        }
        return favourites.map { stop in
            AppIntentRecommendation(
                intent: NextDepartureIntent(stop: ComplicationStopEntity(stop)),
                description: stop.displayName
            )
        }
    }

    // MARK: - Timeline

    private func stop(for configuration: NextDepartureIntent) -> WatchStop? {
        let favourites = WatchComplicationStore.favourites()
        if let id = configuration.stop?.id, let chosen = favourites.first(where: { $0.id == id }) {
            return chosen
        }
        return favourites.first
    }

    private func entries(for stop: WatchStop, now: Date) async -> [NextDepartureEntry] {
        guard let board = await board(for: stop) else {
            return [NextDepartureEntry(date: now, stop: stop, content: .unavailable)]
        }
        return ComplicationTimeline.entryDates(
            for: board.departures,
            from: now,
            until: now.addingTimeInterval(Self.horizon)
        )
        .map { NextDepartureEntry(date: $0, stop: stop, content: .departures(board.departures)) }
    }

    /// A live board, stored for the app and later timelines, or the stored one.
    private func board(for stop: WatchStop) async -> SharedDepartureBoard? {
        if let service = RelayWatchDepartureService.configured(),
            let board = try? await service.departures(for: stop)
        {
            WatchComplicationStore.save(board)
            return board
        }
        return WatchComplicationStore.board(for: stop.id)
    }
}

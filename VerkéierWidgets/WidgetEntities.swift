import AppIntents
import Foundation
import WidgetKit

struct SelectFavouriteStopIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Favourite Stop"
    static let description = IntentDescription("Choose the stop shown by Live Departures.")

    @Parameter(title: "Stop")
    var stop: WidgetFavouriteStopEntity?
}

struct RefreshDeparturesWidgetIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Departures"
    static let description = IntentDescription("Refresh the departures shown in the widget.")

    @Parameter(title: "Stop ID")
    var stopID: String?

    init() {}

    init(stopID: String?) {
        self.stopID = stopID
    }

    func perform() async throws -> some IntentResult {
        // Fetch here rather than only reloading: the timeline would otherwise
        // re-read the board the app last saved.
        if let refresher = WidgetDepartureRefresher.configured() {
            let stops = SharedTransitDataStore.favouriteStops()
            if let stop = stops.first(where: { $0.id == stopID }) ?? stops.first {
                await refresher.refreshIfNeeded(stop)
            }
        }
        WidgetCenter.shared.reloadTimelines(ofKind: DeparturesSummaryWidget.kind)
        return .result()
    }
}

struct LiveDeparturesEntry: TimelineEntry {
    let date: Date
    let stop: SharedFavouriteStop?
    let board: SharedDepartureBoard?

    var departures: [SharedWidgetDeparture] {
        return (board?.departures ?? [])
            .filter { departure in
                guard let stop else { return true }
                return !departure.destination.identifiesSameStation(as: stop.name)
            }
            .filter {
                ($0.displayDepartureDate)
                    .map { SharedDepartureTiming.isVisible($0, at: date) } ?? true
            }
            .sorted {
                ($0.displayDepartureDate ?? .distantFuture) < ($1.displayDepartureDate ?? .distantFuture)
            }
    }

    var isStale: Bool {
        guard let board else { return false }
        return date.timeIntervalSince(board.updatedAt) > 15 * 60
    }

    var updateLabel: String {
        guard let board else { return String(localized: "Waiting for live data") }
        let time = board.updatedAt.formatted(date: .omitted, time: .shortened)
        return isStale ? String(localized: "last updated at \(time)") : String(localized: "updated at \(time)")
    }

    var destinationURL: URL {
        stop.map { TransitDeepLink.showDepartures(stopId: $0.id).url }
            ?? TransitDeepLink.showNearbyStops.url
    }
}

extension LiveDeparturesEntry {
    /// Example departures for the widget gallery and previews, enough to fill
    /// the large widget.
    static var sample: LiveDeparturesEntry {
        let now = Date.now
        return LiveDeparturesEntry(
            date: now,
            stop: SharedFavouriteStop(id: "preview", name: "Hamilius", locality: "Centre"),
            board: SharedDepartureBoard(
                stopId: "preview",
                departures: [
                    sampleDeparture("16", to: "Findel, Airport", in: 4, delay: 1, platform: "2", from: now),
                    sampleDeparture("T1", to: "Luxexpo", in: 8, platform: "1", kind: .tram, from: now),
                    sampleDeparture("4", to: "Leudelange, Gare", in: 11, delay: 0, platform: "3", from: now),
                    sampleDeparture("T1", to: "Stadion", in: 13, delay: 0, platform: "2", kind: .tram, from: now),
                    sampleDeparture("21", to: "Neudorf, Kierfecht", in: 16, delay: 3, platform: "4", from: now),
                    sampleDeparture("T1", to: "Luxexpo", in: 18, platform: "1", kind: .tram, from: now),
                    sampleDeparture("10", to: "Steinsel, Kierch", in: 22, delay: 0, platform: "1", from: now),
                    sampleDeparture("16", to: "Findel, Airport", in: 24, delay: 0, platform: "2", from: now),
                    sampleDeparture("T1", to: "Stadion", in: 26, platform: "2", kind: .tram, from: now),
                    sampleDeparture("4", to: "Leudelange, Gare", in: 31, platform: "3", from: now),
                ],
                updatedAt: now,
                sourceSummary: "mobiliteit.lu OpenAPI"
            )
        )
    }

    /// A departure planned `minutes` after `now`, with live data when `delay` is given.
    private static func sampleDeparture(
        _ lineName: String,
        to destination: String,
        in minutes: Int,
        delay: Int? = nil,
        platform: String,
        kind: LineKind = .bus,
        from now: Date
    ) -> SharedWidgetDeparture {
        let scheduled = now.addingTimeInterval(TimeInterval(minutes * 60))
        return SharedWidgetDeparture(
            id: "preview-\(minutes)",
            lineName: lineName,
            destination: destination,
            scheduledDeparture: scheduled,
            realtimeDeparture: delay.map { scheduled.addingTimeInterval(TimeInterval($0 * 60)) },
            delayMinutes: delay,
            platform: platform,
            isCancelled: false,
            sourceLabel: "mobiliteit.lu OpenAPI",
            lineKind: kind
        )
    }
}

struct LiveDeparturesTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in _: Context) -> LiveDeparturesEntry {
        .sample
    }

    func snapshot(
        for configuration: SelectFavouriteStopIntent,
        in context: Context
    ) async -> LiveDeparturesEntry {
        if context.isPreview { return placeholder(in: context) }
        return entry(for: configuration, at: .now)
    }

    func timeline(
        for configuration: SelectFavouriteStopIntent,
        in _: Context
    ) async -> Timeline<LiveDeparturesEntry> {
        let stop = selectedStop(for: configuration)
        var board = stop.flatMap { SharedTransitDataStore.favouriteDepartureBoards()[$0.id] }
        // Fetch from the extension so the widget stays current while the app
        // is closed; a failed fetch keeps the saved board.
        if let stop, let refresher = WidgetDepartureRefresher.configured() {
            board = await refresher.refreshIfNeeded(stop)
        }
        let start = Date.now
        let entries = (0...15).map {
            LiveDeparturesEntry(date: start.addingTimeInterval(TimeInterval($0 * 60)), stop: stop, board: board)
        }
        return Timeline(entries: entries, policy: .after(start.addingTimeInterval(15 * 60)))
    }

    private func entry(
        for configuration: SelectFavouriteStopIntent,
        at date: Date
    ) -> LiveDeparturesEntry {
        let stop = selectedStop(for: configuration)
        let board = stop.flatMap { SharedTransitDataStore.favouriteDepartureBoards()[$0.id] }
        return LiveDeparturesEntry(date: date, stop: stop, board: board)
    }

    private func selectedStop(for configuration: SelectFavouriteStopIntent) -> SharedFavouriteStop? {
        let stops = SharedTransitDataStore.favouriteStops()
        return configuration.stop.flatMap { selected in
            stops.first { $0.id == selected.id }
        } ?? stops.first
    }
}

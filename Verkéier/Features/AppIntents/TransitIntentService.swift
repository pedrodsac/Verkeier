import AppIntents
import Foundation
import SwiftData

/// A stop as an intent names it: the stop, and the rider's own name for it.
struct IntentStop: Sendable {
    let stop: Stop
    let label: String?

    init(stop: Stop, label: String? = nil) {
        self.stop = stop
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.label = trimmed.isEmpty || trimmed == stop.displayName ? nil : trimmed
    }

    var displayName: String { label ?? stop.displayName }
}

/// A stop's upcoming departures, soonest first.
struct IntentDepartureBoard: Sendable {
    let stop: IntentStop
    let departures: [Departure]
    let fetchedAt: Date
    /// Whether the times are live. Otherwise they come from the timetable.
    let isLive: Bool

    /// The board at `date`: departures that have left are dropped, and only
    /// `line` is kept when one is given.
    func upcoming(at date: Date, line: String? = nil) -> IntentDepartureBoard {
        let line = line?.normalizedForSearch ?? ""
        let departures = departures.filter { departure in
            guard let time = departure.realtimeDeparture ?? departure.scheduledDeparture else { return false }
            return SharedDepartureTiming.isVisible(time, at: date)
                && (line.isEmpty || departure.lineName.normalizedForSearch == line)
        }
        return IntentDepartureBoard(stop: stop, departures: departures, fetchedAt: fetchedAt, isLive: isLive)
    }
}

/// What App Intents need from the app. The system may launch the app in the
/// background to perform one, with no screen loaded, so this reads favourites
/// and boards itself instead of going through the feature models.
@MainActor
final class TransitIntentService {
    /// An intent and its snippet ask for the same board moments apart.
    private static let boardLifetime: TimeInterval = 30
    private static let searchLimit = 20

    private let liveTransitService: any LiveTransitService
    private let gtfsService: any GTFSService
    private let avlClient: any AVLClient
    private let modelContainer: ModelContainer
    private let liveActivityManager: LiveActivityManager
    private let knownStops: KnownStopStore
    private let now: @Sendable () -> Date
    private var boards: [String: IntentDepartureBoard] = [:]

    init(
        liveTransitService: any LiveTransitService,
        gtfsService: any GTFSService,
        avlClient: any AVLClient,
        modelContainer: ModelContainer,
        liveActivityManager: LiveActivityManager,
        knownStops: KnownStopStore = .shared,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.liveTransitService = liveTransitService
        self.gtfsService = gtfsService
        self.avlClient = avlClient
        self.modelContainer = modelContainer
        self.liveActivityManager = liveActivityManager
        self.knownStops = knownStops
        self.now = now
    }

    /// Makes the app's intents work. Call once at launch, before any can run.
    func register(router: SheetRouter) {
        AppDependencyManager.shared.add(dependency: self)
        LiveActivityIntentActions.trackNextDeparture = { [self] stopID in
            try await trackNextDeparture(fromStopWithID: stopID)
        }
        LiveActivityIntentActions.stopTracking = { [liveActivityManager] in
            await liveActivityManager.endTracking()
        }
        LiveActivityIntentActions.endRoute = { [liveActivityManager] in
            // Launched in the background, the app has not restored the route yet.
            if !router.models.activeRoute.isActive { router.models.activeRoute.restore() }
            await router.endActiveRoute(liveActivityManager: liveActivityManager)
            await liveActivityManager.endRouteTracking()
        }
    }
}

// MARK: - Stops

extension TransitIntentService {
    /// The rider's favourites, in their order.
    func favourites() -> [IntentStop] {
        let descriptor = FetchDescriptor<PersistedFavouriteStop>(sortBy: PersistedFavouriteStop.displayOrder)
        let saved = (try? modelContainer.mainContext.fetch(descriptor)) ?? []
        return saved.map { IntentStop(stop: $0.stop, label: $0.displayLabel) }
    }

    /// Favourites, then recently opened stops.
    func suggestedStops() -> [IntentStop] {
        Self.unique(favourites() + knownStops.recentStops.map { IntentStop(stop: $0) })
    }

    func stops(withIDs ids: [String]) -> [IntentStop] {
        let favourites = favourites()
        return ids.compactMap { id in
            favourites.first { $0.stop.id == id } ?? knownStops.stop(withID: id).map { IntentStop(stop: $0) }
        }
    }

    /// The favourite with exactly this name, when there is one.
    func favourite(named query: String) -> IntentStop? {
        let named = Self.named(query.normalizedForSearch, in: favourites())
        return named.count == 1 ? named[0] : nil
    }

    private static func named(_ name: String, in stops: [IntentStop]) -> [IntentStop] {
        stops.filter { $0.names.contains(name) }
    }

    /// Stops matching a spoken or typed name, favourites first. When some match
    /// the whole name, only those are returned, so Siri does not ask which one
    /// was meant.
    func stops(matching query: String) async -> [IntentStop] {
        let name = query.normalizedForSearch
        guard !name.isEmpty else { return suggestedStops() }

        let favourites = favourites()
        let named = Self.named(name, in: favourites)
        if !named.isEmpty { return named }

        let found = await gtfsService.searchStops(query: query)
            .deduplicatedByExactName()
            .prefix(Self.searchLimit)
        knownStops.remember(Array(found))
        let matches = Self.unique(
            favourites.filter { $0.names.contains { $0.contains(name) } } + found.map { IntentStop(stop: $0) }
        )
        let exact = matches.filter { $0.names.contains(name) }
        return exact.isEmpty ? matches : exact
    }

    private static func unique(_ stops: [IntentStop]) -> [IntentStop] {
        var seen: Set<String> = []
        return stops.filter { seen.insert($0.stop.id).inserted }
    }
}

// MARK: - Departures

extension TransitIntentService {
    /// The stop's departures: live, or from the timetable when live times fail.
    func board(forStopWithID id: String) async throws -> IntentDepartureBoard {
        if let saved = boards[id], now().timeIntervalSince(saved.fetchedAt) < Self.boardLifetime {
            return saved.upcoming(at: now())
        }
        guard let stop = stops(withIDs: [id]).first else { throw TransitIntentError.stopNotFound }

        let boardStop = await liveTransitService.resolvedStop(for: stop.stop, gtfsService: gtfsService)
        let departures: [Departure]
        let isLive: Bool
        do {
            departures =
                try await liveTransitService
                .departureBoardSnapshot(for: boardStop, filter: TransitBoardFilter())
                .departures
            isLive = true
        } catch {
            departures = await gtfsService.scheduledDepartures(for: boardStop, at: now(), limit: 20)
                .map { Departure(scheduled: $0, stopID: id) }
            isLive = false
            guard !departures.isEmpty else {
                throw TransitIntentError.departuresUnavailable(stop: stop.displayName)
            }
        }
        let board = IntentDepartureBoard(
            stop: stop,
            departures: departures.sorted { $0.intentTime < $1.intentTime },
            fetchedAt: now(),
            isLive: isLive
        )
        boards[id] = board
        return board.upcoming(at: now())
    }

    /// Starts a Live Activity for the stop's next departure that still runs.
    @discardableResult
    func trackNextDeparture(fromStopWithID id: String) async throws -> (stop: IntentStop, departure: Departure) {
        let board = try await board(forStopWithID: id)
        let name = board.stop.displayName
        guard board.isLive else { throw TransitIntentError.liveTimesUnavailable(stop: name) }
        guard let departure = board.departures.first(where: { !$0.isCancelled }) else {
            throw TransitIntentError.nothingToTrack(stop: name)
        }
        guard liveActivityManager.areActivitiesEnabled else { throw TransitIntentError.liveActivitiesOff }
        guard await liveActivityManager.startTracking(departure: departure, stop: board.stop.stop) else {
            throw TransitIntentError.trackingFailed
        }
        return (board.stop, departure)
    }

    var trackedDepartureID: String? { liveActivityManager.trackedDepartureId }
}

// MARK: - Alerts

extension TransitIntentService {
    func alerts() async throws -> [AlertMessage] {
        do {
            return try await avlClient.fetchMessages()
        } catch {
            throw TransitIntentError.alertsUnavailable
        }
    }
}

private extension IntentStop {
    /// Every name a rider may use for the stop, ready to compare.
    var names: [String] {
        [label, stop.displayName, stop.name, stop.fullName].compactMap { $0?.normalizedForSearch }
    }
}

private extension Departure {
    var intentTime: Date { realtimeDeparture ?? scheduledDeparture ?? .distantFuture }
}

extension Departure {
    /// A timetable departure, shown when live times cannot be loaded.
    nonisolated init(scheduled: OfflineScheduleDeparture, stopID: String) {
        self.init(
            id: scheduled.id,
            stopId: stopID,
            lineName: scheduled.lineName,
            destination: scheduled.destination,
            scheduledDeparture: scheduled.departureDate,
            platform: scheduled.platform,
            dataSource: .gtfs,
            mode: scheduled.mode
        )
    }
}

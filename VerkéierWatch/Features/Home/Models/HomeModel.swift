import CoreLocation
import Foundation
import Observation

/// The watch's first screen: the route started on iPhone, favourites with
/// their next departure, and the stops around the wrist.
@MainActor @Observable
final class HomeModel {
    enum NearbyState: Equatable {
        case idle
        case loading
        case loaded([WatchStop])
        case locationDenied
        case failed(String)
    }

    /// Favourites are refreshed at most this often for the home list.
    static let favouriteRefreshInterval: TimeInterval = 45

    private(set) var favourites: [WatchStop] = []
    private(set) var route: WatchRoute?
    private(set) var hasReceivedPhoneData = false
    private(set) var nearby: NearbyState = .idle
    /// The next departures of each favourite, by stop id.
    private(set) var boards: [String: SharedDepartureBoard] = [:]
    /// A route being started from the watch, from here to a favourite.
    var trip: TripState = .idle
    /// Goes up each time a route started from the watch is ready, so the
    /// home screen can open it.
    private(set) var startedTrips = 0

    @ObservationIgnored private var favouritesRefreshedAt: Date?

    init(payload: WatchSyncPayload? = nil) {
        if let payload { apply(payload) }
    }

    /// Takes the favourites and route iPhone sent.
    func apply(_ payload: WatchSyncPayload) {
        hasReceivedPhoneData = true
        WatchComplicationStore.saveFavourites(payload.favourites)
        let stops = payload.favourites.map(WatchStop.init(favourite:))
        if stops != favourites {
            favourites = stops
            boards = boards.filter { id, _ in stops.contains { $0.id == id } }
            favouritesRefreshedAt = nil
        }
        route = payload.route
    }

    /// Takes a route iPhone started for the watch, before the payload carrying it arrives.
    func show(startedRoute: WatchRoute) {
        route = startedRoute
        startedTrips += 1
    }

    /// The route, while it has not ended at `now`.
    func activeRoute(at now: Date) -> WatchRoute? {
        guard let route, !route.hasEnded(at: now) else { return nil }
        return route
    }

    /// Fetches the favourites' boards when they are older than the refresh interval.
    func refreshFavourites(using service: any WatchDepartureService, force: Bool = false) async {
        guard service.isAvailable, !favourites.isEmpty else { return }
        if !force, let favouritesRefreshedAt,
            Date.now.timeIntervalSince(favouritesRefreshedAt) < Self.favouriteRefreshInterval
        {
            return
        }
        favouritesRefreshedAt = .now
        await withTaskGroup(of: (String, SharedDepartureBoard?).self) { group in
            for stop in favourites where stop.liveStationID != nil {
                group.addTask { (stop.id, try? await service.departures(for: stop)) }
            }
            for await (id, board) in group {
                guard let board else { continue }
                boards[id] = board
                WatchComplicationStore.save(board)
            }
        }
        // The app is in front, so this reload does not use the complication's budget.
        WatchComplicationStore.reloadComplications()
    }

    /// Finds the stops around the wrist.
    func loadNearby(using service: any WatchDepartureService, location: WatchLocationService) async {
        guard service.isAvailable else {
            nearby = .failed(WatchDepartureError.notConfigured.localizedDescription)
            return
        }
        if case .loaded = nearby {} else { nearby = .loading }
        guard let fix = await location.currentLocation() else {
            nearby =
                location.authorization == .denied
                ? .locationDenied : .failed("Your location is unavailable.")
            return
        }
        do {
            nearby = .loaded(try await service.nearbyStops(around: fix.coordinate))
        } catch is CancellationError {
            return
        } catch {
            nearby = .failed(WatchDepartureError.badResponse.localizedDescription)
        }
    }
}

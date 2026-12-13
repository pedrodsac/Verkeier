import CoreLocation
import Foundation

/// Live departures and nearby stops, fetched by the watch itself so it works
/// without the phone nearby.
nonisolated protocol WatchDepartureService: Sendable {
    var isAvailable: Bool { get }
    func departures(for stop: WatchStop) async throws -> SharedDepartureBoard
    func nearbyStops(around coordinate: CLLocationCoordinate2D) async throws -> [WatchStop]
}

nonisolated enum WatchDepartureError: LocalizedError {
    case notConfigured
    case noLiveIdentifier
    case badResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Live departures are unavailable."
        case .noLiveIdentifier: "This stop has no live departures."
        case .badResponse: "Departures could not be loaded."
        }
    }
}

/// Used when the build has no relay configured.
nonisolated struct UnavailableWatchDepartureService: WatchDepartureService {
    var isAvailable: Bool { false }

    func departures(for _: WatchStop) async throws -> SharedDepartureBoard {
        throw WatchDepartureError.notConfigured
    }

    func nearbyStops(around _: CLLocationCoordinate2D) async throws -> [WatchStop] {
        throw WatchDepartureError.notConfigured
    }
}

/// Fixed departures for previews. Never shown in a running app.
nonisolated struct FixtureWatchDepartureService: WatchDepartureService {
    var isAvailable: Bool { true }

    func departures(for stop: WatchStop) async throws -> SharedDepartureBoard {
        SharedDepartureBoard(
            stopId: stop.id,
            departures: WatchPreviewData.departures(),
            updatedAt: .now,
            sourceSummary: "Preview"
        )
    }

    func nearbyStops(around _: CLLocationCoordinate2D) async throws -> [WatchStop] {
        WatchPreviewData.nearbyStops
    }
}

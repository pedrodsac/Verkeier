import CoreLocation
import Foundation

/// Reads ATP departure boards and nearby stops through the app's relay, the
/// same endpoints the iPhone app and widgets use.
///
/// Requests stay small for the watch: a two-hour board without pass lists,
/// and a short list of stops.
nonisolated struct RelayWatchDepartureService: WatchDepartureService {
    static let boardWindowMinutes = 120
    static let nearbyRadiusMeters = 800
    static let nearbyLimit = 8
    static let sourceLabel = "mobiliteit.lu OpenAPI"

    let proxyURL: URL
    let session: URLSession

    var isAvailable: Bool { true }

    /// The service for the relay in the watch app's Info.plist, or `nil` when
    /// the build has none.
    static func configured(bundle: Bundle = .main) -> RelayWatchDepartureService? {
        guard let value = bundle.object(forInfoDictionaryKey: "API_PROXY_URL") as? String,
            let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
            url.scheme == "https" || url.scheme == "http", url.host() != nil
        else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.waitsForConnectivity = false
        return RelayWatchDepartureService(proxyURL: url, session: URLSession(configuration: configuration))
    }

    func departures(for stop: WatchStop) async throws -> SharedDepartureBoard {
        guard let stationID = stop.liveStationID else { throw WatchDepartureError.noLiveIdentifier }
        let response: HafasWatchBoardResponse = try await fetch(
            "departureBoard",
            [
                URLQueryItem(name: "id", value: stationID),
                URLQueryItem(name: "duration", value: String(Self.boardWindowMinutes)),
                URLQueryItem(name: "maxJourneys", value: "-1"),
                URLQueryItem(name: "rtMode", value: "SERVER_DEFAULT"),
            ]
        )
        guard response.errorCode == nil else { throw WatchDepartureError.badResponse }
        let departures = response.departures
            .compactMap { Self.departure(from: $0, stop: stop) }
            .sorted { ($0.displayDepartureDate ?? .distantFuture) < ($1.displayDepartureDate ?? .distantFuture) }
        return SharedDepartureBoard(
            stopId: stop.id,
            departures: departures,
            updatedAt: .now,
            sourceSummary: Self.sourceLabel
        )
    }

    func nearbyStops(around coordinate: CLLocationCoordinate2D) async throws -> [WatchStop] {
        let response: HafasWatchNearbyResponse = try await fetch(
            "location.nearbystops",
            [
                URLQueryItem(name: "originCoordLat", value: String(coordinate.latitude)),
                URLQueryItem(name: "originCoordLong", value: String(coordinate.longitude)),
                URLQueryItem(name: "r", value: String(Self.nearbyRadiusMeters)),
                URLQueryItem(name: "maxNo", value: String(Self.nearbyLimit)),
                URLQueryItem(name: "type", value: "S"),
            ]
        )
        var seen: Set<String> = []
        return response.stops
            .filter { seen.insert($0.name.stationDisplayName).inserted }
            .map { stop in
                WatchStop(
                    id: stop.id,
                    name: stop.name,
                    locality: nil,
                    liveStationID: stop.id,
                    isTramStop: (stop.products ?? 0) == Self.tramProductClass,
                    distanceMeters: stop.distanceMeters
                )
            }
            .sorted { ($0.distanceMeters ?? .max) < ($1.distanceMeters ?? .max) }
    }

    private func fetch<Response: Decodable>(_ path: String, _ items: [URLQueryItem]) async throws -> Response {
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        var components = URLComponents(
            url: proxyURL.appendingPathComponent("atp").appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )
        // The relay adds the access id; ATP still expects the parameter.
        components?.queryItems =
            [URLQueryItem(name: "accessId", value: ""), URLQueryItem(name: "format", value: "json")]
            + items + [URLQueryItem(name: "lang", value: language)]
        guard let url = components?.url else { throw WatchDepartureError.badResponse }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WatchDepartureError.badResponse
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw WatchDepartureError.badResponse
        }
    }

    // MARK: Mapping

    private static let busProductClass = 32
    private static let tramProductClass = 256
    private static let trainProductClasses = 1 | 2 | 4

    /// Maps an ATP row the way the widget does, leaving out arrivals at the
    /// stop the line ends at.
    static func departure(from source: HafasWatchDeparture, stop: WatchStop) -> SharedWidgetDeparture? {
        if source.direction?.identifiesSameStation(as: stop.name) == true { return nil }
        let scheduled = date(source.date, source.time)
        let realtime = date(source.realtimeDate ?? source.date, source.realtimeTime)
        guard scheduled != nil || realtime != nil else { return nil }
        let lineName = source.lineName ?? "Service"
        let destination = source.direction?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let delay = scheduled.flatMap { planned in
            realtime.map { Int(($0.timeIntervalSince(planned) / 60).rounded()) }
        }
        let generatedID = [stop.id, lineName, destination, source.date ?? "", source.time ?? ""]
            .joined(separator: "|")
        return SharedWidgetDeparture(
            id: source.journeyReference ?? generatedID,
            lineName: lineName,
            destination: destination.isEmpty ? "Unknown destination" : destination,
            scheduledDeparture: scheduled,
            realtimeDeparture: realtime,
            delayMinutes: delay,
            platform: source.realtimePlatform ?? source.platform,
            isCancelled: source.cancelled ?? false,
            sourceLabel: sourceLabel,
            lineKind: lineKind(productClass: source.productClass)
        )
    }

    static func lineKind(productClass: Int?) -> LineKind? {
        guard let productClass else { return nil }
        if productClass & busProductClass != 0 { return .bus }
        if productClass & tramProductClass != 0 { return .tram }
        return productClass & trainProductClasses != 0 ? .train : nil
    }

    /// ATP dates and times are local to Luxembourg.
    static func date(_ date: String?, _ time: String?) -> Date? {
        guard let date, let time else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Luxembourg")
        formatter.dateFormat = time.count > 5 ? "yyyy-MM-dd HH:mm:ss" : "yyyy-MM-dd HH:mm"
        return formatter.date(from: "\(date) \(time)")
    }
}

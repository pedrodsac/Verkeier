import Foundation

/// Shared display rules for departure countdowns in the app and widgets.
nonisolated enum SharedDepartureTiming {
    /// Keep a departure visible for the full minute after its departure time.
    static let postDepartureVisibilityInterval: TimeInterval = 60

    /// Whole minutes left until a departure, rounded down, so a countdown
    /// never promises more time than there is: 6 min 45 s shows as 6. The
    /// last minute is 0, which screens show as "Now".
    nonisolated static func countdownMinutes(
        until departureDate: Date,
        from referenceDate: Date
    ) -> Int {
        let seconds = departureDate.timeIntervalSince(referenceDate)
        return max(0, Int(floor(seconds / 60)))
    }

    nonisolated static func isVisible(
        _ departureDate: Date,
        at referenceDate: Date
    ) -> Bool {
        departureDate >= referenceDate.addingTimeInterval(-postDepartureVisibilityInterval)
    }
}

nonisolated enum SharedTransitDataStore {
    static let appGroupIdentifier = "group.dev.pedrocordeiro.Verkeier"
    static let favouriteStopsKey = "FavouriteStopEntities"
    static let trackedDepartureReminderKey = "TrackedDepartureReminder"
    static let favouriteDepartureBoardsKey = "FavouriteDepartureBoards"

    nonisolated static var userDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    nonisolated static func saveFavouriteStops(_ stops: [SharedFavouriteStop]) {
        guard let data = try? JSONEncoder().encode(stops) else { return }
        userDefaults.set(data, forKey: favouriteStopsKey)
        UserDefaults.standard.set(data, forKey: favouriteStopsKey)
    }

    nonisolated static func favouriteStops() -> [SharedFavouriteStop] {
        guard let data = userDefaults.data(forKey: favouriteStopsKey)
                ?? UserDefaults.standard.data(forKey: favouriteStopsKey),
              let stops = try? JSONDecoder().decode([SharedFavouriteStop].self, from: data) else {
            return []
        }

        return stops
    }

    nonisolated static func saveFavouriteDepartureBoard(
        stopId: String,
        departures: [SharedWidgetDeparture],
        updatedAt: Date,
        sourceSummary: String? = nil
    ) {
        var boards = favouriteDepartureBoards()
        boards[stopId] = SharedDepartureBoard(
            stopId: stopId,
            departures: departures,
            updatedAt: updatedAt,
            sourceSummary: sourceSummary
        )
        guard let data = try? JSONEncoder().encode(boards) else { return }
        userDefaults.set(data, forKey: favouriteDepartureBoardsKey)
        UserDefaults.standard.set(data, forKey: favouriteDepartureBoardsKey)
    }

    nonisolated static func favouriteDepartureBoards() -> [String: SharedDepartureBoard] {
        guard let data = userDefaults.data(forKey: favouriteDepartureBoardsKey)
                ?? UserDefaults.standard.data(forKey: favouriteDepartureBoardsKey),
              let boards = try? JSONDecoder().decode([String: SharedDepartureBoard].self, from: data) else {
            return [:]
        }
        return boards
    }

    nonisolated static func removeFavouriteDepartureBoard(stopId: String) {
        var boards = favouriteDepartureBoards()
        boards.removeValue(forKey: stopId)
        guard let data = try? JSONEncoder().encode(boards) else { return }
        userDefaults.set(data, forKey: favouriteDepartureBoardsKey)
        UserDefaults.standard.set(data, forKey: favouriteDepartureBoardsKey)
    }

    nonisolated static func saveTrackedReminder(_ reminder: SharedTrackedDepartureReminder?) {
        guard let reminder else {
            userDefaults.removeObject(forKey: trackedDepartureReminderKey)
            UserDefaults.standard.removeObject(forKey: trackedDepartureReminderKey)
            return
        }

        guard let data = try? JSONEncoder().encode(reminder) else { return }
        userDefaults.set(data, forKey: trackedDepartureReminderKey)
        UserDefaults.standard.set(data, forKey: trackedDepartureReminderKey)
    }

    nonisolated static func trackedReminder() -> SharedTrackedDepartureReminder? {
        guard let data = userDefaults.data(forKey: trackedDepartureReminderKey)
                ?? UserDefaults.standard.data(forKey: trackedDepartureReminderKey),
              let reminder = try? JSONDecoder().decode(SharedTrackedDepartureReminder.self, from: data) else {
            return nil
        }

        return reminder
    }
}

struct SharedDepartureBoard: Codable, Hashable, Sendable {
    let stopId: String
    let departures: [SharedWidgetDeparture]
    let updatedAt: Date
    /// Human-readable provenance such as "mobiliteit.lu OpenAPI" or "GTFS".
    /// Optional to preserve boards written by older app releases.
    let sourceSummary: String?
}

struct SharedWidgetDeparture: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let lineName: String
    let destination: String
    let scheduledDeparture: Date?
    let realtimeDeparture: Date?
    let delayMinutes: Int?
    let platform: String?
    let isCancelled: Bool
    /// The source for this individual row. A board can contain a scheduled
    /// fallback after a failed live refresh, so provenance lives on the row too.
    let sourceLabel: String?
    /// The vehicle kind, when the app knew the mode. Optional to preserve
    /// boards written by older app releases.
    var lineKind: LineKind? = nil

    nonisolated var displayDestination: String {
        destination.headsignDisplayName(isTram: lineKind == .tram)
    }

    nonisolated var displayDepartureDate: Date? { realtimeDeparture ?? scheduledDeparture }
}

nonisolated struct SharedFavouriteStop: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let locality: String?
    var isTramStop: Bool? = nil
    /// The ATP station identifier the widget fetches live departures with.
    /// Absent for stops the app has to resolve by name and location, and in
    /// favourites written by older app releases.
    var liveStationID: String? = nil
    let platformIds: [String]
    /// Opaque, app-owned filter payload. Older widgets can safely ignore it.
    let boardFilterData: Data?

    /// The stop name without a locality prefix that is already presented as
    /// separate context in compact surfaces such as the departures widget.
    nonisolated var displayName: String {
        let cleanedName = name.stationDisplayName
        let trimmedName = cleanedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let locality = locality?.trimmingCharacters(in: .whitespacesAndNewlines),
              !locality.isEmpty,
              trimmedName.count > locality.count + 1 else {
            return cleanedName
        }

        let prefix = "\(locality),"
        guard trimmedName.prefix(prefix.count).caseInsensitiveCompare(prefix) == .orderedSame else {
            return cleanedName
        }

        let strippedName = trimmedName.dropFirst(prefix.count)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return strippedName.isEmpty ? cleanedName : String(strippedName)
    }

    nonisolated init(
        id: String,
        name: String,
        locality: String?,
        platformIds: [String]? = nil,
        boardFilterData: Data? = nil
    ) {
        self.id = id
        self.name = name.stationDisplayName
        self.locality = locality
        self.platformIds = Self.normalizedPlatformIds(platformIds, fallbackId: id)
        self.boardFilterData = boardFilterData
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case locality
        case isTramStop
        case liveStationID
        case platformIds
        case boardFilterData
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)

        self.id = id
        name = try container.decode(String.self, forKey: .name).stationDisplayName
        locality = try container.decodeIfPresent(String.self, forKey: .locality)
        isTramStop = try container.decodeIfPresent(Bool.self, forKey: .isTramStop)
        liveStationID = try container.decodeIfPresent(String.self, forKey: .liveStationID)
        platformIds = Self.normalizedPlatformIds(
            try container.decodeIfPresent([String].self, forKey: .platformIds),
            fallbackId: id
        )
        boardFilterData = try container.decodeIfPresent(Data.self, forKey: .boardFilterData)
    }

    private nonisolated static func normalizedPlatformIds(_ ids: [String]?, fallbackId: String) -> [String] {
        let normalized = (ids ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var seen: Set<String> = []
        let unique = normalized.filter { seen.insert($0).inserted }
        return unique.isEmpty ? [fallbackId] : unique
    }
}

struct SharedTrackedDepartureReminder: Codable, Hashable, Sendable {
    let departureId: String
    let stopId: String
    let stopName: String
    let lineName: String
    let destination: String
    let scheduledDeparture: Date?
    let realtimeDeparture: Date?
    let delayMinutes: Int?
    let isCancelled: Bool
    let leadTimeMinutes: Int
    let notifiedDelayMinutes: Int?
    let didNotifyCancellation: Bool
    let lastUpdated: Date

    private enum CodingKeys: String, CodingKey {
        case departureId
        case stopId
        case stopName
        case lineName
        case destination
        case scheduledDeparture
        case realtimeDeparture
        case delayMinutes
        case isCancelled
        case leadTimeMinutes
        case notifiedDelayMinutes
        case didNotifyCancellation
        case lastUpdated
    }

    nonisolated init(
        departureId: String,
        stopId: String,
        stopName: String,
        lineName: String,
        destination: String,
        scheduledDeparture: Date?,
        realtimeDeparture: Date?,
        delayMinutes: Int?,
        isCancelled: Bool,
        leadTimeMinutes: Int,
        notifiedDelayMinutes: Int? = nil,
        didNotifyCancellation: Bool = false,
        lastUpdated: Date
    ) {
        self.departureId = departureId
        self.stopId = stopId
        self.stopName = stopName.stationDisplayName
        self.lineName = lineName
        self.destination = destination
        self.scheduledDeparture = scheduledDeparture
        self.realtimeDeparture = realtimeDeparture
        self.delayMinutes = delayMinutes
        self.isCancelled = isCancelled
        self.leadTimeMinutes = leadTimeMinutes
        self.notifiedDelayMinutes = notifiedDelayMinutes
        self.didNotifyCancellation = didNotifyCancellation
        self.lastUpdated = lastUpdated
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        departureId = try container.decode(String.self, forKey: .departureId)
        stopId = try container.decode(String.self, forKey: .stopId)
        stopName = try container.decode(String.self, forKey: .stopName).stationDisplayName
        lineName = try container.decode(String.self, forKey: .lineName)
        destination = try container.decode(String.self, forKey: .destination)
        scheduledDeparture = try container.decodeIfPresent(Date.self, forKey: .scheduledDeparture)
        realtimeDeparture = try container.decodeIfPresent(Date.self, forKey: .realtimeDeparture)
        delayMinutes = try container.decodeIfPresent(Int.self, forKey: .delayMinutes)
        isCancelled = try container.decode(Bool.self, forKey: .isCancelled)
        leadTimeMinutes = try container.decode(Int.self, forKey: .leadTimeMinutes)
        notifiedDelayMinutes = try container.decodeIfPresent(Int.self, forKey: .notifiedDelayMinutes)
        didNotifyCancellation = try container.decode(Bool.self, forKey: .didNotifyCancellation)
        lastUpdated = try container.decode(Date.self, forKey: .lastUpdated)
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(departureId, forKey: .departureId)
        try container.encode(stopId, forKey: .stopId)
        try container.encode(stopName, forKey: .stopName)
        try container.encode(lineName, forKey: .lineName)
        try container.encode(destination, forKey: .destination)
        try container.encodeIfPresent(scheduledDeparture, forKey: .scheduledDeparture)
        try container.encodeIfPresent(realtimeDeparture, forKey: .realtimeDeparture)
        try container.encodeIfPresent(delayMinutes, forKey: .delayMinutes)
        try container.encode(isCancelled, forKey: .isCancelled)
        try container.encode(leadTimeMinutes, forKey: .leadTimeMinutes)
        try container.encodeIfPresent(notifiedDelayMinutes, forKey: .notifiedDelayMinutes)
        try container.encode(didNotifyCancellation, forKey: .didNotifyCancellation)
        try container.encode(lastUpdated, forKey: .lastUpdated)
    }
}

#if !os(watchOS)
nonisolated enum TransitDeepLink: Equatable, Sendable {
    case showNearbyStops
    case openStop(id: String)
    case showDepartures(stopId: String)
    case planRoute(destinationName: String)
    case openScreen(TransitScreen)
    /// The trip under way, from its Live Activity.
    case openNavigation

    static let scheme = "verkeier"

    init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }

        switch url.host() {
        case "nearby":
            self = .showNearbyStops
        case "stop":
            guard let id = Self.queryValue("id", in: url) else { return nil }
            self = .openStop(id: id)
        case "departures":
            guard let id = Self.queryValue("id", in: url) else { return nil }
            self = .showDepartures(stopId: id)
        case "route":
            guard let destination = Self.queryValue("destination", in: url) else { return nil }
            self = .planRoute(destinationName: destination)
        case "open":
            guard let screen = Self.queryValue("screen", in: url).flatMap(TransitScreen.init(rawValue:)) else {
                return nil
            }
            self = .openScreen(screen)
        case "navigation":
            self = .openNavigation
        default:
            return nil
        }
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme

        switch self {
        case .showNearbyStops:
            components.host = "nearby"
        case .openStop(let id):
            components.host = "stop"
            components.queryItems = [URLQueryItem(name: "id", value: id)]
        case .showDepartures(let stopId):
            components.host = "departures"
            components.queryItems = [URLQueryItem(name: "id", value: stopId)]
        case .planRoute(let destinationName):
            components.host = "route"
            components.queryItems = [URLQueryItem(name: "destination", value: destinationName)]
        case .openScreen(let screen):
            components.host = "open"
            components.queryItems = [URLQueryItem(name: "screen", value: screen.rawValue)]
        case .openNavigation:
            components.host = "navigation"
        }

        return components.url ?? URL(string: "\(Self.scheme)://nearby")!
    }

    private static func queryValue(_ name: String, in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first { $0.name == name }?
            .value
    }
}
#endif

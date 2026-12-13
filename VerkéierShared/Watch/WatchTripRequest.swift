import Foundation

/// The watch asking iPhone to plan a route from the wrist's location to a
/// favourite stop and start it. Routing needs the timetable on iPhone, so the
/// watch only sends where it is and where it is going.
nonisolated struct WatchTripRequest: Codable, Hashable, Sendable {
    /// The message key. Never rename it: older builds read it.
    static let messageKey = "verkeier.trip.v1"

    /// The favourite stop's id, as iPhone sent it in ``WatchSyncPayload``.
    let stopID: String
    let latitude: Double
    let longitude: Double

    /// The request as a WatchConnectivity message.
    func message() throws -> [String: Any] {
        [Self.messageKey: try JSONEncoder().encode(self)]
    }

    /// Reads a request from a received message; `nil` when it holds none.
    init?(message: [String: Any]) {
        guard let data = message[Self.messageKey] as? Data,
            let request = try? JSONDecoder().decode(Self.self, from: data)
        else { return nil }
        self = request
    }

    init(stopID: String, latitude: Double, longitude: Double) {
        self.stopID = stopID
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// iPhone's answer to a ``WatchTripRequest``.
nonisolated enum WatchTripReply: Codable, Hashable, Sendable {
    /// The route iPhone planned and started. It also arrives in the next
    /// ``WatchSyncPayload``.
    case started(WatchRoute)
    /// No route was started; the message says why, for the rider.
    case failed(String)

    /// The reply key. Never rename it: older builds read it.
    static let messageKey = "verkeier.trip.reply.v1"

    /// The reply as a WatchConnectivity message.
    func message() -> [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [Self.messageKey: data]
    }

    /// Reads a reply; `nil` when the message holds none this build can read.
    init?(message: [String: Any]) {
        guard let data = message[Self.messageKey] as? Data,
            let reply = try? JSONDecoder().decode(Self.self, from: data)
        else { return nil }
        self = reply
    }
}

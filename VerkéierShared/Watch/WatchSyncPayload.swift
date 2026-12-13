import Foundation

/// Everything iPhone tells Apple Watch: the rider's favourite stops and the
/// route they started. Sent as WatchConnectivity application context, so the
/// watch always holds the latest copy, also after a relaunch.
nonisolated struct WatchSyncPayload: Codable, Hashable, Sendable {
    /// The application-context key. Never rename it: older watch builds read it.
    static let contextKey = "verkeier.sync.v1"

    var favourites: [SharedFavouriteStop]
    var route: WatchRoute?

    init(favourites: [SharedFavouriteStop], route: WatchRoute?) {
        self.favourites = favourites
        self.route = route
    }

    /// The payload as a WatchConnectivity application context.
    func applicationContext() throws -> [String: Any] {
        [Self.contextKey: try JSONEncoder().encode(self)]
    }

    /// Reads a payload from a received application context; `nil` when it
    /// holds none or one this build cannot read.
    init?(applicationContext: [String: Any]) {
        guard let data = applicationContext[Self.contextKey] as? Data,
            let payload = try? JSONDecoder().decode(Self.self, from: data)
        else { return nil }
        self = payload
    }
}

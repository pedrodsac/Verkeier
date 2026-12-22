import CoreSpotlight
import Foundation

struct TransitIntentHandoffStore {
    nonisolated(unsafe) let defaults: UserDefaults

    nonisolated static let shared = TransitIntentHandoffStore(
        defaults: UserDefaults(suiteName: SharedTransitDataStore.appGroupIdentifier) ?? .standard
    )

    nonisolated func save<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    nonisolated func consume<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        // Remove the value even when it cannot be read, so one written by
        // another app version is not kept forever.
        defaults.removeObject(forKey: key)
        return try? JSONDecoder().decode(type, from: data)
    }
}

/// What an intent, link, control or Spotlight result asks the app to show.
///
/// The system brings the app forward before an opening intent performs, so
/// saving one also posts ``didSaveNotification`` for a map that is already on
/// screen. A map that appears later reads it with ``consumePending(from:)``.
nonisolated enum TransitIntentHandoff: Codable, Equatable, Sendable {
    case showNearbyStops
    /// Any stop the app knows, not only a favourite. The name is kept because
    /// saved handoffs are encoded with it.
    case openFavouriteStop(stopId: String)
    case planRoute(destinationName: String)
    case openScreen(TransitScreen)
    case search(query: String)
    case planRouteToStop(stopId: String)
    case openCommute(id: String)
    /// A calendar commute reminder: plan to the event's place, arriving in time.
    case planRouteArrivingBy(name: String, latitude: Double, longitude: Double, arriveBy: Date)
    case openNavigation

    /// Posted in the process that saved a handoff.
    static let didSaveNotification = Notification.Name("TransitIntentHandoffDidSave")

    private static let defaultsKey = "TransitIntentHandoff"

    static func save(
        _ handoff: TransitIntentHandoff,
        store: TransitIntentHandoffStore = .shared
    ) {
        store.save(handoff, forKey: defaultsKey)
        NotificationCenter.default.post(name: didSaveNotification, object: nil)
    }

    static func consumePending(
        from store: TransitIntentHandoffStore = .shared
    ) -> TransitIntentHandoff? {
        store.consume(TransitIntentHandoff.self, forKey: defaultsKey)
    }

    init(_ deepLink: TransitDeepLink) {
        switch deepLink {
        case .showNearbyStops:
            self = .showNearbyStops
        // Widgets and the departure Live Activity link to a stop's departures.
        // Tapping them must not start tracking another departure.
        case .openStop(let id), .showDepartures(let id):
            self = .openFavouriteStop(stopId: id)
        case .planRoute(let destinationName):
            self = .planRoute(destinationName: destinationName)
        case .openScreen(let screen):
            self = .openScreen(screen)
        case .openNavigation:
            self = .openNavigation
        }
    }

    init?(url: URL) {
        guard let deepLink = TransitDeepLink(url: url) else { return nil }
        self.init(deepLink)
    }

    /// The favourite stop a Spotlight result indexed by an older release opens.
    init?(spotlightActivity activity: NSUserActivity) {
        guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
            identifier.hasPrefix("stop.")
        else { return nil }
        self = .openFavouriteStop(stopId: String(identifier.dropFirst("stop.".count)))
    }
}

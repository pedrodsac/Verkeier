import Foundation

/// Stops the app can look up by identifier alone.
///
/// Siri, Shortcuts and Spotlight keep only a stop's identifier, and the
/// timetable has no lookup by identifier. So the stops an intent found by name
/// are remembered here, beside the stops the rider opened recently.
struct KnownStopStore {
    private static let key = "KnownIntentStops"
    private static let limit = 60

    nonisolated(unsafe) private let defaults: UserDefaults

    nonisolated static let shared = KnownStopStore(defaults: SharedTransitDataStore.userDefaults)

    nonisolated init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Recently opened stops, newest first. Addresses and places are left out:
    /// they have no departures.
    var recentStops: [Stop] {
        RoutePlannerStore(defaults: defaults).recentStops().filter { $0.dataSource != .mapKit }
    }

    func stop(withID id: String) -> Stop? {
        recentStops.first { $0.id == id } ?? remembered().first { $0.id == id }
    }

    /// Remembers `stops`, dropping the ones used longest ago.
    func remember(_ stops: [Stop]) {
        let ids = Set(stops.map(\.id))
        let updated = stops + remembered().filter { !ids.contains($0.id) }
        guard let data = try? JSONEncoder().encode(Array(updated.prefix(Self.limit))) else { return }
        defaults.set(data, forKey: Self.key)
    }

    func clearAll() {
        defaults.removeObject(forKey: Self.key)
    }

    private func remembered() -> [Stop] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([Stop].self, from: data)) ?? []
    }
}

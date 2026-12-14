import Foundation

/// Saves calendar commute reminder settings and state between launches.
///
/// Small JSON values in `UserDefaults`; nothing here is shared with widgets.
nonisolated final class CommuteReminderStore: @unchecked Sendable {
    /// UserDefaults is thread-safe.
    private let defaults: UserDefaults

    static let shared = CommuteReminderStore()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var settings: CommuteReminderSettings {
        get { read(CommuteReminderSettings.self, Keys.settings) ?? CommuteReminderSettings() }
        set { write(newValue, Keys.settings) }
    }

    /// The occurrence the current notifications belong to.
    var record: CommuteReminderRecord? {
        get { read(CommuteReminderRecord.self, Keys.record) }
        set { write(newValue, Keys.record) }
    }

    /// Occurrences the user said they are not going to.
    var suppressedEventKeys: Set<String> {
        get { read(Set<String>.self, Keys.suppressed) ?? [] }
        set { write(newValue, Keys.suppressed) }
    }

    /// The last origin seen in the foreground, used when there is no fresh fix.
    var lastOrigin: StoredOrigin? {
        get { read(StoredOrigin.self, Keys.lastOrigin) }
        set { write(newValue, Keys.lastOrigin) }
    }

    /// How long "no usable place" is remembered. Places found are kept, but a
    /// miss is retried later: geocoding and the timetable change.
    static let noPlaceLifetime: TimeInterval = 24 * 3_600

    func cachedDestination(for locationText: String, now: Date = Date()) -> CachedDestination? {
        guard let cached = geocodeCache[Self.cacheKey(locationText)] else { return nil }
        if cached.destination == nil, now.timeIntervalSince(cached.savedAt) >= Self.noPlaceLifetime {
            return nil
        }
        return cached
    }

    func cacheDestination(_ destination: CommuteDestination?, for locationText: String) {
        var cache = geocodeCache
        cache[Self.cacheKey(locationText)] = CachedDestination(destination: destination)
        // Keep the newest entries only: location texts repeat, but not forever.
        if cache.count > 100 {
            let oldest = cache.sorted { $0.value.savedAt < $1.value.savedAt }.prefix(cache.count - 100)
            for (key, _) in oldest { cache.removeValue(forKey: key) }
        }
        geocodeCache = cache
    }

    func suppress(eventKey: String) {
        var keys = suppressedEventKeys
        keys.insert(eventKey)
        suppressedEventKeys = keys
    }

    /// Forget suppressions for occurrences that have passed.
    func pruneSuppressions(keeping liveKeys: Set<String>) {
        let kept = suppressedEventKeys.intersection(liveKeys)
        if kept != suppressedEventKeys { suppressedEventKeys = kept }
    }

    private var geocodeCache: [String: CachedDestination] {
        get { read([String: CachedDestination].self, Keys.geocodeCache) ?? [:] }
        set { write(newValue, Keys.geocodeCache) }
    }

    private static func cacheKey(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func write<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }

    private enum Keys {
        static let settings = "CommuteReminder.settings"
        static let record = "CommuteReminder.record"
        static let suppressed = "CommuteReminder.suppressed"
        static let lastOrigin = "CommuteReminder.lastOrigin"
        static let geocodeCache = "CommuteReminder.geocodeCache"
    }
}

/// A geocoding result, including "no usable place", so it is not repeated.
nonisolated struct CachedDestination: Codable, Hashable, Sendable {
    let destination: CommuteDestination?
    var savedAt = Date()
}

nonisolated struct StoredOrigin: Codable, Hashable, Sendable {
    let latitude: Double
    let longitude: Double
    let savedAt: Date

    var locationPoint: LocationPoint {
        LocationPoint(name: "Current Location", latitude: latitude, longitude: longitude)
    }
}

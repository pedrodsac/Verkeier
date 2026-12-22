import Foundation

/// Keeps the trip under way in one file, so guidance goes on after the app was
/// closed. The file can be read while the phone is locked, once it has been
/// unlocked after a restart.
nonisolated struct NavigationTripStore: Sendable {
    let url: URL

    static let standard = NavigationTripStore(
        url: URL.applicationSupportDirectory.appending(path: "Navigation/trip.json")
    )

    func save(_ state: NavigationState) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(state)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Nil when there is none, or when another version of the app wrote it.
    func load() -> NavigationState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(NavigationState.self, from: data)
    }

    func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}

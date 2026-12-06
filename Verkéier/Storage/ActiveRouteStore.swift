import Foundation

/// Keeps the active route across launches as one JSON file.
nonisolated struct ActiveRouteStore: Sendable {
    let fileURL: URL

    static let shared = ActiveRouteStore(
        directory: URL.applicationSupportDirectory.appending(path: "ActiveRoute", directoryHint: .isDirectory)
    )

    init(directory: URL) {
        fileURL = directory.appending(path: "active-route.json")
    }

    /// The saved route, unless it has already ended at `now`.
    func load(now: Date = .now) -> ActiveRoute? {
        guard let data = try? Data(contentsOf: fileURL),
            let route = try? JSONDecoder().decode(ActiveRoute.self, from: data)
        else { return nil }
        guard !route.hasEnded(at: now) else {
            clear()
            return nil
        }
        return route
    }

    func save(_ route: ActiveRoute) {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try JSONEncoder().encode(route).write(
                to: fileURL,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            // Losing the saved copy only means the route is not restored on relaunch.
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

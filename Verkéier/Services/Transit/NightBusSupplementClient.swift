import Foundation

/// Describes the Late Night Bus supplement the relay builds from ATP
/// departure boards (see `docs/LATE_NIGHT_BUS.md`). The commune-run `LNB`
/// lines are missing from the national GTFS feed; the supplement is a small
/// GTFS archive with only those lines, imported beside the national feed.
nonisolated struct NightBusSupplementInfo: Codable, Equatable, Sendable {
    /// Changes whenever the archive's content changes.
    let version: String
    let generatedAt: String
    /// The first and last service nights covered, as `yyyy-MM-dd`.
    let firstNight: String?
    let lastNight: String?
    let lines: [String]
    let trips: Int
}

/// Fetches the night-bus supplement from the relay's `/supplement/` routes.
nonisolated struct NightBusSupplementClient: Sendable {
    let baseURL: URL
    let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    var metadataURL: URL { baseURL.appending(path: "supplement/night-bus.json") }
    var archiveURL: URL { baseURL.appending(path: "supplement/night-bus.zip") }

    /// The supplement currently published, or nil when the relay has none yet
    /// (404) or is not set up for it (503).
    func latest() async throws -> NightBusSupplementInfo? {
        let (data, response) = try await session.data(from: metadataURL)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 || status == 503 { return nil }
        guard (200..<300).contains(status) else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(NightBusSupplementInfo.self, from: data)
    }

    /// Downloads the archive to a temporary file the caller must remove.
    func downloadArchive() async throws -> URL {
        let (temporaryURL, response) = try await session.download(from: archiveURL)
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw URLError(.badServerResponse)
        }
        return temporaryURL
    }
}

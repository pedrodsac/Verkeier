import Foundation
import MobiliteitKit

/// Imports the Late Night Bus supplement beside the national feed.
///
/// The national archive is kept after installation so that a new supplement,
/// published daily by the relay, needs only a re-import and not another
/// download of the national feed. The supplement is optional: when it cannot
/// be fetched or imported the national feed is installed on its own.
extension MobiliteitGTFSService {
    nonisolated static func nationalArchiveURL(in directory: URL) -> URL {
        directory.appendingPathComponent("national-gtfs.zip")
    }

    /// Moves a downloaded national archive to where it is kept, returning where it now is.
    /// When it cannot be kept the temporary file is returned and left to the system.
    nonisolated static func keepNationalArchive(_ downloadedURL: URL, in directory: URL) -> URL {
        let destination = nationalArchiveURL(in: directory)
        let manager = FileManager.default
        do {
            if manager.fileExists(atPath: destination.path) {
                _ = try manager.replaceItemAt(destination, withItemAt: downloadedURL)
            } else {
                try manager.moveItem(at: downloadedURL, to: destination)
            }
            return destination
        } catch {
            debugLog("Could not keep the national archive: \(error). The next supplement will download it again.")
            return downloadedURL
        }
    }

    nonisolated static func latestSupplement(using client: NightBusSupplementClient?) async -> NightBusSupplementInfo? {
        guard let client else { return nil }
        do {
            let supplement = try await client.latest()
            debugLog(
                "Night-bus supplement: \(supplement.map { "\($0.version), \($0.trips) trips through \($0.lastNight ?? "?")" } ?? "none published")"
            )
            return supplement
        } catch {
            debugLog("Night-bus supplement check failed: \(error)")
            return nil
        }
    }

    /// Installs the national archive with the supplement when it downloads and
    /// imports cleanly, otherwise without it. Returns the supplement that was imported.
    nonisolated static func install(
        archiveAt archiveURL: URL,
        supplement: NightBusSupplementInfo?,
        client: NightBusSupplementClient?,
        databaseAt databaseURL: URL,
        generation: Int
    ) async throws -> (FeedInfo, NightBusSupplementInfo?) {
        if let supplement, let client {
            do {
                let supplementURL = try await client.downloadArchive()
                defer { try? FileManager.default.removeItem(at: supplementURL) }
                let info = try await GTFSArchiveInstaller.install(
                    archiveAt: archiveURL,
                    supplementalArchivesAt: [supplementURL],
                    databaseAt: databaseURL,
                    generation: generation
                )
                return (info, supplement)
            } catch {
                debugLog("Night-bus supplement skipped: \(error)")
            }
        }
        let info = try await GTFSArchiveInstaller.install(
            archiveAt: archiveURL,
            databaseAt: databaseURL,
            generation: generation
        )
        return (info, nil)
    }
}

import Foundation
import MobiliteitKit

/// Downloads a GTFS archive to a temporary file and reports how much has arrived.
/// MobilitéitKit's own `downloadAndInstall` reports no progress, so the app
/// downloads here and hands the file to `GTFSArchiveInstaller.install`.
nonisolated enum GTFSArchiveDownloader {
    /// Returns a temporary file the caller must remove. `progress` receives a
    /// 0...1 fraction, or nil while the server has not said how large the archive is.
    static func download(
        from url: URL,
        session: URLSession,
        progress: @escaping @Sendable (Double?) -> Void
    ) async throws -> URL {
        let observer = TaskProgressObserver(report: progress)
        let (temporaryURL, response) = try await session.download(for: URLRequest(url: url), delegate: observer)
        observer.stop()
        if let response = response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw GTFSArchiveError.downloadFailed(statusCode: response.statusCode)
        }
        return temporaryURL
    }
}

/// Watches the download task's `Progress` and reports whole-percent changes only.
private final class TaskProgressObserver: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let report: @Sendable (Double?) -> Void
    private let lock = NSLock()
    private var observation: NSKeyValueObservation?
    private var lastPercent: Int?

    init(report: @escaping @Sendable (Double?) -> Void) {
        self.report = report
    }

    func urlSession(_: URLSession, didCreateTask task: URLSessionTask) {
        let observation = task.progress.observe(\.fractionCompleted) { [weak self, weak task] _, _ in
            guard let self, let task else { return }
            self.update(received: task.countOfBytesReceived, expected: task.countOfBytesExpectedToReceive)
        }
        lock.withLock { self.observation = observation }
    }

    func stop() {
        lock.withLock {
            observation?.invalidate()
            observation = nil
        }
    }

    private func update(received: Int64, expected: Int64) {
        let fraction = expected > 0 ? min(1, Double(received) / Double(expected)) : nil
        let percent = fraction.map { Int($0 * 100) } ?? -1
        let changed = lock.withLock {
            guard percent != lastPercent else { return false }
            lastPercent = percent
            return true
        }
        if changed { report(fraction) }
    }
}

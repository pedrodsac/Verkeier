#if DEBUG
import Foundation

/// The field test recordings on this phone. They hold positions, so they stay
/// out of backups and leave the phone only when shared.
nonisolated struct NavigationTestStore: Sendable {
    static let standard = NavigationTestStore(
        directory: URL.applicationSupportDirectory.appending(path: "NavigationTests", directoryHint: .isDirectory)
    )

    let directory: URL

    func url(recordingID: String) -> URL {
        directory.appending(path: "\(recordingID).jsonl")
    }

    /// Makes room for a recording and returns its identifier, its start time.
    func prepareRecording(at date: Date = .now) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var directory = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return date.formatted(
            .verbatim(
                "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
                locale: Locale(identifier: "en_US_POSIX"),
                timeZone: .current,
                calendar: Calendar(identifier: .gregorian)
            )
        )
    }

    func append(_ record: NavigationTestRecord, recordingID: String) throws {
        try NavigationTestLogFile.append([record], to: url(recordingID: recordingID))
    }

    /// Newest first.
    func recordingIDs() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "jsonl" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted(by: >)
    }

    func records(recordingID: String) throws -> [NavigationTestRecord] {
        try NavigationTestLogFile.records(in: url(recordingID: recordingID))
    }

    /// Moves what the widget extension drew into the recording.
    func collectDrawnUpdates(recordingID: String, from drawLog: URL?) throws {
        guard let drawLog, FileManager.default.fileExists(atPath: drawLog.path(percentEncoded: false)) else { return }
        try NavigationTestLogFile.append(
            NavigationTestLogFile.records(in: drawLog),
            to: url(recordingID: recordingID)
        )
        try FileManager.default.removeItem(at: drawLog)
    }

    func delete(recordingID: String) throws {
        try FileManager.default.removeItem(at: url(recordingID: recordingID))
    }

    /// Writes the copy to share, and returns where it is.
    func export(recordingID: String, hidingEnds: Bool) throws -> URL {
        let records = try records(recordingID: recordingID)
        let copy = URL.temporaryDirectory.appending(path: "verkeier-navigation-test-\(recordingID).jsonl")
        try? FileManager.default.removeItem(at: copy)
        try NavigationTestLogFile.append(hidingEnds ? NavigationTestExport.hidingEnds(of: records) : records, to: copy)
        return copy
    }
}
#endif

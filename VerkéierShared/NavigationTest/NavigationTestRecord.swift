#if DEBUG && os(iOS)
import Foundation

/// One line of a navigation field test. The app writes most of them; the widget
/// extension writes `drawn` each time iOS asks it to draw an update.
nonisolated struct NavigationTestRecord: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case start, movement, location, sent, drawn, alert, mark, battery, problem, stop
    }

    /// Where a Live Activity update was drawn.
    enum Surface: String, Codable, Sendable {
        case lockScreen
        case island
        /// Apple Watch and CarPlay.
        case small
    }

    let kind: Kind
    /// When it happened. For a location, when the app received it.
    let time: Date

    // Location
    var fixTime: Date?
    var latitude: Double?
    var longitude: Double?
    var accuracy: Double?
    var altitude: Double?
    var speed: Double?
    var speedAccuracy: Double?
    var course: Double?
    var courseAccuracy: Double?

    // Live Activity
    var sequence: Int?
    var interval: Int?
    /// How long the update call took to return, in seconds.
    var callDuration: Double?
    var surface: Surface?
    /// iOS is sending Apple Watch only the updates that alert.
    var isReduced: Bool?

    // Phone
    var isLocked: Bool?
    var battery: Double?
    var isCharging: Bool?
    var isLowPower: Bool?

    /// The way of travelling, or what went wrong.
    var note: String?

    init(_ kind: Kind, at time: Date = .now) {
        self.kind = kind
        self.time = time
    }
}

/// A text file with one JSON record per line, so a test that is cut short keeps
/// everything written before.
nonisolated enum NavigationTestLogFile {
    /// Adds records at the end. One write per call, in append mode, so the app
    /// and the widget extension can never overwrite each other.
    static func append(_ records: [NavigationTestRecord], to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = .sortedKeys
        var data = Data()
        for record in records {
            data.append(try encoder.encode(record))
            data.append(0x0A)
        }
        let descriptor = open(url.path(percentEncoded: false), O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try handle.write(contentsOf: data)
        try handle.close()
    }

    /// Reads every complete record. A last line cut off by a crash is skipped.
    static func records(in url: URL) throws -> [NavigationTestRecord] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try Data(contentsOf: url)
            .split(separator: 0x0A)
            .compactMap { try? decoder.decode(NavigationTestRecord.self, from: Data($0)) }
    }
}

/// What the widget extension drew, kept in the shared container until the app
/// adds it to the recording.
nonisolated enum NavigationTestDrawLog {
    static func url(recordingID: String) -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedTransitDataStore.appGroupIdentifier)?
            .appending(path: "navigation-test-\(recordingID).jsonl")
    }

    static func record(
        _ state: NavigationTestActivityAttributes.ContentState,
        recordingID: String,
        surface: NavigationTestRecord.Surface,
        isReduced: Bool? = nil
    ) {
        guard let url = url(recordingID: recordingID) else { return }
        var record = NavigationTestRecord(.drawn)
        record.sequence = state.sequence
        record.interval = state.intervalSeconds
        record.surface = surface
        record.isReduced = isReduced
        try? NavigationTestLogFile.append([record], to: url)
    }
}
#endif

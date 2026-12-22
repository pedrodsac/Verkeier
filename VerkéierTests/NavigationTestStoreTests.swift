#if DEBUG
import Foundation
import Testing

@testable import Verkeier

struct NavigationTestStoreTests {
    private let store = NavigationTestStore(
        directory: URL.temporaryDirectory.appending(path: "navigation-test-\(UUID().uuidString)")
    )

    @Test func recordsSurviveWritingAndReading() throws {
        let id = try store.prepareRecording()
        var location = NavigationTestRecord(.location, at: Date(timeIntervalSince1970: 1_797_900_000.25))
        location.latitude = 49.6
        location.longitude = 6.13
        location.accuracy = 4.7
        try store.append(location, recordingID: id)
        try store.append(NavigationTestRecord(.stop, at: Date(timeIntervalSince1970: 1_797_900_060)), recordingID: id)

        let records = try store.records(recordingID: id)
        #expect(records.map(\.kind) == [.location, .stop])
        #expect(records.first == location)
        #expect(store.recordingIDs() == [id])
        try FileManager.default.removeItem(at: store.directory)
    }

    @Test func lineCutOffByACrashIsSkipped() throws {
        let id = try store.prepareRecording()
        try store.append(NavigationTestRecord(.start), recordingID: id)
        let handle = try FileHandle(forWritingTo: store.url(recordingID: id))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"kind":"sent","ti"#.utf8))
        try handle.close()

        #expect(try store.records(recordingID: id).map(\.kind) == [.start])
        try FileManager.default.removeItem(at: store.directory)
    }

    @Test func drawnUpdatesMoveIntoTheRecordingOnce() throws {
        let id = try store.prepareRecording()
        try store.append(NavigationTestRecord(.start), recordingID: id)
        let drawLog = store.directory.appending(path: "drawn.log")
        try NavigationTestLogFile.append([NavigationTestRecord(.drawn)], to: drawLog)

        try store.collectDrawnUpdates(recordingID: id, from: drawLog)
        try store.collectDrawnUpdates(recordingID: id, from: drawLog)
        #expect(try store.records(recordingID: id).map(\.kind) == [.start, .drawn])
        try FileManager.default.removeItem(at: store.directory)
    }

    @Test func sharedCopyLeavesOutPositionsNearBothEnds() throws {
        let id = try store.prepareRecording()
        // A walk north, about 111 m between positions, that passes home again.
        let latitudes = [49.600, 49.601, 49.602, 49.603, 49.604, 49.605, 49.601, 49.606]
        for latitude in latitudes {
            var location = NavigationTestRecord(.location)
            location.latitude = latitude
            location.longitude = 6.13
            try store.append(location, recordingID: id)
        }
        try store.append(NavigationTestRecord(.stop), recordingID: id)

        let hidden = try NavigationTestLogFile.records(in: store.export(recordingID: id, hidingEnds: true))
        #expect(hidden.compactMap(\.latitude) == [49.602, 49.603, 49.604])
        #expect(hidden.last?.kind == .stop)

        let whole = try NavigationTestLogFile.records(in: store.export(recordingID: id, hidingEnds: false))
        #expect(whole.compactMap(\.latitude) == latitudes)
        try FileManager.default.removeItem(at: store.directory)
    }
}
#endif

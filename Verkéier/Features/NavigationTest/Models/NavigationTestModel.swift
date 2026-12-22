#if DEBUG
import Foundation
import Observation

/// The recordings the field test screens list, and the results of the open one.
@MainActor
@Observable
final class NavigationTestModel {
    enum Results: Equatable {
        case loading
        case loaded(NavigationTestSummary)
        case unreadable
    }

    private(set) var recordingIDs: [String] = []
    private(set) var results = Results.loading
    private(set) var exportURL: URL?

    /// Finishes interrupted tests first, so their redraws are counted too.
    func loadRecordings(from recorder: NavigationTestRecorder) async {
        await recorder.cleanUpInterruptedTests()
        recordingIDs = recorder.store.recordingIDs().filter { $0 != recorder.recordingID }
    }

    func delete(recordingID: String, from store: NavigationTestStore) {
        try? store.delete(recordingID: recordingID)
        recordingIDs.removeAll { $0 == recordingID }
    }

    func loadResults(recordingID: String, from store: NavigationTestStore) async {
        let summary = await Task.detached {
            (try? store.records(recordingID: recordingID)).map(NavigationTestSummary.init)
        }.value
        results = summary.map(Results.loaded) ?? .unreadable
    }

    func prepareExport(recordingID: String, hidingEnds: Bool, from store: NavigationTestStore) async {
        exportURL = nil
        exportURL = await Task.detached {
            try? store.export(recordingID: recordingID, hidingEnds: hidingEnds)
        }.value
    }
}
#endif

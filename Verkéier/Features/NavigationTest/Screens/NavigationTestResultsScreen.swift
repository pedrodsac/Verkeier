#if DEBUG
import SwiftUI

/// What one field test recorded, and a way to share it.
struct NavigationTestResultsScreen: View {
    let recordingID: String
    let store: NavigationTestStore

    @State private var model = NavigationTestModel()
    @State private var hidesEnds = true

    var body: some View {
        List {
            switch model.results {
            case .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .unreadable:
                Text(verbatim: "This recording cannot be read.")
            case .loaded(let summary):
                NavigationTestResultsSections(summary: summary)
            }
            share
        }
        .navigationTitle(Text(verbatim: recordingID))
        .toolbarTitleDisplayMode(.inline)
        .task { await model.loadResults(recordingID: recordingID, from: store) }
        .task(id: hidesEnds) {
            await model.prepareExport(recordingID: recordingID, hidingEnds: hidesEnds, from: store)
        }
    }

    private var share: some View {
        Section {
            Toggle(isOn: $hidesEnds) {
                Text(verbatim: "Hide start and end")
            }
            if let url = model.exportURL {
                ShareLink(item: url) {
                    Text(verbatim: "Share recording")
                }
            }
        } footer: {
            Text(verbatim: "Hiding leaves out every position within 200 m of where the test began and ended.")
        }
    }
}

private struct NavigationTestResultsSections: View {
    let summary: NavigationTestSummary

    var body: some View {
        Section {
            NavigationTestValueRow("Length", value: "\(Int((summary.duration / 60).rounded())) min")
            NavigationTestValueRow("Longest pause in the app", value: seconds(summary.longestAppPause))
            NavigationTestValueRow("Marks, phone locked", value: "\(summary.marksLocked)")
            NavigationTestValueRow("Marks, phone unlocked", value: "\(summary.marksUnlocked)")
            NavigationTestValueRow("Alerts", value: "\(summary.alerts)")
            NavigationTestValueRow("Battery", value: battery)
        } footer: {
            if !summary.isComplete {
                Text(verbatim: "The app was closed before this test was stopped.")
            }
        }

        ForEach(summary.paces) { pace in
            Section {
                NavigationTestValueRow("Drawn on the iPhone", value: "\(pace.drawn) of \(pace.sent)")
                NavigationTestValueRow("Drawn for Apple Watch", value: "\(pace.drawnSmall) of \(pace.sent)")
                NavigationTestValueRow("Typical delay", value: seconds(pace.typicalDelay))
                NavigationTestValueRow("Typical time between redraws", value: seconds(pace.typicalGap))
                NavigationTestValueRow("95% came within", value: seconds(pace.slowGap))
                NavigationTestValueRow("Longest wait", value: seconds(pace.longestGap))
            } header: {
                Text(verbatim: "Update every \(pace.interval) s")
            }
        }

        ForEach(summary.positions) { position in
            Section {
                NavigationTestValueRow("Positions", value: "\(position.fixes)")
                NavigationTestValueRow("Typical accuracy", value: meters(position.typicalAccuracy))
                NavigationTestValueRow("95% better than", value: meters(position.poorAccuracy))
                NavigationTestValueRow("Longest time without one", value: seconds(position.longestGap))
            } header: {
                Text(verbatim: NavigationTestMovement(rawValue: position.movement)?.title ?? position.movement)
            }
        }

        if !summary.problems.isEmpty {
            Section {
                ForEach(Array(summary.problems.enumerated()), id: \.offset) { Text(verbatim: $0.element) }
            } header: {
                Text(verbatim: "Problems")
            }
        }
    }

    private var battery: String {
        guard let start = summary.batteryStart, let end = summary.batteryEnd else { return "Unknown" }
        let change = "\(Int((start * 100).rounded()))% → \(Int((end * 100).rounded()))%"
        return summary.wasCharging ? "\(change), charging" : change
    }

    private func seconds(_ value: Double?) -> String {
        value.map { String(format: "%.1f s", $0) } ?? "–"
    }

    private func meters(_ value: Double) -> String { "\(Int(value.rounded())) m" }
}
#endif

#if DEBUG
import SwiftUI

/// Starts and stops the navigation field test, and lists its recordings.
///
/// Debug builds only, so its text is verbatim: it must not reach the String
/// Catalog that translators work from.
struct NavigationTestScreen: View {
    @State private var recorder = NavigationTestRecorder.shared
    @State private var model = NavigationTestModel()
    @State private var movement = NavigationTestMovement.walk
    @State private var pace = NavigationTestPace.rotating

    var body: some View {
        List {
            if recorder.isRecording {
                NavigationTestRunningSection(recorder: recorder) {
                    await recorder.stop()
                    await model.loadRecordings(from: recorder)
                }
            } else {
                startSection
            }
            recordings
        }
        .navigationTitle(Text(verbatim: "Navigation field test"))
        .toolbarTitleDisplayMode(.inline)
        .task { await model.loadRecordings(from: recorder) }
    }

    private var startSection: some View {
        Section {
            NavigationTestMovementPicker(movement: $movement)
            Picker(selection: $pace) {
                ForEach(NavigationTestPace.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                Text(verbatim: "Update")
            }
            Button {
                Task { await recorder.start(movement: movement, pace: pace) }
            } label: {
                Text(verbatim: "Start test")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            if let problem = recorder.problem {
                Label {
                    Text(verbatim: problem.explanation)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .foregroundStyle(.orange)
            }
        } footer: {
            Text(
                verbatim:
                    "Records your position and updates a test Live Activity until you stop it. Recordings stay on this iPhone unless you share them."
            )
        }
    }

    @ViewBuilder
    private var recordings: some View {
        if !model.recordingIDs.isEmpty {
            Section {
                ForEach(model.recordingIDs, id: \.self) { id in
                    NavigationLink {
                        NavigationTestResultsScreen(recordingID: id, store: recorder.store)
                    } label: {
                        Text(verbatim: id).monospacedDigit()
                    }
                }
                .onDelete { offsets in
                    for id in offsets.map({ model.recordingIDs[$0] }) {
                        model.delete(recordingID: id, from: recorder.store)
                    }
                }
            } header: {
                Text(verbatim: "Recordings")
            }
        }
    }
}

struct NavigationTestMovementPicker: View {
    @Binding var movement: NavigationTestMovement

    var body: some View {
        Picker(selection: $movement) {
            ForEach(NavigationTestMovement.allCases) { Text(verbatim: $0.title).tag($0) }
        } label: {
            Text(verbatim: "Travelling by")
        }
    }
}

extension NavigationTestMovement {
    var title: String {
        switch self {
        case .walk: "Walking"
        case .tram: "Tram"
        case .bus: "Bus"
        case .train: "Train"
        case .waiting: "Waiting"
        }
    }
}

extension NavigationTestPace {
    var title: String {
        switch self {
        case .rotating: "1, 5, 10 s in turn"
        case .everySecond: "Every second"
        case .everyFiveSeconds: "Every 5 seconds"
        case .everyTenSeconds: "Every 10 seconds"
        }
    }
}

extension NavigationTestRecorder.Problem {
    var explanation: String {
        switch self {
        case .liveActivitiesOff: "Turn on Live Activities for Verkéier in Settings."
        case .locationDenied: "Allow location for Verkéier while using the app, then start again."
        case .locationImprecise: "Turn on Precise Location for Verkéier in Settings."
        case .notStarted: "The test could not start. Try again."
        }
    }
}

#Preview {
    NavigationStack { NavigationTestScreen() }
}
#endif

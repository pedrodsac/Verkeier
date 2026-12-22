#if DEBUG
import SwiftUI

/// What the running field test has recorded so far, and its controls.
struct NavigationTestRunningSection: View {
    let recorder: NavigationTestRecorder
    let stop: () async -> Void

    var body: some View {
        Section {
            if let startedAt = recorder.startedAt {
                LabeledContent {
                    Text(startedAt, style: .timer).monospacedDigit()
                } label: {
                    Text(verbatim: "Running")
                }
            }
            NavigationTestValueRow("Positions", value: positions)
            NavigationTestValueRow("Updates sent", value: updates)
            NavigationTestValueRow("Marks", value: "\(recorder.markCount)")
            NavigationTestMovementPicker(
                movement: Binding(get: { recorder.movement }, set: { recorder.setMovement($0) })
            )
            Button {
                Task { await recorder.mark() }
            } label: {
                Text(verbatim: "Mark this moment")
            }
            Button {
                recorder.alertSoon()
            } label: {
                Text(verbatim: "Alert in \(NavigationTestRecorder.alertDelay) seconds")
            }
            Button(role: .destructive) {
                Task { await stop() }
            } label: {
                Text(verbatim: "Stop test")
            }
        } footer: {
            Text(verbatim: "Lock the phone and put it away. Change how you travel here when you board or get off.")
        }
    }

    private var positions: String {
        guard let accuracy = recorder.lastAccuracy else { return "\(recorder.fixCount)" }
        return "\(recorder.fixCount), ±\(Int(accuracy.rounded())) m"
    }

    private var updates: String {
        guard let interval = recorder.currentInterval else { return "\(recorder.updateCount)" }
        return "\(recorder.updateCount), every \(interval) s"
    }
}

/// A label and a value, both verbatim.
struct NavigationTestValueRow: View {
    let title: String
    let value: String

    init(_ title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        LabeledContent {
            Text(verbatim: value).monospacedDigit()
        } label: {
            Text(verbatim: title)
        }
    }
}
#endif

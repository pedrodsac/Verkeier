import SwiftUI

/// Full-screen, non-dismissable progress while the first timetable downloads
/// and while stored transfer walks are prepared.
struct RoutePreparationScreen: View {
    enum State: Equatable {
        case downloadingTimetable
        case timetableFailed
        case working(RoutingOptimisationProgress)
        case failed
    }

    let state: State
    var onRetry: () -> Void = {}
    var onContinue: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }

    private var content: some View {
        VStack(spacing: 20) {
            Image(systemName: symbol)
                .font(.system(size: 56))
                .symbolRenderingMode(.hierarchical)
                .symbolEffect(.pulse, isActive: !isFailure && !reduceMotion)
                .foregroundStyle(isFailure ? Color.orange : Color.accentColor)
                .accessibilityHidden(true)
            Text(title)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            // The progress sits directly under the title so it stays on screen at
            // the largest accessibility text sizes, where the text below scrolls.
            switch state {
            case .downloadingTimetable: downloadProgressView
            case .working(let progress): progressView(progress)
            case .timetableFailed, .failed: EmptyView()
            }
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            actions
        }
        .frame(maxWidth: 520)
        .padding(32)
    }

    @ViewBuilder private var actions: some View {
        switch state {
        case .downloadingTimetable, .working:
            Text("Keep Verkéier open until this finishes.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case .timetableFailed:
            VStack(spacing: 12) {
                Button("Try Again", action: onRetry)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Button("Continue Without Timetables", action: onContinue)
                    .controlSize(.large)
            }
        case .failed:
            Button("Continue", action: onContinue)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
    }

    /// The feed download reports no byte progress, so the bar is indeterminate.
    private var downloadProgressView: some View {
        ProgressView {
            Text("Downloading timetables…")
        }
        .progressViewStyle(.linear)
        .accessibilityLabel("Downloading timetables")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func progressView(_ progress: RoutingOptimisationProgress) -> some View {
        ProgressView(value: progress.fraction) {
            Text(phaseTitle(progress.phase))
        } currentValueLabel: {
            Text(progress.fraction, format: .percent.precision(.fractionLength(0)))
        }
        .progressViewStyle(.linear)
        .animation(reduceMotion ? nil : .linear(duration: 0.2), value: progress.fraction)
        .accessibilityLabel("Route preparation progress")
        .accessibilityValue(Text(progress.fraction, format: .percent.precision(.fractionLength(0))))
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func phaseTitle(_ phase: RoutingOptimisationProgress.Phase) -> LocalizedStringKey {
        switch phase {
        case .preparing: "Preparing…"
        case .calculating: "Measuring walks between stops…"
        case .saving: "Saving…"
        }
    }

    private var symbol: String {
        switch state {
        case .downloadingTimetable: "arrow.down.circle"
        case .working: "figure.walk.motion"
        case .timetableFailed: "wifi.exclamationmark"
        case .failed: "exclamationmark.triangle"
        }
    }

    private var title: LocalizedStringKey {
        switch state {
        case .downloadingTimetable: "Downloading timetables"
        case .timetableFailed: "Timetables couldn't be downloaded"
        case .working: "Getting routes ready"
        case .failed: "Route preparation didn't finish"
        }
    }

    private var message: LocalizedStringKey {
        switch state {
        case .downloadingTimetable:
            "Verkéier needs the bus, tram and train timetables before it can show stops, departures and journeys. This only happens once; after that they update by themselves."
        case .timetableFailed:
            "Check your internet connection and try again. Without timetables, Verkéier can't search stops or plan journeys."
        case .working:
            "Verkéier is measuring the walks between nearby stops so it can plan journeys faster. This only happens after a map or timetable update."
        case .failed:
            "Route planning still works, but may be slower. Verkéier will try again the next time you open it."
        }
    }

    private var isFailure: Bool { state == .failed || state == .timetableFailed }
}

#Preview("Downloading timetables") {
    RoutePreparationScreen(state: .downloadingTimetable)
}

#Preview("Timetable download failed") {
    RoutePreparationScreen(state: .timetableFailed)
}

#Preview("Preparing") {
    RoutePreparationScreen(state: .working(.init(phase: .preparing, fraction: 0.08)))
}

#Preview("Measuring, dark") {
    RoutePreparationScreen(state: .working(.init(phase: .calculating, fraction: 0.42)))
        .preferredColorScheme(.dark)
}

#Preview("Accessibility size") {
    RoutePreparationScreen(state: .working(.init(phase: .calculating, fraction: 0.42)))
        .dynamicTypeSize(.accessibility3)
}

#Preview("Failed") {
    RoutePreparationScreen(state: .failed)
}

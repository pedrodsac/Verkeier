#if DEBUG
import AppIntents
import SwiftUI
import WidgetKit

/// The bare Live Activity of the navigation field test, Phase 0 of
/// `docs/navigation/NAVIGATION_PLAN.md`. It logs each update it draws, and shows
/// how old the drawn update is, so a held-back update is visible on the phone.
struct NavigationTestActivityWidget: Widget {
    var body: some WidgetConfiguration {
        Self.configuration
    }

    /// Also shown on Apple Watch and CarPlay.
    @available(iOS 18.0, *)
    struct Supplemental: Widget {
        var body: some WidgetConfiguration {
            NavigationTestActivityWidget.configuration
                .supplementalActivityFamilies([.small])
        }
    }

    @MainActor static var configuration: some WidgetConfiguration {
        ActivityConfiguration(for: NavigationTestActivityAttributes.self) { context in
            ActivityFamilyContent {
                NavigationTestSmallView(context: context)
            } medium: {
                NavigationTestLockScreenView(context: context)
            }
            .activityBackgroundTint(ActivityStyle.lockScreenBackground)
            .activitySystemActionForegroundColor(.white)
            .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    NavigationTestDistanceText(state: context.state).font(.title.weight(.bold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    NavigationTestAge(state: context.state).font(.title2)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    NavigationTestButtons(state: context.state)
                }
            } compactLeading: {
                let _ = NavigationTestDrawLog.record(
                    context.state,
                    recordingID: context.attributes.recordingID,
                    surface: .island
                )
                Image(systemName: "arrow.turn.up.left")
            } compactTrailing: {
                NavigationTestDistanceText(state: context.state)
            } minimal: {
                Image(systemName: "arrow.turn.up.left")
            }
        }
    }
}

private struct NavigationTestLockScreenView: View {
    let context: ActivityViewContext<NavigationTestActivityAttributes>

    var body: some View {
        let _ = NavigationTestDrawLog.record(
            context.state,
            recordingID: context.attributes.recordingID,
            surface: .lockScreen
        )
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: "arrow.turn.up.left")
                    .font(.system(size: 36, weight: .bold))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    NavigationTestDistanceText(state: context.state)
                        .font(.system(size: 36, weight: .heavy))
                    Text(verbatim: "Test turn · update \(context.state.sequence), every \(context.state.intervalSeconds) s")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 0) {
                    NavigationTestAge(state: context.state)
                        .font(.title2.weight(.semibold))
                    Text(verbatim: "old")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .fixedSize()
            }
            NavigationTestButtons(state: context.state)
        }
        .padding(14)
    }
}

private struct NavigationTestSmallView: View {
    let context: ActivityViewContext<NavigationTestActivityAttributes>

    var body: some View {
        if #available(iOS 18.0, *) {
            NavigationTestWatchView(context: context)
        } else {
            NavigationTestDistanceText(state: context.state)
        }
    }
}

@available(iOS 18.0, *)
private struct NavigationTestWatchView: View {
    @Environment(\.isActivityUpdateReduced) private var isReduced
    let context: ActivityViewContext<NavigationTestActivityAttributes>

    var body: some View {
        let _ = NavigationTestDrawLog.record(
            context.state,
            recordingID: context.attributes.recordingID,
            surface: .small,
            isReduced: isReduced
        )
        VStack(alignment: .leading) {
            NavigationTestDistanceText(state: context.state)
                .font(.title2.weight(.bold))
            HStack(spacing: 4) {
                NavigationTestAge(state: context.state)
                Text(verbatim: isReduced ? "old, reduced" : "old")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }
}

private struct NavigationTestDistanceText: View {
    let state: NavigationTestActivityAttributes.ContentState

    var body: some View {
        Text(verbatim: "\(state.distanceMeters) m")
            .monospacedDigit()
            .lineLimit(1)
    }
}

/// Counts up from when the drawn update was sent. iOS runs the timer itself, so
/// it keeps counting while updates are held back.
private struct NavigationTestAge: View {
    let state: NavigationTestActivityAttributes.ContentState

    var body: some View {
        Text(timerInterval: state.sentAt...state.sentAt.addingTimeInterval(3600), countsDown: false)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .frame(maxWidth: 64, alignment: .trailing)
    }
}

private struct NavigationTestButtons: View {
    let state: NavigationTestActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 10) {
            Button(intent: MarkNavigationTestIntent()) {
                Text(verbatim: "Mark (\(state.marks))")
                    .frame(maxWidth: .infinity)
            }
            Button(intent: AlertNavigationTestIntent()) {
                Text(verbatim: "Alert in 10 s")
                    .frame(maxWidth: .infinity)
            }
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
    }
}
#endif

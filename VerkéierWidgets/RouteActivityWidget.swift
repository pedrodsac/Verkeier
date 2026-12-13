import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The Live Activity of a started route: the next step, a countdown to it, and
/// the arrival at the destination. Only the app updates it, while it runs.
struct RouteActivityWidget: Widget {
    var body: some WidgetConfiguration {
        Self.configuration
    }

    /// Also shown on Apple Watch and CarPlay.
    @available(iOS 18.0, *)
    struct Supplemental: Widget {
        var body: some WidgetConfiguration {
            RouteActivityWidget.configuration
                .supplementalActivityFamilies([.small])
        }
    }
}

extension RouteActivityWidget {
    @MainActor static var configuration: some WidgetConfiguration {
        ActivityConfiguration(for: RouteActivityAttributes.self) { context in
            RouteActivityView(context: context)
                .activityBackgroundTint(ActivityStyle.lockScreenBackground)
                .activitySystemActionForegroundColor(.white)
                .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            // As for departures: one short element either side of the camera,
            // the instruction and leg progress below it.
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RouteStepIcon(state: context.state, diameter: 34)
                        .padding(.leading, 6)
                        .frame(maxHeight: .infinity, alignment: .center)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RouteStepCountdown(state: context.state)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(status(context).color)
                        .frame(maxWidth: 96, maxHeight: .infinity, alignment: .trailing)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RouteIslandDetails(context: context)
                }
            } compactLeading: {
                RouteStepIcon(state: context.state, diameter: 24)
            } compactTrailing: {
                RouteStepCountdown(state: context.state)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(status(context).color)
                    .frame(maxWidth: 46, alignment: .trailing)
            } minimal: {
                RouteStepIcon(state: context.state, diameter: 24)
            }
            .keylineTint(routeTint(context.state))
        }
    }
}

private struct RouteIslandDetails: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.state.title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                RouteSubtitle(context: context)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text(LocalizedStringKey(status(context).text)))

            RouteLegProgress(state: context.state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.top, 6)
    }
}

private struct RouteActivityView: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        ActivityFamilyContent {
            RouteSmallView(context: context)
        } medium: {
            RouteLockScreenView(context: context)
        }
    }
}

private struct RouteLockScreenView: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                RouteStepIcon(state: context.state, diameter: 52)

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.title)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    RouteSubtitle(context: context)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }

            VStack(alignment: .leading, spacing: 12) {
                ActivityCountdownRow(
                    date: context.state.stepTime,
                    replacement: replacementSymbol(context.state),
                    caption: caption,
                    captionColor: captionColor,
                    status: status(context),
                    time: context.state.finalArrival.map {
                        Text("Arrive \($0, format: .dateTime.hour().minute())")
                    }
                )

                RouteLegProgress(state: context.state)
            }
        }
        .padding(16)
    }

    private var captionColor: Color {
        if context.state.isCancelled { return .red }
        if context.state.isDisrupted, !context.isStale { return .orange }
        return .secondary
    }

    private var caption: Text {
        if context.state.isCancelled { return Text("This ride is cancelled") }
        if context.isStale { return Text("Open Verkéier to refresh") }
        if context.state.isDisrupted { return Text("Connection at risk") }
        switch context.state.stepKind {
        case .arrive: return Text("You have arrived")
        case .ride: return Text("until your stop")
        case .board: return Text("until departure")
        case .walk: return context.state.lineName == nil ? Text("until arrival") : Text("until departure")
        }
    }
}

/// Apple Watch and CarPlay.
private struct RouteSmallView: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                RouteStepIcon(state: context.state, diameter: 24)
                Spacer(minLength: 0)
                RouteStepCountdown(state: context.state)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(status(context).color)
            }
            Text(context.state.title)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .accessibilityElement(children: .combine)
    }
}

/// The step's detail, such as "Toward Luxexpo · Platform 2".
private struct RouteSubtitle: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        Text(context.state.detail ?? String(localized: "To \(context.attributes.destinationTitle)"))
    }
}

/// One segment per leg: done legs filled, the current one half, the rest empty.
private struct RouteLegProgress: View {
    let state: RouteActivityAttributes.ContentState

    var body: some View {
        Group {
            if state.legCount > 1, state.legCount <= 8 {
                HStack(spacing: 4) {
                    ForEach(0..<state.legCount, id: \.self) { index in
                        Capsule()
                            .fill(fill(for: index))
                            .frame(height: 4)
                    }
                }
            } else if state.legCount > 8 {
                ProgressView(value: state.progress)
                    .tint(routeTint(state))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(state.legNumber) of \(state.legCount)"))
    }

    private func fill(for index: Int) -> AnyShapeStyle {
        let current = state.legNumber - 1
        if state.stepKind == .arrive || index < current { return AnyShapeStyle(routeTint(state)) }
        if index == current { return AnyShapeStyle(routeTint(state).opacity(0.5)) }
        return AnyShapeStyle(.white.opacity(0.18))
    }
}

private struct RouteStepCountdown: View {
    let state: RouteActivityAttributes.ContentState

    var body: some View {
        ActivityCountdownText(date: state.stepTime, replacement: replacementSymbol(state))
    }
}

private func replacementSymbol(_ state: RouteActivityAttributes.ContentState) -> String? {
    if state.isCancelled { return "xmark.circle.fill" }
    if state.stepKind == .arrive { return "checkmark.circle.fill" }
    return nil
}

private struct RouteStepIcon: View {
    let state: RouteActivityAttributes.ContentState
    let diameter: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(routeTint(state).gradient)
            Image(systemName: symbol)
                .font(.system(size: diameter * 0.45, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }

    private var symbol: String {
        if state.isCancelled { return "xmark" }
        switch state.stepKind {
        case .walk: return "figure.walk"
        case .arrive: return "flag.checkered"
        case .board, .ride: return ActivityStyle.modeSymbol(state.lineKind)
        }
    }
}

private func routeTint(_ state: RouteActivityAttributes.ContentState) -> Color {
    if state.isCancelled { return .red }
    switch state.stepKind {
    case .walk: return .green
    case .arrive: return .green
    case .board, .ride: return ActivityStyle.lineColor(state.lineKind)
    }
}

private func status(_ context: ActivityViewContext<RouteActivityAttributes>) -> ActivityStatus {
    let status = context.state.status.stale(context.isStale)
    // Arrived: the checkmark is green whatever the last ride did.
    return context.state.stepKind == .arrive && status.tone != .cancelled
        ? .init(text: String(localized: "Arrived"), tone: .good) : status
}

#Preview("Route · Lock Screen", as: .content, using: RouteActivityAttributes.preview,
         widget: { RouteActivityWidget() }, contentStates: { RouteActivityAttributes.boardingState; RouteActivityAttributes.walkingState })
#Preview("Route · Dynamic Island", as: .dynamicIsland(.expanded), using: RouteActivityAttributes.preview,
         widget: { RouteActivityWidget() }, contentStates: { RouteActivityAttributes.boardingState; RouteActivityAttributes.walkingState })
#Preview("Route · Compact Island", as: .dynamicIsland(.compact), using: RouteActivityAttributes.preview,
         widget: { RouteActivityWidget() }, contentStates: { RouteActivityAttributes.boardingState; RouteActivityAttributes.walkingState })
#Preview("Route · Minimal Island", as: .dynamicIsland(.minimal), using: RouteActivityAttributes.preview,
         widget: { RouteActivityWidget() }, contentStates: { RouteActivityAttributes.boardingState })

private extension RouteActivityAttributes {
    static var preview: Self {
        Self(routeID: "preview-route", originTitle: "Current Location", destinationTitle: "Luxexpo")
    }

    static var boardingState: ContentState {
        let board = Date(timeIntervalSinceNow: 4 * 60 + 20)
        return ContentState(
                stepKind: .board,
                title: "Board T1 at Hamilius",
                detail: "Toward Luxexpo · Platform 2",
                lineName: "T1",
                lineKind: .tram,
                stepTime: board,
                scheduledStepTime: board.addingTimeInterval(-120),
                delayMinutes: 2,
                isCancelled: false,
                isDisrupted: false,
                finalArrival: Date(timeIntervalSinceNow: 24 * 60),
                legNumber: 2,
                legCount: 3,
                lastUpdated: .now,
                staleAfter: Date(timeIntervalSinceNow: 90)
            )
    }

    static var walkingState: ContentState {
        ContentState(
                stepKind: .walk,
                title: "Walk to Rout Bréck - Pafendall",
                detail: "16 departs 12:41",
                lineName: "16",
                lineKind: .bus,
                stepTime: Date(timeIntervalSinceNow: 9 * 60),
                scheduledStepTime: Date(timeIntervalSinceNow: 9 * 60),
                delayMinutes: 0,
                isCancelled: false,
                isDisrupted: true,
                finalArrival: Date(timeIntervalSinceNow: 24 * 60),
                legNumber: 3,
                legCount: 3,
                lastUpdated: .now,
                staleAfter: Date(timeIntervalSinceNow: 90)
            )
    }
}

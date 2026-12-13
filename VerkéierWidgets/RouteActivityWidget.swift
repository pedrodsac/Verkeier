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
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.accentColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RouteStepIcon(state: context.state, diameter: 44)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 3) {
                        RouteStepCountdown(state: context.state)
                            .font(.headline.weight(.semibold))
                            .frame(width: 56, alignment: .trailing)
                        RouteStatusText(state: context.state)
                            .font(.caption.weight(.bold))
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title)
                        .font(.headline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        RouteDetailLine(context: context)
                            .font(.caption)
                            .padding(.horizontal, 4)
                        ActivityEndIslandButton(label: "End Route", intent: EndRouteIntent())
                    }
                }
            } compactLeading: {
                RouteStepIcon(state: context.state, diameter: 24)
            } compactTrailing: {
                RouteStepCountdown(state: context.state)
                    .font(.caption.weight(.semibold))
                    .frame(width: 44, alignment: .trailing)
            } minimal: {
                RouteStepIcon(state: context.state, diameter: 24)
            }
            .keylineTint(routeTint(context.state))
        }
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

private struct RouteSmallView: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                RouteStepIcon(state: context.state, diameter: 24)
                Spacer(minLength: 0)
                RouteStepCountdown(state: context.state)
                    .font(.headline)
                    .multilineTextAlignment(.trailing)
            }
            Text(context.state.title)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if !context.isStale {
                RouteStatusText(state: context.state)
                    .font(.caption2.weight(.semibold))
            }
        }
        .padding(10)
        .accessibilityElement(children: .combine)
    }
}

private struct RouteLockScreenView: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        HStack(spacing: 12) {
            step
                .accessibilityElement(children: .combine)
            ActivityEndButton(label: "End Route", intent: EndRouteIntent())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private var step: some View {
        HStack(alignment: .top, spacing: 12) {
            RouteStepIcon(state: context.state, diameter: 46)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(context.state.title)
                        .font(.headline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    RouteStepCountdown(state: context.state)
                        .font(.headline.weight(.bold))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 60, alignment: .trailing)
                }

                RouteDetailLine(context: context)
                    .font(.caption)

                ProgressView(value: context.state.progress)
                    .tint(routeTint(context.state))
                    .padding(.top, 2)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The step's detail and status, or a prompt to open the app once the times are stale.
private struct RouteDetailLine: View {
    let context: ActivityViewContext<RouteActivityAttributes>

    var body: some View {
        if context.isStale {
            HStack(spacing: 5) {
                Text("Open Verkéier to refresh")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                arrival
            }
            .lineLimit(1)
        } else {
            // When to leave matters too much to cut short, so it gets a line of
            // its own when all three do not fit on one.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    detail
                    Spacer(minLength: 4)
                    status
                    arrival
                }
                VStack(alignment: .leading, spacing: 2) {
                    detail
                    HStack(spacing: 5) {
                        status
                        Spacer(minLength: 4)
                        arrival
                    }
                }
            }
            .lineLimit(1)
        }
    }

    private var detail: some View {
        Text(context.state.detail ?? "To \(context.attributes.destinationTitle)")
            .foregroundStyle(.secondary)
    }

    private var status: some View {
        RouteStatusText(state: context.state)
            .fontWeight(.semibold)
    }

    @ViewBuilder
    private var arrival: some View {
        if let arrival = context.state.finalArrival {
            Text("Arrive \(arrival, format: .dateTime.hour().minute())")
                .foregroundStyle(.secondary)
                .fixedSize()
        }
    }
}

private struct RouteStatusText: View {
    let state: RouteActivityAttributes.ContentState

    var body: some View {
        Text(LocalizedStringKey(state.statusText))
            .foregroundStyle(statusColor(state))
            .lineLimit(1)
    }
}

private struct RouteStepCountdown: View {
    let state: RouteActivityAttributes.ContentState

    var body: some View {
        Group {
            if state.isCancelled {
                Image(systemName: "xmark.circle.fill")
            } else if state.stepKind == .arrive {
                Image(systemName: "checkmark.circle.fill")
            } else if let time = state.stepTime {
                Text(timerInterval: Date.now...max(time, Date.now), countsDown: true)
            } else {
                Text("—")
            }
        }
        .monospacedDigit()
        .foregroundStyle(state.isCancelled ? .red : (state.stepKind == .arrive ? .green : .primary))
        .lineLimit(1)
    }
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
        case .board, .ride:
            switch state.lineKind {
            case .tram: return "tram.fill"
            case .train: return "train.side.front.car"
            case .bus, nil: return "bus.fill"
            }
        }
    }
}

private func routeTint(_ state: RouteActivityAttributes.ContentState) -> Color {
    if state.isCancelled { return .red }
    switch state.stepKind {
    case .walk: return state.lineKind == nil ? .gray : lineTint(state.lineKind)
    case .arrive: return .green
    case .board, .ride: return lineTint(state.lineKind)
    }
}

private func lineTint(_ kind: LineKind?) -> Color {
    switch kind {
    case .tram: .orange
    case .train: .red
    case .bus, nil: .blue
    }
}

private func statusColor(_ state: RouteActivityAttributes.ContentState) -> Color {
    if state.isCancelled { return .red }
    if state.isDisrupted || (state.delayMinutes ?? 0) > 0 { return .orange }
    if state.delayMinutes != nil { return .green }
    return .secondary
}

#Preview("Route · Lock Screen", as: .content, using: RouteActivityAttributes.preview,
         widget: { RouteActivityWidget() }, contentStates: { RouteActivityAttributes.boardingState; RouteActivityAttributes.walkingState })
#Preview("Route · Dynamic Island", as: .dynamicIsland(.expanded), using: RouteActivityAttributes.preview,
         widget: { RouteActivityWidget() }, contentStates: { RouteActivityAttributes.boardingState; RouteActivityAttributes.walkingState })
#Preview("Route · Compact Island", as: .dynamicIsland(.compact), using: RouteActivityAttributes.preview,
         widget: { RouteActivityWidget() }, contentStates: { RouteActivityAttributes.boardingState; RouteActivityAttributes.walkingState })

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

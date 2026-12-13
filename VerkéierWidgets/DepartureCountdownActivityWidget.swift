import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct DepartureCountdownActivityWidget: Widget {
    var body: some WidgetConfiguration {
        Self.configuration
    }

    /// Also shown on Apple Watch and CarPlay.
    @available(iOS 18.0, *)
    struct Supplemental: Widget {
        var body: some WidgetConfiguration {
            DepartureCountdownActivityWidget.configuration
                .supplementalActivityFamilies([.small])
        }
    }
}

extension DepartureCountdownActivityWidget {
    @MainActor static var configuration: some WidgetConfiguration {
        ActivityConfiguration(for: DepartureActivityAttributes.self) { context in
            DepartureActivityView(context: context)
                .activityBackgroundTint(ActivityStyle.lockScreenBackground)
                .activitySystemActionForegroundColor(.white)
                .environment(\.colorScheme, .dark)
                .widgetURL(TransitDeepLink.showDepartures(stopId: context.attributes.stopId).url)
        } dynamicIsland: { context in
            // The leading and trailing regions flank the camera, so each holds one
            // short element as tall as the camera pill. Everything else goes in
            // the bottom region, below it, where the full width is free.
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ActivityLineBadge(line: context.attributes.lineName, kind: context.attributes.lineKind, size: .island)
                        .padding(.leading, 6)
                        .frame(maxHeight: .infinity, alignment: .center)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ActivityCountdownText(
                        date: context.state.displayDepartureDate,
                        replacement: context.state.isCancelled ? "xmark.circle.fill" : nil
                    )
                    .font(.title2.weight(.bold))
                    .foregroundStyle(status(context).color)
                    .frame(maxWidth: 96, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    DepartureIslandDetails(context: context)
                }
            } compactLeading: {
                ActivityLineBadge(line: context.attributes.lineName, kind: context.attributes.lineKind, size: .compact)
            } compactTrailing: {
                ActivityCountdownText(
                    date: context.state.displayDepartureDate,
                    replacement: context.state.isCancelled ? "xmark" : nil
                )
                .font(.callout.weight(.semibold))
                .foregroundStyle(status(context).color)
                .frame(maxWidth: 46, alignment: .trailing)
            } minimal: {
                Text(context.attributes.lineName)
                    .font(.caption2.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(.white)
                    .padding(3)
                    .frame(width: 24, height: 24)
                    .background(
                        (context.state.isCancelled ? Color.red : ActivityStyle.lineColor(context.attributes.lineKind)).gradient,
                        in: Circle()
                    )
                    .accessibilityLabel(Text("Line \(context.attributes.lineName)"))
            }
            .widgetURL(TransitDeepLink.showDepartures(stopId: context.attributes.stopId).url)
            .keylineTint(ActivityStyle.lineColor(context.attributes.lineKind))
        }
    }
}

private func status(_ context: ActivityViewContext<DepartureActivityAttributes>) -> ActivityStatus {
    context.state.status.stale(context.isStale)
}

private extension DepartureActivityAttributes {
    /// "Hamilius · Platform 2"
    var placeLine: String {
        guard let platform, !platform.isEmpty else { return stopName.stationDisplayName }
        return String(localized: "\(stopName.stationDisplayName) · Platform \(platform)")
    }
}

private struct DepartureIslandDetails: View {
    let context: ActivityViewContext<DepartureActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(context.attributes.destination)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            HStack(spacing: 4) {
                Text(context.attributes.placeLine)
                    .lineLimit(1)
                if let date = context.state.displayDepartureDate {
                    Text(verbatim: "·")
                    Text(date, format: .dateTime.hour().minute())
                        .fixedSize()
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(LocalizedStringKey(status(context).text)))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.top, 6)
    }
}

private struct DepartureActivityView: View {
    let context: ActivityViewContext<DepartureActivityAttributes>

    var body: some View {
        ActivityFamilyContent {
            DepartureSmallView(context: context)
        } medium: {
            DepartureLockScreenView(context: context)
        }
    }
}

private struct DepartureLockScreenView: View {
    let context: ActivityViewContext<DepartureActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ActivityLineBadge(line: context.attributes.lineName, kind: context.attributes.lineKind, size: .tile)

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.destination)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Text(context.attributes.placeLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }

            ActivityCountdownRow(
                date: context.state.displayDepartureDate,
                replacement: context.state.isCancelled ? "xmark.circle.fill" : nil,
                caption: caption,
                captionColor: context.state.isCancelled ? .red : .secondary,
                status: status(context),
                time: context.state.displayDepartureDate.map {
                    Text("Departs \($0, format: .dateTime.hour().minute())")
                }
            )
        }
        .padding(16)
    }

    private var caption: Text {
        if context.state.isCancelled { return Text("This departure is cancelled") }
        if context.isStale { return Text("Open Verkéier to refresh") }
        return Text("until departure")
    }
}

/// Apple Watch and CarPlay.
private struct DepartureSmallView: View {
    let context: ActivityViewContext<DepartureActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                ActivityLineBadge(line: context.attributes.lineName, kind: context.attributes.lineKind, size: .compact)
                Spacer(minLength: 0)
                ActivityCountdownText(
                    date: context.state.displayDepartureDate,
                    replacement: context.state.isCancelled ? "xmark.circle.fill" : nil
                )
                .font(.headline.weight(.bold))
                .foregroundStyle(status(context).color)
            }
            Text(context.attributes.destination)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Line 16 · Lock Screen", as: .content, using: DepartureActivityAttributes.preview,
         widget: { DepartureCountdownActivityWidget() }, contentStates: { DepartureActivityAttributes.previewState; DepartureActivityAttributes.delayedState })
#Preview("Line 16 · Dynamic Island", as: .dynamicIsland(.expanded), using: DepartureActivityAttributes.preview,
         widget: { DepartureCountdownActivityWidget() }, contentStates: { DepartureActivityAttributes.previewState; DepartureActivityAttributes.delayedState })
#Preview("Line 16 · Compact Island", as: .dynamicIsland(.compact), using: DepartureActivityAttributes.preview,
         widget: { DepartureCountdownActivityWidget() }, contentStates: { DepartureActivityAttributes.previewState })
#Preview("Line 16 · Minimal Island", as: .dynamicIsland(.minimal), using: DepartureActivityAttributes.preview,
         widget: { DepartureCountdownActivityWidget() }, contentStates: { DepartureActivityAttributes.previewState })

private extension DepartureActivityAttributes {
    static var preview: Self {
        Self(
            departureId: "preview-line-16",
            stopId: "hamilius",
            stopName: "Hamilius",
            lineName: "16",
            destination: "Findel - Luxembourg Airport",
            platform: "2",
            lineKind: .bus
        )
    }

    static var previewState: ContentState {
        let departure = Date(timeIntervalSinceNow: 5 * 60 + 30)
        return ContentState(
            scheduledDeparture: departure,
            realtimeDeparture: departure,
            delayMinutes: 0,
            isCancelled: false,
            lastUpdated: .now,
            staleAfter: Date(timeIntervalSinceNow: 90)
        )
    }

    static var delayedState: ContentState {
        let scheduled = Date(timeIntervalSinceNow: 5 * 60 + 30)
        return ContentState(
            scheduledDeparture: scheduled,
            realtimeDeparture: scheduled.addingTimeInterval(180),
            delayMinutes: 3,
            isCancelled: false,
            lastUpdated: .now,
            staleAfter: Date(timeIntervalSinceNow: 90)
        )
    }
}

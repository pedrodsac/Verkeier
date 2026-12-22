import AppIntents
import SwiftUI
import WidgetKit

struct DeparturesSummaryWidget: Widget {
    nonisolated static let kind = "DeparturesSummaryWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: Self.kind,
            intent: SelectFavouriteStopIntent.self,
            provider: LiveDeparturesTimelineProvider()
        ) { entry in
            DeparturesWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
                .widgetURL(entry.destinationURL)
        }
        .configurationDisplayName("Live Departures")
        .description("See the next departures from a favourite stop.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline,
        ])
        .contentMarginsDisabled()
    }
}

/// The medium and large sizes: the stop above a list of departures.
struct LiveDeparturesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    /// The least a row of the large size needs, growing with the text size.
    @ScaledMetric(relativeTo: .caption) private var minimumRowHeight = 33

    let entry: LiveDeparturesEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)

            Divider()
                .padding(.horizontal, 16)

            content
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "tram.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color.accentColor, in: Circle())

            VStack(alignment: .leading, spacing: 0) {
                metadata

                stopName
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(intent: RefreshDeparturesWidgetIntent(stopID: entry.stop?.id)) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Refresh departures")
        }
    }

    private var stopName: Text {
        if let stop = entry.stop { Text(stop.displayName) } else { Text("Live departures") }
    }

    private var metadata: some View {
        HStack(spacing: 4) {
            if entry.stop?.isTramStop != true, let locality = entry.stop?.locality?.trimmingCharacters(in: .whitespacesAndNewlines),
               !locality.isEmpty {
                Text(locality)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text("·")
                    .foregroundStyle(.secondary)
            }

            Text(entry.updateLabel)
                .foregroundStyle(entry.isStale ? Color.orange : Color.secondary)
                .lineLimit(1)
        }
        .font(.caption2)
    }

    @ViewBuilder
    private var content: some View {
        if entry.stop == nil {
            WidgetMessage(
                icon: "star",
                title: "Choose a favourite stop",
                detail: "Touch and hold the widget to edit it."
            )
        } else if entry.departures.isEmpty {
            WidgetMessage(
                icon: "arrow.clockwise",
                title: "No departures available",
                detail: "Open Verkéier to refresh live data."
            )
        } else if family == .systemLarge {
            // As many rows as fit: the widget's height depends on the iPhone,
            // and a row's on the text size.
            GeometryReader { proxy in
                let capacity = max(1, Int(proxy.size.height / (minimumRowHeight + 1)))
                rows(limit: capacity, height: proxy.size.height / CGFloat(capacity) - 1)
            }
        } else {
            rows(limit: 3, height: 33)
        }
    }

    private func rows(limit: Int, height: CGFloat) -> some View {
        let departures = entry.departures.prefix(limit)
        return VStack(spacing: 0) {
            ForEach(Array(departures.enumerated()), id: \.element.id) { index, departure in
                DepartureRow(departure: departure, referenceDate: entry.date)
                    .frame(height: height)
                if index < departures.count - 1 {
                    Divider().padding(.leading, 46)
                }
            }
        }
    }
}

private struct DepartureRow: View {
    let departure: SharedWidgetDeparture
    let referenceDate: Date

    var body: some View {
        HStack(spacing: 10) {
            DepartureLineBadge(departure: departure)

            VStack(alignment: .leading, spacing: 1) {
                destination
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                departureDetail
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 1) {
                Text(departure.countdownLabel(at: referenceDate))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(departure.countdownColor)

                if let statusLabel {
                    Text(statusLabel)
                        .font(.caption2)
                        .foregroundStyle(statusColor)
                }
            }
            .monospacedDigit()
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var destination: Text {
        departure.destination.isEmpty ? Text("Destination unavailable") : Text(departure.displayDestination)
    }

    @ViewBuilder
    private var departureDetail: some View {
        HStack(spacing: 4) {
            if departure.isLate,
               let scheduled = departure.scheduledDeparture,
               let realtime = departure.realtimeDeparture {
                Text(formattedTime(scheduled))
                    .strikethrough()
                    .foregroundStyle(.secondary)
                Text(formattedTime(realtime))
                    .foregroundStyle(.orange)
            } else if let date = departure.displayDepartureDate {
                Text(formattedTime(date))
                    .foregroundStyle(.secondary)
            } else {
                Text("Time unavailable")
                    .foregroundStyle(.secondary)
            }

            if let platform = departure.platform?.trimmingCharacters(in: .whitespacesAndNewlines),
               !platform.isEmpty {
                Text("· Platform \(platform)")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption2)
        .lineLimit(1)
    }

    private var statusLabel: String? {
        guard !departure.isCancelled else { return nil }
        if let delayMinutes = departure.delayMinutes {
            return delayMinutes > 0 ? String(localized: "+\(delayMinutes) min") : String(localized: "On time")
        }
        return nil
    }

    private var statusColor: Color {
        departure.isLate ? .orange : .green
    }

    private func formattedTime(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }}

private struct WidgetMessage: View {
    let icon: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

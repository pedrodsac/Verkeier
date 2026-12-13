import SwiftUI

/// One departure: the line badge, where it goes, and the minutes until it
/// leaves. A second line appears only when there is something to say: a
/// delay (timetable time and how late), a cancellation or a platform.
///
/// The countdown is white without live data, green on time and orange late.
struct DepartureRow: View {
    let departure: SharedWidgetDeparture
    /// The time the countdown counts from, from the board's timeline.
    var now: Date = .now
    /// The stop's own town, left out of destinations in the same town.
    var stopLocality: String? = nil

    private var mode: WatchRoute.Mode { WatchRoute.Mode(lineKind: departure.lineKind) }
    private var delay: Int? { departure.delayMinutes }
    private var isLate: Bool { (delay ?? 0) > 0 }

    private var countdownColor: Color {
        guard let delay else { return .primary }
        return delay > 0 ? .orange : .green
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    LineBadge(name: departure.lineName, mode: mode, size: .small)
                    Text(departure.shortDestination(stopLocality: stopLocality))
                        .font(.headline)
                        .lineLimit(2)
                        .strikethrough(departure.isCancelled)
                        .foregroundStyle(departure.isCancelled ? .secondary : .primary)
                }
                detail
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !departure.isCancelled {
                CountdownLabel(date: departure.displayDepartureDate, now: now, tint: countdownColor)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var detail: some View {
        if departure.isCancelled {
            Text("Cancelled")
                .font(.footnote)
                .foregroundStyle(.red)
        } else if !detailParts.isEmpty {
            DividedText(parts: detailParts)
                .font(.footnote)
                .foregroundStyle(isLate ? .orange : .secondary)
        }
    }

    /// "18:41 +5 min" when late, then "P.3" when the platform is known.
    private var detailParts: [String] {
        var parts: [String] = []
        if let delay, delay > 0, let scheduled = departure.scheduledDeparture {
            parts.append("\(scheduled.formatted(date: .omitted, time: .shortened)) +\(delay) min")
        }
        if let platform = departure.platform, !platform.isEmpty {
            parts.append(
                String(
                    localized: "P.\(platform)",
                    comment: "A departure's platform, abbreviated to fit a watch row; French uses Q. for quai."
                )
            )
        }
        return parts
    }
}

#Preview {
    List(WatchPreviewData.departures()) { DepartureRow(departure: $0, stopLocality: "Luxembourg") }
}

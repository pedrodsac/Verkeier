import SwiftUI
import WidgetKit

/// The departures widget in whichever size the rider added.
struct DeparturesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LiveDeparturesEntry

    var body: some View {
        switch family {
        case .systemSmall: SmallDeparturesView(entry: entry)
        case .accessoryRectangular: RectangularDeparturesView(entry: entry)
        case .accessoryCircular: CircularDeparturesView(entry: entry)
        case .accessoryInline: InlineDeparturesView(entry: entry)
        default: LiveDeparturesWidgetView(entry: entry)
        }
    }
}

// MARK: - Home Screen, StandBy and CarPlay

private struct SmallDeparturesView: View {
    let entry: LiveDeparturesEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            stopName
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 6)
            if let next = entry.departures.first {
                HStack {
                    DepartureLineBadge(departure: next)
                    Spacer(minLength: 4)
                    Text(next.countdownLabel(at: entry.date))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(next.countdownColor)
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                }
                Text(next.displayDestination)
                    .font(.caption)
                    .padding(.top, 4)
            } else {
                Text(entry.stop == nil ? "Add a favourite stop in Verkéier" : "No departures available")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Spacer(minLength: 6)
            ForEach(entry.departures.dropFirst().prefix(2)) { departure in
                HStack(spacing: 6) {
                    Text(departure.lineName)
                        .fontWeight(.bold)
                    Text(departure.displayDestination)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text(departure.countdownLabel(at: entry.date))
                        .foregroundStyle(departure.countdownColor)
                        .monospacedDigit()
                        .fixedSize()
                }
                .font(.caption2)
                .padding(.top, 3)
                .accessibilityElement(children: .combine)
            }
        }
        .lineLimit(1)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var stopName: Text {
        if let stop = entry.stop { Text(stop.displayName) } else { Text("Departures") }
    }
}

// MARK: - Lock Screen

// These show clock times rather than minutes: they stay right even when the
// system is late to draw the widget again.

private struct RectangularDeparturesView: View {
    let entry: LiveDeparturesEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let stop = entry.stop {
                Text(stop.displayName)
                    .font(.headline)
                    .widgetAccentable()
                if entry.departures.isEmpty {
                    Text("No departures available")
                        .foregroundStyle(.secondary)
                }
                ForEach(entry.departures.prefix(2)) { departure in
                    HStack(spacing: 5) {
                        Text(departure.lineName)
                            .fontWeight(.bold)
                        Text(departure.displayDestination)
                        Spacer(minLength: 2)
                        DepartureClock(departure: departure)
                            .fixedSize()
                    }
                    .font(.footnote)
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("Departures")
                    .font(.headline)
                    .widgetAccentable()
                Text("Add a favourite stop in Verkéier")
                    .lineLimit(2)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CircularDeparturesView: View {
    let entry: LiveDeparturesEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let next = entry.departures.first {
                VStack(spacing: 0) {
                    Text(next.lineName)
                        .font(.headline.weight(.heavy))
                        .widgetAccentable()
                    DepartureClock(departure: next)
                        .font(.caption2)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(4)
            } else {
                Image(systemName: "bus.fill")
                    .font(.title3)
                    .accessibilityLabel("No departures available")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct InlineDeparturesView: View {
    let entry: LiveDeparturesEntry

    var body: some View {
        if let next = entry.departures.first, let date = next.displayDepartureDate {
            Label {
                if next.isCancelled {
                    Text("\(next.lineName) cancelled")
                } else {
                    Text("\(next.lineName) at \(date, format: .dateTime.hour().minute())")
                }
            } icon: {
                Image(systemName: next.lineKind == .tram ? "tram.fill" : "bus.fill")
            }
        } else {
            Label("No departures available", systemImage: "bus.fill")
        }
    }
}

// MARK: - Parts

private struct DepartureClock: View {
    let departure: SharedWidgetDeparture

    var body: some View {
        if departure.isCancelled {
            Image(systemName: "xmark")
                .accessibilityLabel("Cancelled")
        } else if let date = departure.displayDepartureDate {
            Text(date, format: .dateTime.hour().minute())
                .monospacedDigit()
        } else {
            Text("—")
        }
    }
}

struct DepartureLineBadge: View {
    let departure: SharedWidgetDeparture

    var body: some View {
        Text(departure.lineName.isEmpty ? "—" : departure.lineName)
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(width: 36, height: 26)
            .background(
                departure.lineKind == .tram ? Color.orange : .blue,
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
    }
}

extension SharedWidgetDeparture {
    func countdownLabel(at date: Date) -> String {
        guard !isCancelled else { return String(localized: "Cancelled") }
        guard let departureDate = displayDepartureDate else { return "—" }
        let minutes = SharedDepartureTiming.countdownMinutes(until: departureDate, from: date)
        return minutes == 0 ? String(localized: "Now") : String(localized: "\(minutes) min")
    }

    var isLate: Bool { (delayMinutes ?? 0) > 0 }

    var countdownColor: Color {
        if isCancelled { return .red }
        return isLate ? .orange : .primary
    }
}

#Preview("Small", as: .systemSmall) {
    DeparturesSummaryWidget()
} timeline: {
    LiveDeparturesEntry.sample
    LiveDeparturesEntry(date: .now, stop: nil, board: nil)
}

#Preview("Medium", as: .systemMedium) {
    DeparturesSummaryWidget()
} timeline: {
    LiveDeparturesEntry.sample
    LiveDeparturesEntry(date: .now, stop: nil, board: nil)
}

#Preview("Large", as: .systemLarge) {
    DeparturesSummaryWidget()
} timeline: {
    LiveDeparturesEntry.sample
    // Few departures left, and a board old enough to be stale.
    LiveDeparturesEntry(
        date: .now.addingTimeInterval(23 * 60),
        stop: LiveDeparturesEntry.sample.stop,
        board: LiveDeparturesEntry.sample.board
    )
    LiveDeparturesEntry(date: .now, stop: nil, board: nil)
}

#Preview("Rectangular", as: .accessoryRectangular) {
    DeparturesSummaryWidget()
} timeline: {
    LiveDeparturesEntry.sample
    LiveDeparturesEntry(date: .now, stop: nil, board: nil)
}

#Preview("Circular", as: .accessoryCircular) {
    DeparturesSummaryWidget()
} timeline: {
    LiveDeparturesEntry.sample
    LiveDeparturesEntry(date: .now, stop: nil, board: nil)
}

#Preview("Inline", as: .accessoryInline) {
    DeparturesSummaryWidget()
} timeline: {
    LiveDeparturesEntry.sample
    LiveDeparturesEntry(date: .now, stop: nil, board: nil)
}

import SwiftUI
import WidgetKit

/// The next departure from a favourite stop, in each watch face slot: the
/// minutes and line in the small ones, the stop and two departures in the
/// rectangular one.
struct NextDepartureComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextDepartureEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: NextDepartureCircularView(entry: entry)
            case .accessoryCorner: NextDepartureCornerView(entry: entry)
            case .accessoryInline: NextDepartureInlineView(entry: entry)
            default: NextDepartureRectangularView(entry: entry)
            }
        }
        .widgetURL(entry.stop.flatMap { WatchComplicationLink.url(forStop: $0.id) })
        .containerBackground(for: .widget) { Color.clear }
    }
}

/// What a complication says about a departure.
struct ComplicationDeparture {
    let departure: SharedWidgetDeparture
    let now: Date

    var mode: WatchRoute.Mode { WatchRoute.Mode(lineKind: departure.lineKind) }
    var minutes: Int {
        departure.displayDepartureDate.map { SharedDepartureTiming.countdownMinutes(until: $0, from: now) } ?? 0
    }
    var minutesText: String { minutes == 0 ? "Now" : "\(minutes) min" }
    var isLate: Bool { (departure.delayMinutes ?? 0) >= 3 }

    func destination(at stop: WatchStop?) -> String {
        departure.shortDestination(stopLocality: stop?.localityName)
    }
}

// MARK: - Circular

struct NextDepartureCircularView: View {
    let entry: NextDepartureEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let next = entry.upcoming.first.map({ ComplicationDeparture(departure: $0, now: entry.date) }) {
                VStack(spacing: -2) {
                    Text(next.departure.lineName)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(next.mode.tint)
                        .widgetAccentable()
                        .minimumScaleFactor(0.6)
                    if next.minutes == 0 {
                        Text("Now").font(.system(size: 16, weight: .semibold, design: .rounded))
                    } else {
                        Text(next.minutes, format: .number)
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                        Text("min").font(.system(size: 9, weight: .medium))
                    }
                }
                .padding(4)
            } else {
                Image(systemName: entry.stop?.isTramStop == true ? "tram.fill" : "bus.fill")
                    .font(.title3)
                    .widgetAccentable()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ComplicationSpeech.text(for: entry))
    }
}

// MARK: - Corner

struct NextDepartureCornerView: View {
    let entry: NextDepartureEntry

    var body: some View {
        let next = entry.upcoming.first.map { ComplicationDeparture(departure: $0, now: entry.date) }
        Group {
            if let next {
                Text(next.minutes == 0 ? "Now" : "\(next.minutes)′")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .widgetCurvesContent()
                    .widgetLabel {
                        Text("\(next.departure.lineName) \(next.destination(at: entry.stop))")
                    }
            } else {
                Image(systemName: "bus.fill")
                    .font(.title3)
                    .widgetAccentable()
                    .widgetLabel { Text(entry.stop?.displayName ?? "Verkéier") }
            }
        }
        .accessibilityLabel(ComplicationSpeech.text(for: entry))
    }
}

// MARK: - Inline

struct NextDepartureInlineView: View {
    let entry: NextDepartureEntry

    var body: some View {
        if let next = entry.upcoming.first.map({ ComplicationDeparture(departure: $0, now: entry.date) }) {
            Text("\(next.departure.lineName) \(next.destination(at: entry.stop)) · \(next.minutesText)")
        } else {
            Text(entry.stop?.displayName ?? "Verkéier")
        }
    }
}

// MARK: - Rectangular

struct NextDepartureRectangularView: View {
    let entry: NextDepartureEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(entry.stop?.displayName ?? "Verkéier")
                .font(.headline)
                .lineLimit(1)
                .widgetAccentable()
            let upcoming = entry.upcoming.prefix(2).map { ComplicationDeparture(departure: $0, now: entry.date) }
            if upcoming.isEmpty {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            } else {
                ForEach(Array(upcoming.enumerated()), id: \.offset) { index, next in
                    row(next, isFirst: index == 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ComplicationSpeech.text(for: entry))
    }

    private func row(_ next: ComplicationDeparture, isFirst: Bool) -> some View {
        HStack(spacing: 4) {
            Text(next.departure.lineName)
                .fontWeight(.bold)
                .foregroundStyle(next.mode.tint)
                .widgetAccentable()
            Text(next.destination(at: entry.stop))
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(next.minutesText)
                .monospacedDigit()
                .foregroundStyle(next.isLate ? .orange : .primary)
        }
        .font(isFirst ? .body : .footnote)
        .foregroundStyle(isFirst ? .primary : .secondary)
    }

    private var message: String {
        switch entry.content {
        case .noFavourites: "Add a favourite stop on iPhone."
        case .unavailable: "Departures unavailable"
        case .departures: "No departures soon"
        }
    }
}

// MARK: - VoiceOver

enum ComplicationSpeech {
    static func text(for entry: NextDepartureEntry) -> String {
        guard !entry.upcoming.isEmpty else {
            switch entry.content {
            case .noFavourites: return "No favourite stops"
            case .unavailable: return "\(entry.stop?.displayName ?? "Stop"): departures unavailable"
            case .departures: return "\(entry.stop?.displayName ?? "Stop"): no departures soon"
            }
        }
        let spoken = entry.upcoming.prefix(2).map { departure in
            let next = ComplicationDeparture(departure: departure, now: entry.date)
            let when = next.minutes == 0 ? "now" : next.minutes == 1 ? "in 1 minute" : "in \(next.minutes) minutes"
            return "\(next.mode.spokenName) \(departure.lineName) to \(next.destination(at: entry.stop)), \(when)"
        }
        return "\(entry.stop?.displayName ?? "Stop"): " + spoken.joined(separator: "; then ")
    }
}

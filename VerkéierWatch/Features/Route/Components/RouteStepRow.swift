import SwiftUI

/// One ride of the route: the line and where it heads, when it leaves, and
/// where to get off. Two short lines, so the whole route fits a few crown turns.
struct RouteRideRow: View {
    let leg: WatchRoute.Leg
    var isDone = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                LineBadge(name: leg.lineName ?? leg.mode.spokenName, mode: leg.mode, size: .small)
                Text(leg.headsign ?? leg.destinationName)
                    .font(.headline)
                    .lineLimit(1)
                    .strikethrough(leg.isCancelled)
                Spacer(minLength: 2)
                if let departure = leg.departure {
                    RouteTimeText(date: departure, color: timeColor)
                }
            }
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .opacity(isDone ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var detail: String {
        if leg.isCancelled { return "Cancelled" }
        return leg.destinationName.isEmpty ? "Get off at the last stop" : "Off at \(leg.destinationName)"
    }

    private var timeColor: Color {
        leg.isCancelled ? .red : DelayStyle.color(delayMinutes: leg.delayMinutes, isCancelled: false)
    }

    private var accessibilityText: String {
        var parts = ["\(leg.mode.spokenName) \(leg.lineName ?? "")"]
        if let headsign = leg.headsign { parts.append("toward \(headsign)") }
        if let departure = leg.departure {
            parts.append("from \(leg.originName) at \(departure.formatted(date: .omitted, time: .shortened))")
        }
        parts.append(leg.isCancelled ? "cancelled" : "get off at \(leg.destinationName)")
        if let delay = leg.delayMinutes, delay > 0 { parts.append("\(delay) minutes late") }
        return parts.joined(separator: ", ")
    }
}

/// A walk or bike leg between rides: a single quiet line that also says
/// where the next ride leaves from.
struct RouteWalkRow: View {
    let leg: WatchRoute.Leg
    var isDone = false
    /// Whether to name where the walk ends; not for the last walk, which the
    /// arrival row already names.
    var namesDestination = true

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: leg.mode.symbolName)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .lineLimit(2)
        .opacity(isDone ? 0.45 : 1)
    }

    private var text: String {
        let verb = leg.mode == .bike ? "Bike" : "Walk"
        let walk = leg.durationMinutes.map { "\(verb) \($0) min" } ?? verb
        guard namesDestination, !leg.destinationName.isEmpty else { return walk }
        return "\(walk) to \(leg.destinationName)"
    }
}

/// The end of the route: where it arrives and when.
struct RouteArrivalRow: View {
    let title: String
    let arrival: Date?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flag.checkered")
                .foregroundStyle(.red)
            Text(title)
                .font(.headline)
                .lineLimit(2)
            Spacer(minLength: 2)
            if let arrival {
                RouteTimeText(date: arrival, color: .primary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A clock time that never wraps.
struct RouteTimeText: View {
    let date: Date
    let color: Color

    var body: some View {
        Text(date, format: .dateTime.hour().minute())
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(color)
            .fixedSize()
    }
}

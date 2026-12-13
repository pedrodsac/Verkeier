import SwiftUI

/// What to do right now on the route, with a large countdown: the one thing
/// a glance at the wrist has to answer.
struct RouteNowCard: View {
    let route: WatchRoute
    let step: WatchRouteStep
    let now: Date

    private var tint: Color { step.line?.mode.tint ?? .green }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(eyebrow, systemImage: symbolName)
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(tint)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let line = step.line, step.kind != .walk {
                    LineBadge(name: line.lineName ?? line.mode.spokenName, mode: line.mode)
                }
                Text(title)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }

            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if step.kind != .arrive {
                HStack(alignment: .lastTextBaseline) {
                    CountdownLabel(date: step.target, now: now, style: .hero)
                    Spacer(minLength: 4)
                    if let target = step.target {
                        Text(target, format: .dateTime.hour().minute())
                            .font(.footnote.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let warning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(warningColor)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.22).gradient, in: .rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var eyebrow: String {
        switch step.kind {
        case .walk: step.leg?.mode == .bike ? "Ride" : "Walk"
        case .board: "Next ride"
        case .ride: "On board"
        case .arrive: "Arrived"
        }
    }

    private var symbolName: String {
        switch step.kind {
        case .walk: step.leg?.mode.symbolName ?? "figure.walk"
        case .board, .ride: step.line?.mode.symbolName ?? "tram.fill"
        case .arrive: "flag.checkered"
        }
    }

    private var title: String {
        switch step.kind {
        case .walk:
            let place = step.leg?.destinationName ?? ""
            return place.isEmpty || step.nextTransit == nil ? "To \(route.destinationTitle)" : "To \(place)"
        case .board: return "at \(step.leg?.originName ?? "the stop")"
        case .ride: return "Get off at \(step.leg?.destinationName ?? "your stop")"
        case .arrive: return route.destinationTitle
        }
    }

    private var subtitle: String? {
        switch step.kind {
        case .walk:
            guard let next = step.nextTransit else { return nil }
            let line = next.lineName ?? next.mode.spokenName
            if let departure = step.leg?.departure, departure > now {
                return "Leave by \(departure.formatted(date: .omitted, time: .shortened)) for \(line)"
            }
            return "for \(line)" + (next.headsign.map { " toward \($0)" } ?? "")
        case .board:
            var parts: [String] = []
            if let headsign = step.leg?.headsign { parts.append("Toward \(headsign)") }
            if let platform = step.leg?.platform { parts.append("Platform \(platform)") }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        case .ride:
            return step.leg?.headsign.map { "Toward \($0)" }
        case .arrive:
            return step.target.map { "Arrived \($0.formatted(date: .omitted, time: .shortened))" }
        }
    }

    private var warning: String? {
        if step.line?.isCancelled == true { return "Cancelled" }
        if route.hasDisruption(at: now) { return "Connection at risk" }
        guard let delay = step.line?.delayMinutes, delay >= 2 else { return nil }
        return "\(delay) min late"
    }

    private var warningColor: Color {
        step.line?.isCancelled == true || route.hasDisruption(at: now) ? .red : .orange
    }
}

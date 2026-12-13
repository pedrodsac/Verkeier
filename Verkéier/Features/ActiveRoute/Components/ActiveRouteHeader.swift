import SwiftUI

/// The pinned route's always-visible part: what to do next, where, and when,
/// over a bar showing the whole journey or the problem that blocks it.
struct ActiveRouteHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let route: ActiveRoute
    let now: Date
    let isStale: Bool

    private var step: ActiveRouteStep { route.currentStep(at: now) }

    var body: some View {
        let step = step
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                ActiveRouteStepTile(step: step)

                VStack(alignment: .leading, spacing: 1) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text(step.instruction)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(step.stopName)
                        .font(.title3.weight(.bold))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                countdown(step)
            }

            Group {
                if let alert = route.alert(at: now) {
                    alertRow(alert)
                } else {
                    journeyRow
                }
            }
            .frame(minHeight: 24)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    // MARK: Countdown

    private func countdown(_ step: ActiveRouteStep) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            if step.kind == .arrive {
                Text((step.time ?? now), format: .dateTime.hour().minute())
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
            } else if let time = step.time {
                minutes(until: time, cancelled: step.isCancelled)
                if let status = status(step, time: time) {
                    Text(status.text)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(status.color)
                        .monospacedDigit()
                }
            }
        }
        .fixedSize()
    }

    @ViewBuilder
    private func minutes(until time: Date, cancelled: Bool) -> some View {
        let minutes = SharedDepartureTiming.countdownMinutes(until: time, from: now)
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            if minutes <= 0 {
                Text("Now")
                    .font(.title2.weight(.bold))
            } else {
                Text(minutes, format: .number)
                    .font(.title2.weight(.bold))
                    .contentTransition(.numericText(countsDown: true))
                Text("min")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .monospacedDigit()
        .strikethrough(cancelled)
    }

    /// The clock time under the countdown, coloured by its live status: green
    /// on time, orange late, red cancelled, grey without fresh live data.
    private func status(_ step: ActiveRouteStep, time: Date) -> (text: String, color: Color)? {
        if step.isCancelled { return ("Cancelled", .red) }
        if let leaveBy = step.leaveBy {
            return leaveBy.timeIntervalSince(now) < 60
                ? ("Leave now", .green)
                : ("Leave \(leaveBy.formatted(date: .omitted, time: .shortened))", .secondary)
        }
        let clock = time.formatted(date: .omitted, time: .shortened)
        guard step.hasLiveTime, !isStale else { return (clock, .secondary) }
        if let delay = step.delayMinutes, delay > 0 { return ("\(clock) +\(delay)", .orange) }
        return (clock, .green)
    }

    // MARK: Second row

    private var journeyRow: some View {
        HStack(spacing: 10) {
            ActiveRouteJourneyBar(progress: ActiveRouteProgress(legs: route.option.plan.legs, at: now))
            if let arrival = route.finalArrival {
                Text("\(now >= arrival ? "Arrived" : "Arrive") \(arrival.formatted(date: .omitted, time: .shortened))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
    }

    private func alertRow(_ alert: ActiveRouteAlert) -> some View {
        let tint: Color = alert.isBlocking ? .red : .orange
        return Label {
            Text(alert.message)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(tint)
        }
        .font(.footnote.weight(.semibold))
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.14), in: .rect(cornerRadius: 12, style: .continuous))
    }

    // MARK: Accessibility

    var accessibilityLabel: String {
        let step = step
        var parts = ["Active route to \(route.destinationTitle)", "Next: \(step.title)"]
        if let detail = step.detail, step.kind != .arrive { parts.append(detail) }
        if let time = step.time, step.kind != .arrive {
            let minutes = SharedDepartureTiming.countdownMinutes(until: time, from: now)
            parts.append(minutes <= 0 ? "now" : "in \(minutes) \(minutes == 1 ? "minute" : "minutes")")
            if step.isCancelled {
                parts.append("Cancelled")
            } else if step.hasLiveTime, !isStale, let delay = step.delayMinutes {
                parts.append(delay > 0 ? "\(delay) \(delay == 1 ? "minute" : "minutes") late" : "On time")
            }
        }
        if let alert = route.alert(at: now) { parts.append(alert.message) }
        if let arrival = route.finalArrival, step.kind != .arrive {
            parts.append("Arrive at \(arrival.formatted(date: .omitted, time: .shortened))")
        }
        if isStale { parts.append("Live times may be out of date") }
        return parts.joined(separator: ", ")
    }
}

/// The step's leading tile: the line badge for a ride, a figure for a walk,
/// a flag on arrival.
struct ActiveRouteStepTile: View {
    let step: ActiveRouteStep

    var body: some View {
        content
            .font(.headline.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(foreground)
            .padding(4)
            .frame(width: 44, height: 44)
            .background(background.gradient, in: .rect(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch step.kind {
        case .board, .ride:
            if step.mode == .funicular {
                Image(systemName: "cablecar")
            } else {
                Text(step.lineName ?? "")
            }
        case .walk:
            Image(systemName: step.isBikeShare ? "bicycle" : "figure.walk")
        case .arrive:
            Image(systemName: "flag.checkered")
        }
    }

    private var background: Color {
        switch step.kind {
        case .board, .ride: step.isCancelled ? .red : (step.mode?.tint ?? .accentColor)
        case .walk: step.isBikeShare ? TransportMode.bicycle.tint : TransportMode.walking.tint
        case .arrive: Color(uiColor: .label)
        }
    }

    private var foreground: Color {
        step.kind == .arrive ? Color(uiColor: .systemBackground) : .white
    }
}

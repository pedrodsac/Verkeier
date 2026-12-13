import SwiftUI

/// The started route on the home list: where it goes, the next step with its
/// countdown, and the whole route as a strip of lines.
struct RouteSummaryCard: View {
    let route: WatchRoute
    let now: Date

    var body: some View {
        let step = route.currentStep(at: now)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: "location.north.line.fill")
                    .foregroundStyle(.green)
                Text(route.destinationTitle)
                    .lineLimit(1)
            }
            .font(.caption2.weight(.semibold))
            .textCase(.uppercase)

            HStack(alignment: .center, spacing: 6) {
                Text(instruction(step))
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if step.kind != .arrive {
                    CountdownLabel(date: step.target, now: now, tint: tint(step))
                }
            }

            RouteStrip(legs: route.legs, currentLegIndex: step.legIndex)

            if route.hasDisruption(at: now) {
                Label("Connection at risk", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the whole route")
    }

    private func instruction(_ step: WatchRouteStep) -> String {
        let line = step.line?.lineName ?? step.line?.mode.spokenName ?? ""
        switch step.kind {
        case .walk:
            return step.nextTransit == nil ? "Walk to destination" : "Walk to \(line)"
        case .board: return "Board \(line)"
        case .ride: return "Off at \(step.leg?.destinationName ?? "your stop")"
        case .arrive: return "Arrived"
        }
    }

    private func tint(_ step: WatchRouteStep) -> Color {
        if step.line?.isCancelled == true { return .red }
        return step.line.map { DelayStyle.color(delayMinutes: $0.delayMinutes, isCancelled: false) } ?? .primary
    }
}

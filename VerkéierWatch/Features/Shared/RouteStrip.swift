import SwiftUI

/// The whole route on one line: each ride as its line badge, walks as a small
/// figure, joined by chevrons. When that does not fit, walks are dropped, and
/// then rides beyond the first few are summarised as "+2".
struct RouteStrip: View {
    let legs: [WatchRoute.Leg]
    /// Legs before this index are done and shown dimmed.
    var currentLegIndex: Int = 0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            strip(items(includingWalks: true, maxRides: .max))
            strip(items(includingWalks: false, maxRides: .max))
            strip(items(includingWalks: false, maxRides: 2))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private enum Item: Hashable {
        case walk(isDone: Bool)
        case ride(WatchRoute.Leg, isDone: Bool)
        case more(Int)
    }

    private func items(includingWalks: Bool, maxRides: Int) -> [Item] {
        var result: [Item] = []
        var rides = 0
        for (index, leg) in legs.enumerated() {
            let isDone = index < currentLegIndex
            if leg.isTransit {
                rides += 1
                if rides <= maxRides { result.append(.ride(leg, isDone: isDone)) }
            } else if includingWalks, leg.durationMinutes ?? 0 >= 1 {
                result.append(.walk(isDone: isDone))
            }
        }
        if rides > maxRides { result.append(.more(rides - maxRides)) }
        return result
    }

    private func strip(_ items: [Item]) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Image(systemName: "chevron.compact.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                switch item {
                case .walk(let isDone):
                    Image(systemName: "figure.walk")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .opacity(isDone ? 0.4 : 1)
                case .ride(let leg, let isDone):
                    LineBadge(name: leg.lineName ?? leg.mode.spokenName, mode: leg.mode, size: .small)
                        .opacity(isDone ? 0.4 : 1)
                case .more(let count):
                    Text("+\(count)").font(.caption2.bold()).foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize()
    }

    private var accessibilityText: String {
        let rides = legs.filter(\.isTransit).map { "\($0.mode.spokenName) \($0.lineName ?? "")" }
        return rides.isEmpty ? "Walking route" : "Route by " + rides.joined(separator: ", then ")
    }
}

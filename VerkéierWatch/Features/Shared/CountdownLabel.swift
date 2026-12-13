import SwiftUI

/// Minutes until a time, as the iPhone app counts them: "Now" in the last
/// minute, otherwise whole minutes rounded down.
///
/// It takes `now` from its screen's `TimelineView` rather than running its
/// own: a timeline nested in a list row keeps watchOS re-rendering nonstop.
struct CountdownLabel: View {
    let date: Date?
    let now: Date
    var style: Style = .stacked
    var tint: Color = .primary

    enum Style {
        /// A large number over "min", for trailing columns.
        case stacked
        /// "4 min" on one line.
        case inline
        /// A very large number, for the route's current step.
        case hero
    }

    var body: some View {
        content(minutes: date.map { SharedDepartureTiming.countdownMinutes(until: $0, from: now) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private func content(minutes: Int?) -> some View {
        switch (style, minutes) {
        case (_, nil):
            Text("–").font(.headline).foregroundStyle(.secondary)
        case (.inline, 0?), (.stacked, 0?):
            Text("Now").font(.headline).foregroundStyle(tint)
        case (.hero, 0?):
            Text("Now").font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(tint)
        case (.inline, let minutes?):
            Text("\(minutes) min").font(.headline).monospacedDigit().foregroundStyle(tint)
        case (.stacked, let minutes?):
            VStack(spacing: -3) {
                Text(minutes, format: .number)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                Text("min").font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(tint)
        case (.hero, let minutes?):
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(minutes, format: .number)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                Text("min").font(.system(.footnote, design: .rounded, weight: .semibold))
            }
            .foregroundStyle(tint)
        }
    }

    private var accessibilityText: String {
        guard let date else { return "No time" }
        let minutes = SharedDepartureTiming.countdownMinutes(until: date, from: now)
        return minutes == 0 ? "Now" : minutes == 1 ? "In 1 minute" : "In \(minutes) minutes"
    }
}

extension Date {
    /// How often screens with countdowns update.
    static let countdownInterval: TimeInterval = 15

    /// A fixed start for periodic timelines, set once at launch. A start of
    /// `.now` builds a new schedule on every body update, so the timeline
    /// never settles; a start far in the past makes each update step through
    /// years of entries.
    static let timelineAnchor = Date.now
}

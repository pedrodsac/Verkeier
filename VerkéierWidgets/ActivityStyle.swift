import SwiftUI
import WidgetKit

/// Shared look of the Live Activities: line colours, badges, status chips
/// and countdowns, so the departure and route activities read as one family.
enum ActivityStyle {
    static func lineColor(_ kind: LineKind?) -> Color {
        switch kind {
        case .tram: .orange
        case .train: .red
        case .bus, nil: .blue
        }
    }

    static func modeSymbol(_ kind: LineKind?) -> String {
        switch kind {
        case .tram: "tram.fill"
        case .train: "train.side.front.car"
        case .bus, nil: "bus.fill"
        }
    }

    /// The Lock Screen card is always dark, whatever the system appearance.
    static let lockScreenBackground = Color(white: 0.11).opacity(0.92)
}

/// How a departure or step is doing. The countdown carries it as a colour:
/// green on time, orange late, red cancelled, white without live data.
struct ActivityStatus: Equatable {
    enum Tone { case good, late, cancelled, noLiveData }

    let text: String
    let tone: Tone

    var color: Color {
        switch tone {
        case .good: .green
        case .late: .orange
        case .cancelled: .red
        case .noLiveData: .white
        }
    }

    /// Once the activity has not been updated in time, its times are no longer live.
    func stale(_ isStale: Bool) -> ActivityStatus {
        isStale && tone != .cancelled ? .init(text: String(localized: "Not live"), tone: .noLiveData) : self
    }
}

extension DepartureActivityAttributes.ContentState {
    var status: ActivityStatus {
        if isCancelled { return .init(text: statusText, tone: .cancelled) }
        if (delayMinutes ?? 0) > 0 { return .init(text: statusText, tone: .late) }
        if delayMinutes != nil { return .init(text: statusText, tone: .good) }
        return .init(text: statusText, tone: .noLiveData)
    }
}

extension RouteActivityAttributes.ContentState {
    var status: ActivityStatus {
        if isCancelled { return .init(text: statusText, tone: .cancelled) }
        if isDisrupted || (delayMinutes ?? 0) > 0 { return .init(text: statusText, tone: .late) }
        if delayMinutes != nil { return .init(text: statusText, tone: .good) }
        return .init(text: statusText, tone: .noLiveData)
    }
}

/// A line number on its line colour, with the vehicle's symbol where there is room.
struct ActivityLineBadge: View {
    enum Size {
        /// Compact Dynamic Island: a small capsule beside the camera.
        case compact
        /// Expanded Dynamic Island: as tall as the camera pill.
        case island
        /// Lock Screen: a square tile filled by the line number.
        case tile
    }

    let line: String
    let kind: LineKind?
    let size: Size

    var body: some View {
        content
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .background(ActivityStyle.lineColor(kind).gradient, in: shape)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Line \(line)"))
    }

    @ViewBuilder
    private var content: some View {
        switch size {
        case .compact:
            Text(line)
                .font(.caption.weight(.heavy))
                .padding(.horizontal, 7)
                .frame(minWidth: 26, maxWidth: 52, minHeight: 22)
        case .island:
            HStack(spacing: 4) {
                Image(systemName: ActivityStyle.modeSymbol(kind))
                    .font(.footnote.weight(.bold))
                Text(line)
                    .font(.headline.weight(.heavy))
            }
            .padding(.horizontal, 10)
            .frame(minWidth: 52, minHeight: 32)
        case .tile:
            Text(line)
                .font(.system(size: 28, weight: .heavy))
                .padding(.horizontal, 5)
                .frame(width: 52, height: 52)
        }
    }

    private var shape: some Shape {
        switch size {
        case .compact: AnyShape(Capsule())
        case .island: AnyShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        case .tile: AnyShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
    }
}

/// A live countdown to `date`, or a symbol when there is nothing to count down to.
struct ActivityCountdownText: View {
    let date: Date?
    var replacement: String?
    var alignment: TextAlignment = .trailing

    var body: some View {
        Group {
            if let replacement {
                Image(systemName: replacement)
            } else if let date {
                Text(timerInterval: Date.now...max(date, Date.now), countsDown: true)
                    .monospacedDigit()
                    .multilineTextAlignment(alignment)
            } else {
                Text(verbatim: "—")
            }
        }
        .lineLimit(1)
    }
}

/// The Lock Screen's second row: a large countdown in the status colour with
/// its meaning below, and a clock time on the right.
struct ActivityCountdownRow: View {
    let date: Date?
    var replacement: String?
    let caption: Text
    var captionColor: Color = .secondary
    let status: ActivityStatus
    let time: Text?

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                ActivityCountdownText(date: date, replacement: replacement, alignment: .leading)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(status.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                caption
                    .font(.caption.weight(captionColor == .secondary ? .regular : .semibold))
                    .foregroundStyle(captionColor)
                    .lineLimit(1)
            }

            if let time {
                time
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
        // The colour alone does not tell VoiceOver how the ride is doing.
        .accessibilityValue(Text(LocalizedStringKey(status.text)))
    }
}

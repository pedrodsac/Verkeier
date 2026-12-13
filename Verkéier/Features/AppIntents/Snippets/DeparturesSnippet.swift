import AppIntents
import SwiftUI

/// The departure board Siri and Shortcuts show. The system performs it again
/// after each of its buttons, so it only reads.
@available(iOS 26.0, *)
struct DeparturesSnippetIntent: SnippetIntent {
    static let title: LocalizedStringResource = "Departures"
    static let isDiscoverable = false

    @Parameter(title: "Stop")
    var stop: FavouriteStopEntity

    @Parameter(title: "Line")
    var line: String?

    @Dependency private var service: TransitIntentService

    init() {}

    init(stop: FavouriteStopEntity, line: String?) {
        self.stop = stop
        self.line = line
    }

    @MainActor
    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let now = Date.now
        let board = try await service.board(forStopWithID: stop.id).upcoming(at: now, line: line)
        return .result(
            view: DeparturesSnippetView(
                board: board,
                stop: stop,
                trackedDepartureID: service.trackedDepartureID,
                now: now
            )
        )
    }
}

struct DeparturesSnippetView: View {
    let board: IntentDepartureBoard
    let stop: FavouriteStopEntity
    let trackedDepartureID: String?
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if board.departures.isEmpty {
                Text("No upcoming departures")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            // Siri's card cuts off what is taller than about this.
            ForEach(board.departures.prefix(3), id: \.id) { departure in
                DepartureSnippetRow(
                    departure: departure,
                    isTracked: departure.id == trackedDepartureID,
                    now: now
                )
            }
            buttons
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: stop.symbolName)
                .accessibilityHidden(true)
            Text(board.stop.displayName)
                .lineLimit(1)
            Spacer(minLength: 8)
            Label(
                board.isLive ? "Live" : "Timetable",
                systemImage: board.isLive ? "dot.radiowaves.left.and.right" : "calendar"
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(board.isLive ? .green : .orange)
        }
        .font(.headline)
    }

    @ViewBuilder
    private var buttons: some View {
        HStack {
            if board.departures.contains(where: { $0.id == trackedDepartureID }) {
                Button(intent: StopTrackingDepartureIntent()) {
                    Text("Stop Tracking").frame(maxWidth: .infinity)
                }
            } else if board.isLive, board.departures.contains(where: { !$0.isCancelled }) {
                Button(intent: TrackNextDepartureControlIntent(stopID: stop.id)) {
                    Text("Track Next").frame(maxWidth: .infinity)
                }
            }
            Button(intent: OpenStopIntent(target: stop)) {
                Text("Open").frame(maxWidth: .infinity)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
    }
}

private struct DepartureSnippetRow: View {
    let departure: Departure
    let isTracked: Bool
    let now: Date

    var body: some View {
        HStack(spacing: 12) {
            Text(departure.lineName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(minWidth: 30)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(lineColor, in: .rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(departure.displayDestination)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                detail
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if isTracked {
                Image(systemName: "livephoto")
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Tracked")
            }
            countdown
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var time: Date? { departure.realtimeDeparture ?? departure.scheduledDeparture }

    @ViewBuilder
    private var detail: some View {
        let clock = time?.formatted(date: .omitted, time: .shortened) ?? ""
        if let platform = departure.platform, !platform.isEmpty {
            Text("\(clock) · Platform \(platform)")
        } else {
            Text(verbatim: clock)
        }
    }

    @ViewBuilder
    private var countdown: some View {
        if departure.isCancelled {
            Text("Cancelled").foregroundStyle(.red)
        } else if let time {
            let minutes = SharedDepartureTiming.countdownMinutes(until: time, from: now)
            Group {
                if minutes == 0 {
                    Text("Now")
                } else if minutes < 60 {
                    Text("\(minutes) min")
                } else {
                    Text(time, format: .dateTime.hour().minute())
                }
            }
            .foregroundStyle((departure.delayMinutes ?? 0) > 0 ? .orange : .primary)
        }
    }

    private var lineColor: Color {
        switch departure.lineKind {
        case .tram: .orange
        case .train: .red
        case .bus, nil: .blue
        }
    }
}

import AppIntents
import Foundation

/// What Siri says about a departure board.
enum DepartureDialog {
    static func dialog(for board: IntentDepartureBoard, now: Date) -> IntentDialog {
        IntentDialog(
            full: "\(text(for: board, now: now))",
            supporting: "Next departures from \(board.stop.displayName)"
        )
    }

    /// The next departure in full, the one after it in short, and a warning
    /// when the times are not live.
    static func text(for board: IntentDepartureBoard, now: Date) -> String {
        let stop = board.stop.displayName
        let running = board.departures.filter { !$0.isCancelled }
        guard let next = running.first, let time = next.displayTime else {
            return String(localized: "There are no upcoming departures from \(stop).")
        }

        var sentences = [sentence(for: next, at: time, from: stop, now: now)]
        if let delay = next.delayMinutes, delay > 0 {
            sentences.append(String(localized: "That's \(minutes(delay)) late."))
        }
        if let cancelled = board.departures.first, cancelled.isCancelled, let time = cancelled.displayTime {
            sentences.append(
                String(
                    localized:
                        "Line \(cancelled.lineName) to \(cancelled.displayDestination) at \(clock(time)) is cancelled."
                )
            )
        }
        if running.count > 1, let time = running[1].displayTime {
            sentences.append(
                String(
                    localized: "Then line \(running[1].lineName) to \(running[1].displayDestination) at \(clock(time))."
                )
            )
        }
        if !board.isLive {
            sentences.append(String(localized: "Live times aren't available, so these are from the timetable."))
        }
        return sentences.joined(separator: " ")
    }

    /// Confirms which departure is now tracked.
    static func tracking(_ departure: Departure, from stop: IntentStop, now: Date) -> IntentDialog {
        guard let time = departure.displayTime else {
            return "Tracking started. Line \(departure.lineName) to \(departure.displayDestination)."
        }
        return "Tracking started. \(sentence(for: departure, at: time, from: stop.displayName, now: now))"
    }

    private static func sentence(for departure: Departure, at time: Date, from stop: String, now: Date) -> String {
        let line = departure.lineName
        let destination = departure.displayDestination
        let countdown = SharedDepartureTiming.countdownMinutes(until: time, from: now)
        return switch countdown {
        case 0:
            String(localized: "Line \(line) to \(destination) is leaving \(stop) now.")
        case ..<60:
            String(
                localized: "Line \(line) to \(destination) leaves \(stop) in \(minutes(countdown)), at \(clock(time))."
            )
        default:
            String(localized: "Line \(line) to \(destination) leaves \(stop) at \(clock(time)).")
        }
    }

    private static func minutes(_ count: Int) -> String {
        Duration.seconds(count * 60).formatted(.units(allowed: [.minutes], width: .wide))
    }

    private static func clock(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

private extension Departure {
    var displayTime: Date? { realtimeDeparture ?? scheduledDeparture }
}

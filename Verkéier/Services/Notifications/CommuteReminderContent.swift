import Foundation

/// The words of calendar commute reminder notifications.
///
/// Times go through ``timeText`` so tests can fix the format.
nonisolated struct CommuteReminderContent: Sendable {
    var timeText: @Sendable (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }

    func leaveTitle(event: CalendarEventSnapshot, leaveBy: Date) -> String {
        "Leave by \(timeText(leaveBy)) for \(event.displayTitle)"
    }

    func changeTitle(event: CalendarEventSnapshot, leaveBy: Date, earlier: Bool) -> String {
        earlier
            ? "Leave earlier, by \(timeText(leaveBy)), for \(event.displayTitle)"
            : "New route for \(event.displayTitle): leave by \(timeText(leaveBy))"
    }

    func noRouteTitle(event: CalendarEventSnapshot) -> String {
        "No public transport route to \(event.displayTitle)"
    }

    func noRouteBody(arriveBy: Date) -> String {
        "Verkéier found no connection arriving by \(timeText(arriveBy)). Open the planner to try other times."
    }

    /// The route on the first line, how fresh it is on the second.
    func body(for option: RouteOption, updatedAt: Date) -> String {
        "\(routeLine(for: option))\n\(freshnessLine(for: option, updatedAt: updatedAt))"
    }

    func routeLine(for option: RouteOption) -> String {
        let arrival = option.arrivalTime.map { " · arrive \(timeText($0))" } ?? ""
        guard let ride = option.transitLegs.first else {
            let seconds =
                option.arrivalTime.flatMap { arrival in
                    option.departureTime.map { arrival.timeIntervalSince($0) }
                } ?? 0
            let minutes = DurationDisplay.minutes(seconds, rounding: .up) ?? 1
            return "Walk \(minutes) min\(arrival)"
        }
        let line = ride.routeShortName ?? ride.routeName
        let vehicle = [ride.mode.displayName, line].compactMap { $0 }.joined(separator: " ")
        let stop = ride.origin.name.map { " from \($0)" } ?? ""
        let departure =
            (ride.realtimeDepartureTime ?? ride.scheduledDepartureTime ?? ride.departureTime)
            .map { " at \(timeText($0))" } ?? ""
        return "\(vehicle)\(stop)\(departure)\(arrival)"
    }

    func freshnessLine(for option: RouteOption, updatedAt: Date) -> String {
        let updated = "Updated \(timeText(updatedAt))"
        let rides = option.transitLegs
        guard let first = rides.first else { return updated }
        if rides.allSatisfy({ $0.liveStatus == .scheduled || $0.liveStatus == .unknown }) {
            return "\(updated) · timetable only"
        }
        if let delay = first.delayMinutes, delay > 0 {
            return "\(updated) · \(delay) min late"
        }
        return updated
    }
}

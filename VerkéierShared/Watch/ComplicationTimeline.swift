import Foundation

/// When a next-departure complication needs a new entry.
nonisolated enum ComplicationTimeline {
    /// Departures whose countdowns get entries; the complications show two.
    static let trackedDepartures = 3

    /// The moments a shown countdown changes: each whole minute before a
    /// departure, when it turns to "Now", and when it leaves the list.
    static func entryDates(for departures: [SharedWidgetDeparture], from now: Date, until end: Date) -> [Date] {
        var dates: Set<Date> = [now]
        var tracked = 0
        for departure in departures where !departure.isCancelled {
            guard let time = departure.displayDepartureDate, SharedDepartureTiming.isVisible(time, at: now) else {
                continue
            }
            guard tracked < trackedDepartures else { break }
            tracked += 1
            var change = time.addingTimeInterval(-60)
            while change > now {
                if change < end { dates.insert(change) }
                change.addTimeInterval(-60)
            }
            for moment in [
                time.addingTimeInterval(-30),
                time.addingTimeInterval(SharedDepartureTiming.postDepartureVisibilityInterval),
            ]
            where moment > now && moment < end {
                dates.insert(moment)
            }
        }
        return dates.sorted()
    }
}

extension SharedWidgetDeparture {
    /// The destination as people say it on a small screen: without the
    /// locality when it is the stop's own town (or for trams, which stay in
    /// the city), and never in capitals.
    nonisolated func shortDestination(stopLocality: String?) -> String {
        let full = destination.stationDisplayName
        guard let comma = full.firstIndex(of: ",") else { return full }
        let town = full[..<comma].trimmingCharacters(in: .whitespaces)
        let sameTown = stopLocality.map { town.caseInsensitiveCompare($0) == .orderedSame } ?? false
        return sameTown || lineKind == .tram ? full.stationDisplayName(hidingLocality: true) : full
    }
}

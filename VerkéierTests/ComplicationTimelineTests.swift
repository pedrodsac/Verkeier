import Foundation
import Testing

@testable import Verkeier

@Suite("Complication timeline")
struct ComplicationTimelineTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func departure(
        _ id: String,
        inSeconds seconds: TimeInterval?,
        destination: String = "Luxembourg, Gare Centrale",
        cancelled: Bool = false,
        kind: LineKind? = .bus
    ) -> SharedWidgetDeparture {
        SharedWidgetDeparture(
            id: id,
            lineName: "16",
            destination: destination,
            scheduledDeparture: seconds.map { now.addingTimeInterval($0) },
            realtimeDeparture: nil,
            delayMinutes: nil,
            platform: nil,
            isCancelled: cancelled,
            sourceLabel: nil,
            lineKind: kind
        )
    }

    private func offsets(_ dates: [Date]) -> [TimeInterval] {
        dates.map { $0.timeIntervalSince(now) }
    }

    @Test func entriesFollowEachCountdownChange() {
        let dates = ComplicationTimeline.entryDates(
            for: [departure("a", inSeconds: 200)],
            from: now,
            until: now.addingTimeInterval(3600)
        )
        // 4 min at first, then 3, 2, 1, "Now", and gone a minute after.
        #expect(offsets(dates) == [0, 20, 80, 140, 170, 260])
    }

    @Test func entriesStopAtTheHorizon() {
        let dates = ComplicationTimeline.entryDates(
            for: [departure("a", inSeconds: 7200)],
            from: now,
            until: now.addingTimeInterval(300)
        )
        #expect(dates.allSatisfy { $0 < now.addingTimeInterval(300) })
        #expect(dates.first == now)
    }

    @Test func cancelledAndPastDeparturesAreSkipped() {
        let dates = ComplicationTimeline.entryDates(
            for: [
                departure("gone", inSeconds: -120),
                departure("cancelled", inSeconds: 100, cancelled: true),
                departure("unknown", inSeconds: nil),
            ],
            from: now,
            until: now.addingTimeInterval(3600)
        )
        #expect(dates == [now])
    }

    @Test func onlyTheFirstDeparturesGetEntries() {
        let departures = (1...5).map { departure("\($0)", inSeconds: Double($0) * 600) }
        let dates = ComplicationTimeline.entryDates(for: departures, from: now, until: now.addingTimeInterval(7200))
        let last = departures[ComplicationTimeline.trackedDepartures - 1].scheduledDeparture!
        #expect(dates.last == last.addingTimeInterval(SharedDepartureTiming.postDepartureVisibilityInterval))
    }

    @Test func shortDestinationDropsTheStopsOwnTown() {
        let row = departure("a", inSeconds: 60, destination: "Luxembourg, Gare Centrale")
        #expect(row.shortDestination(stopLocality: "Luxembourg") == "Gare Centrale")
        #expect(row.shortDestination(stopLocality: "Esch-sur-Alzette") == "Luxembourg, Gare Centrale")
        #expect(row.shortDestination(stopLocality: nil) == "Luxembourg, Gare Centrale")
    }

    @Test func shortDestinationDropsTheTownForTrams() {
        let tram = departure("a", inSeconds: 60, destination: "Luxembourg, Stäreplaz", kind: .tram)
        #expect(tram.shortDestination(stopLocality: nil) == "Stäreplaz")
    }
}

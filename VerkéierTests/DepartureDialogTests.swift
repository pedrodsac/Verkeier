import Foundation
import Testing
@testable import Verkeier

/// Checks what Siri says piece by piece: the wording and clock format follow
/// the device's language.
@Suite("Siri departure answers")
@MainActor
struct DepartureDialogTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func namesTheNextTwoDepartures() {
        let text = DepartureDialog.text(
            for: board([departure("16", "Findel", in: 4), departure("T1", "Luxexpo", in: 9), departure("2", "Bonnevoie", in: 12)]),
            now: now
        )
        for expected in ["16", "Findel", "Hamilius", "T1", "Luxexpo", clock(4), clock(9)] {
            #expect(text.contains(expected))
        }
        #expect(!text.contains("Bonnevoie"))
    }

    @Test func anEmptyBoardStillAnswers() {
        #expect(DepartureDialog.text(for: board([]), now: now).contains("Hamilius"))
    }

    @Test func aDelayIsMentioned() {
        let onTime = DepartureDialog.text(for: board([departure("16", "Findel", in: 4, delay: 0)]), now: now)
        let late = DepartureDialog.text(for: board([departure("16", "Findel", in: 4, delay: 7)]), now: now)
        #expect(!onTime.contains("7"))
        #expect(late.hasPrefix(onTime))
        #expect(late.contains("7"))
    }

    @Test func aCancelledDepartureIsNeverTheAnswer() {
        let text = DepartureDialog.text(
            for: board([departure("99", "Kirchberg", in: 2, cancelled: true), departure("16", "Findel", in: 30)]),
            now: now
        )
        let next = text.range(of: "Findel")
        let cancelled = text.range(of: "Kirchberg")
        #expect(next != nil && cancelled != nil)
        if let next, let cancelled { #expect(next.lowerBound < cancelled.lowerBound) }
    }

    @Test func timetableTimesComeWithAWarning() {
        let departures = [departure("16", "Findel", in: 4)]
        let live = DepartureDialog.text(for: board(departures), now: now)
        let timetable = DepartureDialog.text(for: board(departures, isLive: false), now: now)
        #expect(timetable.hasPrefix(live))
        #expect(timetable.count > live.count)
    }

    // MARK: - Fixtures

    private func board(_ departures: [Departure], isLive: Bool = true) -> IntentDepartureBoard {
        IntentDepartureBoard(
            stop: IntentStop(
                stop: Stop(
                    id: "a",
                    name: "Hamilius",
                    location: LocationPoint(latitude: 49.61, longitude: 6.13),
                    dataSource: .gtfs
                )
            ),
            departures: departures,
            fetchedAt: now,
            isLive: isLive
        )
    }

    private func departure(
        _ line: String,
        _ destination: String,
        in minutes: Double,
        delay: Int? = nil,
        cancelled: Bool = false
    ) -> Departure {
        Departure(
            id: line,
            stopId: "a",
            lineName: line,
            destination: destination,
            scheduledDeparture: now.addingTimeInterval(minutes * 60),
            delayMinutes: delay,
            isCancelled: cancelled,
            dataSource: .atpOpenAPI
        )
    }

    private func clock(_ minutes: Double) -> String {
        now.addingTimeInterval(minutes * 60).formatted(date: .omitted, time: .shortened)
    }
}

#if DEBUG
import Foundation
import Testing

@testable import Verkeier

struct NavigationTestSummaryTests {
    private let start = Date(timeIntervalSince1970: 1_797_900_000)

    @Test func rotatesThroughOneFiveAndTenSeconds() {
        let pace = NavigationTestPace.rotating
        #expect(pace.interval(at: 0) == 1)
        #expect(pace.interval(at: 179) == 1)
        #expect(pace.interval(at: 180) == 5)
        #expect(pace.interval(at: 360) == 10)
        #expect(pace.interval(at: 540) == 1)
        #expect(NavigationTestPace.everyFiveSeconds.interval(at: 1_000) == 5)
    }

    @Test func distanceCountsDownInTenMetreStepsAndStartsAgain() {
        #expect(NavigationTestDistance.toNextTurn(travelled: 0) == 300)
        #expect(NavigationTestDistance.toNextTurn(travelled: 221) == 80)
        #expect(NavigationTestDistance.toNextTurn(travelled: 298) == 10)
        #expect(NavigationTestDistance.toNextTurn(travelled: 301) == 300)
    }

    @Test func countsUpdatesThatWereDrawnAndHowFarApart() throws {
        // Five updates a second apart. Number 3 is never drawn, number 2 twice.
        let sent = (1...5).map { sent($0, at: Double($0), interval: 1) }
        let drawn = [(1, 1.2), (2, 2.2), (2, 2.9), (4, 4.2), (5, 5.2)].map { drawn($0, at: $1) }
        let pace = try #require(NavigationTestSummary(records: sent + drawn).paces.first)

        #expect(pace.sent == 5)
        #expect(pace.drawn == 4)
        #expect(pace.drawnSmall == 0)
        #expect(isClose(pace.typicalDelay, 0.2))
        #expect(isClose(pace.typicalGap, 1))
        #expect(isClose(pace.longestGap, 2))
    }

    @Test func activityThatStopsBeingDrawnShowsAsALongGap() throws {
        let sent = (0...60).map { sent($0, at: Double($0), interval: 1) }
        let pace = try #require(NavigationTestSummary(records: sent + [drawn(0, at: 0), drawn(1, at: 1)]).paces.first)
        #expect(pace.drawn == 2)
        #expect(isClose(pace.longestGap, 59))
    }

    @Test func activityThatIsNeverDrawnShowsTheWholeTimeAsAGap() throws {
        let sent = (0...30).map { sent($0, at: Double($0), interval: 1) }
        let pace = try #require(NavigationTestSummary(records: sent).paces.first)
        #expect(pace.drawn == 0)
        #expect(pace.typicalDelay == nil)
        #expect(isClose(pace.longestGap, 30))
    }

    @Test func timeBetweenTwoBlocksIsNotCountedAsAGap() throws {
        let records =
            [sent(1, at: 0, interval: 1), sent(2, at: 1, interval: 1)]
            + [sent(3, at: 2, interval: 5), sent(4, at: 7, interval: 5)]
            + [sent(5, at: 12, interval: 1), sent(6, at: 13, interval: 1)]
            + [(1, 0.0), (2, 1.0), (3, 2.0), (4, 7.0), (5, 12.0), (6, 13.0)].map { drawn($0, at: $1) }
        let summary = NavigationTestSummary(records: records)
        #expect(summary.paces.map(\.interval) == [1, 5])
        #expect(isClose(summary.paces.first?.longestGap, 1))
        #expect(isClose(summary.paces.last?.longestGap, 5))
    }

    @Test func appleWatchDrawsAreCountedApart() throws {
        let records = [sent(1, at: 0, interval: 5), sent(2, at: 5, interval: 5), drawn(2, at: 5.5, on: .small)]
        let pace = try #require(NavigationTestSummary(records: records).paces.first)
        #expect(pace.drawn == 0)
        #expect(pace.drawnSmall == 1)
    }

    @Test func positionsAreGroupedByWayOfTravelling() throws {
        let records =
            [note(.start, "walk", at: 0), location(at: 1, accuracy: 5), location(at: 2, accuracy: 7)]
            + [note(.movement, "tram", at: 60), location(at: 61, accuracy: 40), location(at: 91, accuracy: 60)]
        let positions = NavigationTestSummary(records: records).positions
        #expect(positions.map(\.movement) == ["tram", "walk"])
        let tram = try #require(positions.first)
        #expect(tram.fixes == 2)
        #expect(tram.typicalAccuracy == 40)
        #expect(tram.poorAccuracy == 60)
        #expect(isClose(tram.longestGap, 30))
        #expect(isClose(positions.last?.longestGap, 1))
    }

    @Test func reportsButtonsAlertsBatteryAndPauses() {
        var locked = record(.mark, at: 5)
        locked.isLocked = true
        var full = record(.battery, at: 0)
        full.battery = 0.8
        var later = record(.battery, at: 60)
        later.battery = 0.75
        // The second update comes 20 seconds late.
        let updates = [sent(1, at: 0, interval: 10), sent(2, at: 30, interval: 10)]
        let summary = NavigationTestSummary(
            records: [full, locked, record(.mark, at: 6), record(.alert, at: 7), later] + updates
        )
        #expect(summary.marksLocked == 1)
        #expect(summary.marksUnlocked == 1)
        #expect(summary.alerts == 1)
        #expect(summary.batteryStart == 0.8)
        #expect(summary.batteryEnd == 0.75)
        #expect(isClose(summary.longestAppPause, 20))
        #expect(!summary.isComplete)
    }

    @Test func emptyRecordingHasNoResults() {
        let summary = NavigationTestSummary(records: [])
        #expect(summary.duration == 0)
        #expect(summary.paces.isEmpty)
        #expect(summary.positions.isEmpty)
    }

    // MARK: - Records

    private func isClose(_ value: Double?, _ expected: Double) -> Bool {
        value.map { abs($0 - expected) < 0.001 } ?? false
    }

    private func record(_ kind: NavigationTestRecord.Kind, at seconds: Double) -> NavigationTestRecord {
        NavigationTestRecord(kind, at: start.addingTimeInterval(seconds))
    }

    private func note(_ kind: NavigationTestRecord.Kind, _ text: String, at seconds: Double) -> NavigationTestRecord {
        var record = record(kind, at: seconds)
        record.note = text
        return record
    }

    private func sent(_ sequence: Int, at seconds: Double, interval: Int) -> NavigationTestRecord {
        var record = record(.sent, at: seconds)
        record.sequence = sequence
        record.interval = interval
        return record
    }

    private func drawn(
        _ sequence: Int,
        at seconds: Double,
        on surface: NavigationTestRecord.Surface = .lockScreen
    ) -> NavigationTestRecord {
        var record = record(.drawn, at: seconds)
        record.sequence = sequence
        record.surface = surface
        return record
    }

    private func location(at seconds: Double, accuracy: Double) -> NavigationTestRecord {
        var record = record(.location, at: seconds)
        record.accuracy = accuracy
        return record
    }
}
#endif

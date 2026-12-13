import Foundation
import Testing

@testable import Verkeier

struct SharedDepartureTimingTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// Seconds until the departure, and the minutes the countdown shows.
    nonisolated private static let cases: [(seconds: TimeInterval, minutes: Int)] = [
        (405, 6),  // 6 min 45 s
        (360, 6),
        (359, 5),
        (61, 1),
        (59, 0),
        (0, 0),
        (-30, 0),
    ]

    @Test(arguments: cases)
    func countdownRoundsDown(seconds: TimeInterval, minutes: Int) {
        let departure = now.addingTimeInterval(seconds)
        #expect(SharedDepartureTiming.countdownMinutes(until: departure, from: now) == minutes)
    }

    @Test func countdownNeverPassesTheClockTime() {
        // 18:52:05 to a departure at 18:58:50 is 6 min 45 s: the countdown
        // says 6, so 18:52 + 6 is still before the departure.
        let departure = now.addingTimeInterval(6 * 60 + 45)
        let minutes = SharedDepartureTiming.countdownMinutes(until: departure, from: now)
        #expect(now.addingTimeInterval(Double(minutes) * 60) <= departure)
    }
}

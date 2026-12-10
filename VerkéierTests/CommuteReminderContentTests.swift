import Foundation
import Testing

@testable import Verkeier

@Suite("Commute reminder content")
struct CommuteReminderContentTests {
    private let content = CommuteFixtures.content

    @Test func namesTheRideTheStopAndTheArrival() {
        let option = CommuteFixtures.option("a", leave: 20, board: 24, arrive: 50)
        #expect(content.routeLine(for: option) == "Bus 16 from Gare Centrale at 08:24 · arrive 08:50")
    }

    @Test func liveRouteSaysWhenItWasUpdated() {
        let option = CommuteFixtures.option("a", leave: 20, arrive: 50)
        #expect(content.freshnessLine(for: option, updatedAt: CommuteFixtures.minutes(-3)) == "Updated 07:57")
    }

    @Test func lateRideSaysHowLate() {
        let option = CommuteFixtures.option("a", leave: 20, arrive: 50, liveStatus: .delayed, delayMinutes: 3)
        #expect(content.freshnessLine(for: option, updatedAt: CommuteFixtures.now) == "Updated 08:00 · 3 min late")
    }

    @Test func timetableRouteSaysSo() {
        let option = CommuteFixtures.option("a", leave: 20, arrive: 50, liveStatus: .scheduled)
        #expect(
            content.freshnessLine(for: option, updatedAt: CommuteFixtures.now) == "Updated 08:00 · timetable only"
        )
    }

    @Test func walkingRoundsUpToTheNextMinute() {
        let option = CommuteFixtures.option("walk", leave: 20, arrive: 31.25, transit: false)
        #expect(content.routeLine(for: option).hasPrefix("Walk 12 min"))
    }

    @Test func bodyHasTheRouteThenTheFreshness() {
        let option = CommuteFixtures.option("a", leave: 20, board: 24, arrive: 50)
        #expect(
            content.body(for: option, updatedAt: CommuteFixtures.now)
                == "Bus 16 from Gare Centrale at 08:24 · arrive 08:50\nUpdated 08:00"
        )
    }

    @Test func untitledEventsStillReadWell() {
        let event = CommuteFixtures.event(title: "  ")
        #expect(content.leaveTitle(event: event, leaveBy: CommuteFixtures.minutes(20)) == "Leave by 08:20 for your event")
    }
}

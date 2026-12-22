import Foundation
import Testing
@testable import Verkeier

@Suite("Running a trip")
@MainActor
struct NavigationGuidanceServiceTests {
    private typealias Fixtures = NavigationFixtures

    /// The whole route, from the first step to the destination.
    private func travel(_ bench: NavigationBench) async {
        bench.service.start(Fixtures.route, usesLocation: true)
        await bench.walkToTram()
        bench.stand(at: (-200, 100), until: 480)
        bench.move(from: (-200, 100), to: (-2_300, 100), speed: 9)
        bench.stand(at: (-2_300, 100), until: 910)
        await bench.settle()
        bench.move(from: (-2_300, 100), to: (-2_300, -20), speed: 1.4)
        bench.stand(at: (-2_300, -20), until: 1_200)
        bench.move(from: (-2_300, -20), to: (-2_300, -2_400), speed: 11)
        bench.stand(at: (-2_300, -2_400), until: 1_800)
        await bench.settle()
        bench.move(from: (-2_300, -2_400), to: (-2_200, -2_400), speed: 1.4)
        bench.move(from: (-2_200, -2_400), to: (-2_200, -2_320), speed: 1.4)
    }

    @Test func aWholeTripRunsWithTheScreenOff() async throws {
        let bench = NavigationBench()
        await travel(bench)

        #expect(bench.phase == .arrived)
        #expect(!bench.location.isRunning)
        #expect(bench.presenter.linger == 300)
        #expect(bench.presenter.last?.card.glyph == .arrived)
        // Nothing is left to continue after a restart.
        #expect(bench.store.load() == nil)
        #expect(
            bench.presenter.alerts == [
                "20 m: Turn left", "Board now: Towards Findel", "Next stop: Get off at Luxexpo",
                "Board now: Towards Echternach, Gare", "Next stop: Get off at Op der Gare", "20 m: Turn left",
            ]
        )
        #expect(bench.presenter.played.isEmpty)
    }

    @Test func theLiveActivityIsUpdatedSparingly() async {
        let bench = NavigationBench()
        await travel(bench)
        let minutes = bench.now.timeIntervalSince(Fixtures.anchor) / 60
        // Every 8 seconds at most while walking, far less on board.
        #expect(Double(bench.presenter.updates.count) < minutes * 6)
    }

    @Test func aRiddenTripNeedsLessPrecision() async {
        let bench = NavigationBench()
        await travel(bench)
        #expect(bench.location.demands.first == .init(accuracy: .best, distance: 0))
        #expect(bench.location.demands.contains(.init(accuracy: .tenMeters, distance: 25)))
    }

    // MARK: Alerts

    @Test func anOpenAppPlaysASoundInsteadOfLightingUpTheLockScreen() async {
        let bench = NavigationBench()
        bench.isAppActive = true
        await travel(bench)
        #expect(bench.presenter.alerts.isEmpty)
        #expect(bench.presenter.played.contains(.turns))
        #expect(bench.presenter.played.contains(.boarding))
        #expect(bench.presenter.played.contains(.yourStop))
    }

    @Test func alertsTurnedOffStaySilent() async {
        let bench = NavigationBench()
        bench.preferences.navigationAlerts = [.yourStop]
        bench.isAppActive = true
        await travel(bench)
        #expect(Set(bench.presenter.played) == [.yourStop])
    }

    @Test func withoutALiveActivityANotificationTakesOver() async {
        let bench = NavigationBench()
        bench.presenter.isAllowed = false
        await travel(bench)
        #expect(bench.presenter.alerts.isEmpty)
        #expect(!bench.presenter.notified.isEmpty)
    }

    @Test func removingTheLiveActivityKeepsTheTripGoing() async {
        let bench = NavigationBench()
        bench.service.start(Fixtures.route, usesLocation: true)
        await bench.walkToTram()
        bench.stand(at: (-200, 100), until: 480)
        #expect(bench.presenter.notified.isEmpty)
        bench.presenter.isShowing = false
        let updates = bench.presenter.updates.count
        bench.move(from: (-200, 100), to: (-2_300, 100), speed: 9)
        #expect(bench.phase == .riding)
        #expect(bench.location.isRunning)
        #expect(bench.presenter.updates.count == updates)
        #expect(!bench.presenter.notified.isEmpty)
    }

    // MARK: Relaunch

    @Test func aTripGoesOnAfterTheAppWasClosed() async throws {
        let first = NavigationBench()
        first.isAppActive = true
        first.service.start(Fixtures.route, usesLocation: true)
        await first.walkToTram()
        first.stand(at: (-200, 100), until: 480)
        first.move(from: (-200, 100), to: (-900, 100), speed: 12)
        let tripID = try #require(first.service.state?.trip.id)
        #expect(first.phase == .riding)
        #expect(first.presenter.played.contains(.boarding))

        let second = NavigationBench(store: first.store)
        second.now = first.now.addingTimeInterval(20)
        second.isAppActive = true
        second.service.resume()
        #expect(second.phase == .riding)
        #expect(second.presenter.tripIDs == [tripID])
        #expect(second.location.isRunning)
        second.move(from: (-1_100, 100), to: (-2_000, 100), speed: 12)
        // What was announced before is not announced again.
        #expect(second.presenter.played == [.yourStop])
    }

    @Test func anOldTripIsForgotten() async {
        let first = NavigationBench()
        first.service.start(Fixtures.route, usesLocation: true)
        let second = NavigationBench(store: first.store)
        second.now = Fixtures.at(12 * 3_600)
        second.service.resume()
        #expect(second.service.state == nil)
        #expect(second.store.load() == nil)
        #expect(second.presenter.linger == 0)
    }

    @Test func endingStopsEverything() async {
        let bench = NavigationBench()
        var last: NavigationState?? = .none
        bench.service.onChange = { state, _ in last = .some(state) }
        bench.service.start(Fixtures.route, usesLocation: true)
        await bench.settle()
        bench.service.end()
        #expect(bench.service.state == nil)
        #expect(last == .some(nil))
        #expect(!bench.location.isRunning)
        #expect(bench.presenter.linger == 0)
        #expect(bench.store.load() == nil)
    }

    // MARK: Location

    @Test func withoutLocationTheRiderStepsThrough() async {
        let bench = NavigationBench()
        bench.service.start(Fixtures.route, usesLocation: false)
        await bench.settle()
        #expect(!bench.location.isRunning)
        #expect(bench.service.state?.location == .off)
        bench.service.send(.next)
        #expect(bench.phase == .waiting)
    }

    @Test func losingPermissionTurnsLocationOff() async {
        let bench = NavigationBench()
        bench.service.start(Fixtures.route, usesLocation: true)
        await bench.settle()
        bench.location.access = .denied
        bench.location.onUpdate?(.access(.denied))
        #expect(bench.service.state?.location == .off)
    }

    // MARK: Live times

    @Test func liveTimesArrive() async {
        let late = Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 180))
        let bench = NavigationBench(realtime: NavigationBench.Realtime(option: late))
        bench.service.start(Fixtures.route, usesLocation: true)
        bench.service.tick()
        await bench.settle()
        #expect(bench.service.state?.nextRide?.ride.departure == Fixtures.at(660))
    }

    @Test func offlineModeAsksForNothing() async {
        let late = Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 180))
        let bench = NavigationBench(realtime: NavigationBench.Realtime(option: late))
        bench.preferences.offlineMode = true
        bench.service.start(Fixtures.route, usesLocation: true)
        bench.service.tick()
        await bench.settle()
        #expect(bench.service.state?.nextRide?.ride.departure == Fixtures.at(480))
        #expect(bench.service.state?.isLiveFailing == false)
    }
}

@Suite("Saved trip")
struct NavigationTripStoreTests {
    private let store = NavigationTripStore(
        url: URL.temporaryDirectory.appending(path: "NavigationTripStoreTests/\(UUID().uuidString)/trip.json")
    )

    @Test func aTripComesBackUnchanged() throws {
        var player = NavigationPlayer()
        player.boardTram()
        try store.save(player.state)
        #expect(store.load() == player.state)
        store.clear()
        #expect(store.load() == nil)
    }

    @Test func anUnreadableFileIsNoTrip() throws {
        try FileManager.default.createDirectory(
            at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data("{\"trip\": 3}".utf8).write(to: store.url)
        #expect(store.load() == nil)
    }
}

@Suite("Live Activity content")
struct NavigationActivityStateTests {
    private typealias Fixtures = NavigationFixtures
    private let composer = NavigationInstructionComposer(
        format: .init(locale: Locale(identifier: "en_GB"))
    )

    @Test func itFitsInFourKilobytes() throws {
        var player = NavigationPlayer()
        var largest = 0
        func measure() throws {
            let content = composer.activity(for: player.state, at: player.now)
            largest = max(largest, try JSONEncoder().encode(content).count)
        }
        try measure()
        player.walkToTram()
        try measure()
        player.boardTram()
        try measure()
        // The system refuses more than 4 KB. The words come from the timetable
        // and can be longer than these.
        #expect(largest < 1_500)
    }

    @Test func aDistanceWaitsButAStepDoesNot() {
        let card = NavigationCard(
            glyph: .symbol("arrow.up"), value: "80 m", sentence: "Turn left", short: "80 m", summary: "Left",
            spokenValue: "80 metres"
        )
        var content = NavigationActivityAttributes.ContentState(card: card, stale: card)
        var pace = NavigationActivityPace()
        #expect(pace.shouldSend(content, at: Fixtures.at(0)))
        pace.didSend(content, at: Fixtures.at(0))

        content.card.value = "70 m"
        content.card.short = "70 m"
        content.card.spokenValue = "70 metres"
        #expect(!pace.shouldSend(content, at: Fixtures.at(5)))
        #expect(pace.shouldSend(content, at: Fixtures.at(8)))

        content.card.sentence = "Turn right"
        #expect(pace.shouldSend(content, at: Fixtures.at(1)))

        // Time passes without a change: say that the trip is still followed.
        #expect(!pace.shouldSend(pace.last!.content, at: Fixtures.at(44)))
        #expect(pace.shouldSend(pace.last!.content, at: Fixtures.at(45)))
        #expect(pace.staleDate(at: Fixtures.at(0)) == Fixtures.at(90))
    }

    @Test func staleContentShowsNoDistance() {
        let player = NavigationPlayer()
        let content = composer.activity(for: player.state, at: player.now)
        #expect(content.stale.value == composer.format.clock(Fixtures.at(480)))
        #expect(content.stale.place == "Open Verkéier to continue")
        #expect(content.stale.glyph == .line("T1", .tram))
    }
}

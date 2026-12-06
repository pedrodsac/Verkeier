import Foundation
import Testing
@testable import Verkeier

@Suite("Active route model")
@MainActor
struct ActiveRouteModelTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)
    private let store = ActiveRouteStore(
        directory: FileManager.default.temporaryDirectory.appending(path: "ActiveRouteModelTests-\(UUID().uuidString)")
    )

    @Test func startingSavesTheRouteAndEndingClearsIt() {
        let model = ActiveRouteModel(store: store, now: { anchor })
        model.start(route())
        #expect(model.isActive)
        #expect(model.isActive(optionID: "route"))
        #expect(store.load(now: anchor)?.id == "route")
        model.isExpanded = true
        model.end()
        #expect(!model.isActive)
        #expect(!model.isExpanded)
        #expect(store.load(now: anchor) == nil)
    }

    @Test func refreshAppliesLiveTimesAndRemembersThem() async throws {
        let refreshed = anchor.addingTimeInterval(30)
        let model = ActiveRouteModel(store: store, now: { refreshed })
        model.start(route())
        await model.refresh(using: FixtureActiveRouteRealtimeService(delay: 120))
        let leg = try #require(model.route?.option.transitLegs.first)
        #expect(leg.delayMinutes == 2)
        #expect(leg.departureTime == anchor.addingTimeInterval(8 * 60))
        #expect(model.route?.lastRefreshedAt == refreshed)
        #expect(model.statusMessage == nil)
        #expect(!model.isRefreshing)
        #expect(store.load(now: anchor)?.option.transitLegs.first?.delayMinutes == 2)
    }

    @Test func failedRefreshKeepsTheTimesAndSaysSo() async {
        let model = ActiveRouteModel(store: store, now: { anchor })
        let original = route()
        model.start(original)
        await model.refresh(using: FailingRefresher())
        #expect(model.route == original)
        #expect(model.statusMessage?.contains("could not be refreshed") == true)
    }

    @Test func missingLiveSourceShowsTimetableTimes() async {
        let model = ActiveRouteModel(store: store, now: { anchor })
        model.start(route())
        await model.refresh(using: UnavailableActiveRouteRealtimeService())
        #expect(model.route?.lastRefreshedAt == nil)
        #expect(model.statusMessage?.contains("timetable") == true)
    }

    @Test func refreshFinishingAfterTheRouteEndedIsDropped() async {
        let model = ActiveRouteModel(store: store, now: { anchor })
        let gate = RefreshGate()
        model.start(route())
        let refresh = Task { await model.refresh(using: GatedRefresher(gate: gate)) }
        await gate.waitUntilEntered()
        model.end()
        await gate.release()
        await refresh.value
        #expect(model.route == nil)
        #expect(store.load(now: anchor) == nil)
    }

    @Test func timesGoStaleTwoMinutesAfterTheLastRefresh() {
        var started = route()
        let model = ActiveRouteModel(store: store, now: { anchor })
        model.start(started)
        #expect(model.isStale(at: anchor))
        started.lastRefreshedAt = anchor
        model.start(started)
        #expect(!model.isStale(at: anchor.addingTimeInterval(120)))
        #expect(model.isStale(at: anchor.addingTimeInterval(121)))
    }

    @Test func restoreBringsBackTheSavedRoute() {
        ActiveRouteModel(store: store, now: { anchor }).start(route())
        let relaunched = ActiveRouteModel(store: store, now: { anchor.addingTimeInterval(60) })
        relaunched.restore()
        #expect(relaunched.route?.id == "route")
    }

    // MARK: - Fixtures

    private func route() -> ActiveRoute {
        var tram = RoutePlan.Leg(
            id: "tram",
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            origin: .init(id: "hamilius", name: "Hamilius", latitude: 49.611, longitude: 6.127),
            destination: .init(id: "luxexpo", name: "Luxexpo", latitude: 49.633, longitude: 6.175),
            departureTime: anchor.addingTimeInterval(6 * 60),
            arrivalTime: anchor.addingTimeInterval(14 * 60)
        )
        tram.boardingStopSequence = 2
        tram.alightingStopSequence = 9
        let option = RouteOption(
            id: "route",
            plan: RoutePlan(
                id: "route",
                origin: tram.origin,
                destination: tram.destination,
                expectedTravelTime: 8 * 60,
                distanceMeters: nil,
                legs: [tram],
                dataSource: .local
            ),
            mapOverlay: nil
        )
        return ActiveRoute(option: option, originTitle: "Hamilius", destinationTitle: "Luxexpo", startedAt: anchor)
    }
}

private struct FailingRefresher: ActiveRouteRealtimeService {
    nonisolated var isAvailable: Bool { true }
    nonisolated func refreshedOption(_ option: RouteOption) async throws -> RouteOption {
        throw URLError(.timedOut)
    }
}

private struct GatedRefresher: ActiveRouteRealtimeService {
    let gate: RefreshGate
    nonisolated var isAvailable: Bool { true }
    nonisolated func refreshedOption(_ option: RouteOption) async throws -> RouteOption {
        await gate.enter()
        return option
    }
}

private actor RefreshGate {
    private var entered = false
    private var enteredWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func enter() async {
        entered = true
        enteredWaiter?.resume()
        enteredWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
    }

    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

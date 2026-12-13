import Foundation
import SwiftData
import Testing
@testable import Verkeier

@Suite("App Intents service")
@MainActor
struct TransitIntentServiceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let container: ModelContainer
    private let knownStops: KnownStopStore

    init() throws {
        container = try ModelContainer(
            for: PersistedFavouriteStop.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        knownStops = KnownStopStore(defaults: try #require(UserDefaults(suiteName: "IntentService-\(UUID())")))
    }

    // MARK: Stops

    @Test func favouritesKeepTheRidersOrderAndNames() {
        addFavourite(stop("b", "Kirchberg"), order: 1)
        addFavourite(stop("a", "Hamilius"), order: 0, label: "Work")
        let favourites = service().favourites()
        #expect(favourites.map(\.stop.id) == ["a", "b"])
        #expect(favourites.map(\.displayName) == ["Work", "Kirchberg"])
        #expect(favourites[1].label == nil)
    }

    @Test func aSpokenFavouriteNameWinsOverOtherMatches() async {
        addFavourite(stop("a", "Hamilius"), label: "Work")
        let service = service(stops: [stop("x", "Workshop")])
        #expect(await service.stops(matching: "work").map(\.stop.id) == ["a"])
        #expect(await service.stops(matching: "HAMILIUS").map(\.stop.id) == ["a"])
    }

    @Test func aFavouriteIsFoundByTheNameTheRiderGaveIt() {
        addFavourite(stop("a", "Hamilius"), label: "Work")
        addFavourite(stop("b", "Kirchberg"), order: 1)
        #expect(service().favourite(named: "work")?.stop.id == "a")
        #expect(service().favourite(named: "Kirchberg")?.stop.id == "b")
        #expect(service().favourite(named: "Wor") == nil)
    }

    @Test func anExactStopNameIsNotAmbiguous() async {
        let service = service(stops: [stop("a", "Gare Centrale"), stop("b", "Gare Centrale Quai 1")])
        #expect(await service.stops(matching: "gare centrale").map(\.stop.id) == ["a"])
        #expect(await service.stops(matching: "gare").map(\.stop.id) == ["a", "b"])
    }

    @Test func foundStopsCanBeLookedUpLater() async {
        let service = service(stops: [stop("a", "Hamilius")])
        #expect(service.stops(withIDs: ["a"]).isEmpty)
        _ = await service.stops(matching: "Hamilius")
        #expect(service.stops(withIDs: ["missing", "a"]).map(\.stop.id) == ["a"])
    }

    // MARK: Departures

    @Test func boardIsLiveAndSoonestFirst() async throws {
        addFavourite(stop("a", "Hamilius"))
        let service = service(board: [departure("late", in: 12), departure("gone", in: -5), departure("next", in: 3)])
        let board = try await service.board(forStopWithID: "a")
        #expect(board.isLive)
        #expect(board.departures.map(\.id) == ["next", "late"])
    }

    @Test func boardFallsBackToTheTimetable() async throws {
        addFavourite(stop("a", "Hamilius"))
        let service = service(error: .noLiveIdentifier, schedule: ["a": [scheduled("planned", in: 6)]])
        let board = try await service.board(forStopWithID: "a")
        #expect(!board.isLive)
        #expect(board.departures.map(\.id) == ["planned"])
    }

    @Test func timetableTimesAreNeverTracked() async {
        addFavourite(stop("a", "Hamilius"))
        let service = service(error: .noLiveIdentifier, schedule: ["a": [scheduled("planned", in: 6)]])
        await #expect(throws: TransitIntentError.liveTimesUnavailable(stop: "Hamilius")) {
            try await service.trackNextDeparture(fromStopWithID: "a")
        }
    }

    @Test func cancelledDeparturesAreNotTracked() async {
        addFavourite(stop("a", "Hamilius"))
        let service = service(board: [departure("cancelled", in: 6, cancelled: true)])
        await #expect(throws: TransitIntentError.nothingToTrack(stop: "Hamilius")) {
            try await service.trackNextDeparture(fromStopWithID: "a")
        }
    }

    @Test func missingBoardsAndStopsSaySo() async {
        addFavourite(stop("a", "Hamilius"))
        let service = service(error: .noLiveIdentifier)
        await #expect(throws: TransitIntentError.departuresUnavailable(stop: "Hamilius")) {
            try await service.board(forStopWithID: "a")
        }
        await #expect(throws: TransitIntentError.stopNotFound) {
            try await service.board(forStopWithID: "unknown")
        }
    }

    @Test func aLineNarrowsTheBoard() {
        let board = IntentDepartureBoard(
            stop: IntentStop(stop: stop("a", "Hamilius")),
            departures: [departure("1", in: 3, line: "16"), departure("2", in: 4, line: "T1")],
            fetchedAt: now,
            isLive: true
        )
        #expect(board.upcoming(at: now, line: " t1 ").departures.map(\.id) == ["2"])
        #expect(board.upcoming(at: now, line: "").departures.count == 2)
        #expect(board.upcoming(at: now.addingTimeInterval(600)).departures.isEmpty)
    }

    @Test func alertsComeFromTheService() async throws {
        #expect(try await service().alerts() == AVLPreviewFixtures.messages)
    }

    // MARK: - Fixtures

    private func service(
        stops: [Stop] = [],
        board: [Departure] = [],
        error: LiveTransitError? = nil,
        schedule: [String: [OfflineScheduleDeparture]] = [:]
    ) -> TransitIntentService {
        TransitIntentService(
            liveTransitService: FixtureLiveTransitService(boardsByStationID: ["live": board], error: error),
            gtfsService: FixtureGTFSService(stops: stops, schedulesByStopID: schedule),
            avlClient: MockAVLClient(),
            modelContainer: container,
            liveActivityManager: LiveActivityManager(),
            knownStops: knownStops,
            now: { [now] in now }
        )
    }

    private func addFavourite(_ stop: Stop, order: Int = 0, label: String? = nil) {
        let favourite = PersistedFavouriteStop(stop: stop, sortOrder: order)
        favourite.displayLabel = label
        container.mainContext.insert(favourite)
        try? container.mainContext.save()
    }

    private func stop(_ id: String, _ name: String) -> Stop {
        Stop(
            id: id,
            name: name,
            location: LocationPoint(latitude: 49.61, longitude: 6.13),
            modes: [.bus],
            dataSource: .gtfs,
            hafasStationIDs: ["live"]
        )
    }

    private func departure(
        _ id: String,
        in minutes: Double,
        line: String = "16",
        cancelled: Bool = false
    ) -> Departure {
        Departure(
            id: id,
            stopId: "a",
            lineName: line,
            destination: "Findel",
            scheduledDeparture: now.addingTimeInterval(minutes * 60),
            isCancelled: cancelled,
            dataSource: .atpOpenAPI
        )
    }

    private func scheduled(_ id: String, in minutes: Double) -> OfflineScheduleDeparture {
        OfflineScheduleDeparture(
            id: id,
            lineName: "16",
            destination: "Findel",
            departureDate: now.addingTimeInterval(minutes * 60),
            platform: nil,
            mode: .bus
        )
    }
}

import Foundation
import Testing
@testable import Verkeier

@Suite("Finding another route")
struct NavigationReroutingTests {
    private typealias Fixtures = NavigationFixtures

    private struct Routes: RouteService {
        var options: [RouteOption]
        nonisolated func calculateRoute(
            from _: LocationPoint, to _: LocationPoint, time _: RoutePlanningTime, filters _: RoutePlannerFilters,
            realtimeRefreshPolicy _: RouteRealtimeRefreshPolicy, page _: RouteSearchPage
        ) async throws -> RouteCalculation {
            if options.isEmpty { throw RoutingError.noRouteFound }
            return .init(options: options, selectedOptionID: nil)
        }
        @MainActor func openInAppleMaps(from _: LocationPoint, to _: LocationPoint) {}
    }

    private struct Stations: BikeShareService {
        var values: [BikeShareStation] = []
        func bikeShareStations(near _: LocationPoint) async -> [BikeShareStation] { values }
        func refreshStaticStations() async {}
        func refreshAvailability() async {}
        func snapshot() async -> BikeShareSnapshot? { nil }
    }

    private struct Paths: WalkGuidanceProviding {
        nonisolated func guidance(
            from origin: LocationPoint, to destination: LocationPoint, by _: GuidedTransport
        ) async throws -> WalkGuidance {
            await NavigationFixtures.guidance([RouteMapCoordinate(origin), RouteMapCoordinate(destination)])
        }
    }

    private func bus(_ id: String, departs: TimeInterval, arrives: TimeInterval) -> RoutePlan.Leg {
        Fixtures.ride(
            id, line: "211", mode: .bus, headsign: "Echternach", stops: [("A", 0, 0), ("B", 0, 5_000)],
            departs: departs, arrives: arrives
        )
    }

    private func search(_ goal: NavigationSearch.Goal = .route) -> NavigationSearch {
        .init(
            problemID: "problem",
            goal: goal,
            origin: Fixtures.place("Here", 0, 0),
            departure: Fixtures.at(1_000),
            destination: Fixtures.place("Home", 0, 5_000),
            stepIndex: 2,
            excludedRuns: [bus("missed", departs: 0, arrives: 0).tripInstance!],
            plannedArrival: Fixtures.at(2_000)
        )
    }

    private func answer(_ options: [RouteOption]) async -> NavigationAlternative? {
        await NavigationRerouter(routeService: Routes(options: options), bikeShareService: Stations(), paths: Paths())
            .alternative(for: search(), filters: .init())
    }

    @Test func theEarliestArrivalWins() async throws {
        let found = try #require(
            await answer([
                Fixtures.option([bus("late", departs: 1_100, arrives: 4_000)], id: "late"),
                Fixtures.option([bus("early", departs: 1_400, arrives: 3_000)], id: "early"),
            ])
        )
        guard case let .route(route, stepIndex) = found.change else {
            Issue.record("Expected a route")
            return
        }
        #expect(route.id == "early")
        #expect(stepIndex == 2)
        #expect(found.delay == 1_000)
    }

    @Test func fewerChangesWinOnATie() async throws {
        let change = Fixtures.option(
            [bus("one", departs: 1_100, arrives: 2_000), bus("two", departs: 2_100, arrives: 3_000)], id: "change"
        )
        let direct = Fixtures.option([bus("direct", departs: 1_200, arrives: 3_030)], id: "direct")
        let found = try #require(await answer([change, direct]))
        guard case let .route(route, _) = found.change else { return }
        #expect(route.id == "direct")
    }

    @Test func theProblemIsNeverOfferedAgain() async {
        let cancelled = Fixtures.delayed(bus("cancelled", departs: 1_300, arrives: 2_100), by: 0, status: .cancelled)
        #expect(
            await answer([
                Fixtures.option([bus("missed", departs: 1_200, arrives: 2_000)], id: "missed"),
                Fixtures.option([cancelled], id: "cancelled"),
                Fixtures.option([bus("gone", departs: 500, arrives: 1_500)], id: "gone"),
            ]) == nil
        )
        #expect(await answer([]) == nil)
    }

    @Test func aFullStationIsReplacedByTheQuickestOneWithDocks() async throws {
        func station(_ id: String, _ north: Double, docks: Int?, open: Bool? = true) -> BikeShareStation {
            .init(id: id, name: id, location: Fixtures.place(id, 0, north), docksAvailable: docks, isOpen: open)
        }
        let full = station("full", 4_000, docks: 0)
        let rerouter = NavigationRerouter(
            routeService: Routes(options: []),
            bikeShareService: Stations(values: [
                full, station("unknown", 4_100, docks: nil), station("closed", 4_150, docks: 5, open: false),
                station("behind", 3_800, docks: 4), station("ahead", 4_300, docks: 2),
                station("far", 9_000, docks: 9),
            ]),
            paths: Paths()
        )
        let found = try #require(await rerouter.alternative(for: search(.station(full: full)), filters: .init()))
        guard case let .station(station, path, _) = found.change else {
            Issue.record("Expected a station")
            return
        }
        #expect(["ahead", "behind"].contains(station.id))
        #expect(path.length > 1_000)
    }
}

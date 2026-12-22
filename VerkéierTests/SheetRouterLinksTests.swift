import Foundation
import Testing
@testable import Verkeier

@Suite("Links, intents and controls")
@MainActor
struct SheetRouterLinksTests {
    private let knownStops: KnownStopStore
    private let plannerStore: RoutePlannerStore

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: "SheetRouterLinks-\(UUID())"))
        knownStops = KnownStopStore(defaults: defaults)
        plannerStore = RoutePlannerStore(defaults: defaults)
    }

    @Test func opensAStopThatIsNotAFavourite() {
        knownStops.remember([stop("a")])
        let router = router()
        router.handle(.openFavouriteStop(stopId: "a"))
        #expect(router.homePath == [.stopDetail(stop("a"))])
        #expect(router.detent == .expanded)
        #expect(router.models.stopDetail.selectedStop?.id == "a")
    }

    @Test func anUnknownStopOpensSearch() {
        let router = router()
        router.handle(.openFavouriteStop(stopId: "missing"))
        #expect(router.homePath == [.search])
        router.handle(.planRouteToStop(stopId: "missing"))
        #expect(router.homePath == [.search])
    }

    @Test func controlsOpenTheirScreens() {
        let router = router()
        router.handle(.openScreen(.search))
        #expect(router.homePath == [.search])
        router.handle(.openScreen(.alerts))
        #expect(router.homePath == [.alerts])
        router.handle(.openScreen(.plan))
        #expect(router.selectedTab == .plan)
    }

    @Test func searchingFillsInTheText() {
        let router = router()
        router.handle(.search(query: "Kirchberg"))
        #expect(router.models.search.searchQuery == "Kirchberg")
        #expect(router.homePath == [.search])
    }

    @Test func aCommuteIsPlannedBeforeThePlannerHasLoaded() {
        let origin = RoutePlace(stop: stop("a"), source: .selectedStop)
        let destination = RoutePlace(stop: stop("b"), source: .selectedStop)
        plannerStore.saveCommutePresets([
            RouteCommutePreset(id: "work", title: "Work", origin: origin, destination: destination)
        ])
        let router = router()
        router.handle(.openCommute(id: "work"))
        #expect(router.selectedTab == .plan)
        #expect(router.models.routePlanner.routeOrigin?.id == origin.id)
        #expect(router.models.routePlanner.routeDestination?.id == destination.id)
    }

    @Test func planningToAStopStartsFromHere() {
        knownStops.remember([stop("b")])
        let router = router()
        router.selectRouteOrigin(RoutePlace(stop: stop("a"), source: .selectedStop))
        router.handle(.planRouteToStop(stopId: "b"))
        #expect(router.selectedTab == .plan)
        #expect(router.models.routePlanner.routeOrigin == nil)
        #expect(router.models.routePlanner.routeDestination?.id == "b")
    }

    @Test func planningToANameOpensThePlannerAtOnce() {
        let router = router()
        router.selectRouteDestination(RoutePlace(stop: stop("a"), source: .selectedStop))
        router.handle(.planRoute(destinationName: ""))
        #expect(router.selectedTab == .plan)
        #expect(router.models.routePlanner.routeDestination == nil)
        #expect(router.models.search.searchQuery.isEmpty)
    }

    @Test func aPlaceOpensThePlannerAsTheDestination() {
        let router = router()
        router.showSearch()
        let address = RoutePlace(
            title: "12, Rue de Test",
            location: LocationPoint(latitude: 49.61, longitude: 6.13),
            source: .search
        )
        router.planRoute(to: address)
        #expect(router.selectedTab == .plan)
        #expect(router.models.routePlanner.routeDestination == address)
        #expect(router.models.stopDetail.selectedStop == nil)
        #expect(router.models.search.recentStops.isEmpty)
    }

    @Test func aCalendarReminderPlansToTheEventArrivingInTime() {
        let router = router()
        let arriveBy = Date().addingTimeInterval(3_600)
        router.handle(.planRouteArrivingBy(name: "Dentist", latitude: 49.63, longitude: 6.16, arriveBy: arriveBy))
        #expect(router.selectedTab == .plan)
        #expect(router.models.routePlanner.routeOrigin == nil)
        #expect(router.models.routePlanner.routeDestination?.title == "Dentist")
        #expect(router.models.routePlanner.routeDestination?.location.latitude == 49.63)
        #expect(router.models.routePlanner.routePlanningTime == .arriveBy(arriveBy))
    }

    @Test func aLateCalendarReminderPlansFromNow() {
        let router = router()
        router.handle(
            .planRouteArrivingBy(name: "Dentist", latitude: 49.63, longitude: 6.16, arriveBy: Date(timeIntervalSinceNow: -60))
        )
        #expect(router.models.routePlanner.routePlanningTime == .leaveNow)
    }

    @Test func anUnclearDestinationIsPickedInThePlanner() {
        let router = router()
        router.showRoutePlaceSearch(.destination, query: "Gare")
        #expect(router.planPath == [.routePlaceSearch(.destination, query: "Gare")])
        #expect(router.detent == .expanded)
    }

    @Test func aNameIsClearWhenItIsOnePlace() {
        let bus = stop("bus", name: "Hamilius")
        let tram = stop("tram", name: "Hamilius", modes: [.tram])
        let other = stop("other", name: "Hamilius-Centre")
        #expect(SearchModel.confidentMatch(for: "hamilius", in: [other, bus, tram])?.id == "bus")

        let farAway = stop("far", name: "Hamilius", latitude: 49.9)
        #expect(SearchModel.confidentMatch(for: "hamilius", in: [bus, farAway]) == nil)
        #expect(SearchModel.confidentMatch(for: "hami", in: [bus, other]) == nil)
        #expect(SearchModel.confidentMatch(for: "hami", in: [bus])?.id == "bus")
    }

    @Test func deletingDataForgetsKnownStops() {
        knownStops.remember([stop("a")])
        knownStops.clearAll()
        #expect(knownStops.stop(withID: "a") == nil)
    }

    @Test func aDeletedCommuteOpensThePlanner() {
        let router = router()
        router.handle(.openCommute(id: "gone"))
        #expect(router.selectedTab == .plan)
        #expect(router.models.routePlanner.routeDestination == nil)
    }

    @Test func linksMakeRoomForWhatTheyOpen() {
        let router = router()
        let navigation = router.models.navigation
        let player = NavigationPlayer()
        navigation.update(player.state, at: player.now, usesMiles: false, turnsMap: true)
        router.handle(.openScreen(.alerts))
        #expect(navigation.isActive)
        #expect(!navigation.isOnScreen)
        router.handle(.openNavigation)
        #expect(navigation.isOnScreen)
    }

    @Test func navigationLinksWithoutATripDoNothing() {
        let router = router()
        router.handle(.openNavigation)
        #expect(!router.models.navigation.isOnScreen)
        #expect(router.homePath.isEmpty)
    }

    // MARK: - Fixtures

    private func router() -> SheetRouter {
        SheetRouter(
            models: FeatureModels(),
            locationService: LocationService(),
            routeService: MapKitRouteService(),
            gtfsService: UnavailableGTFSService(),
            knownStops: knownStops,
            plannerStore: plannerStore
        )
    }

    private func stop(
        _ id: String,
        name: String? = nil,
        modes: [TransportMode] = [.bus],
        latitude: Double = 49.61
    ) -> Stop {
        Stop(
            id: id,
            name: name ?? "Stop \(id)",
            location: LocationPoint(latitude: latitude, longitude: 6.13),
            modes: modes,
            dataSource: .gtfs
        )
    }
}

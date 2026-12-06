import Foundation
import SwiftUI
import Testing
@testable import Verkeier

@Suite("Active route sheet flows")
@MainActor
struct SheetRouterActiveRouteTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func expandingDropsTheSheetAndCollapsingPutsItBack() {
        let router = router(withActiveRoute: true)
        router.detent = .expanded
        router.setActiveRouteExpanded(true)
        #expect(router.models.activeRoute.isExpanded)
        #expect(router.detent == .minimized)
        router.setActiveRouteExpanded(false)
        #expect(!router.models.activeRoute.isExpanded)
        #expect(router.detent == .expanded)
    }

    @Test func pullingTheSheetUpCollapsesTheRouteWhereTheSheetIs() {
        let router = router(withActiveRoute: true)
        router.detent = .medium
        router.setActiveRouteExpanded(true)
        router.detent = .expanded
        router.sheetDetentDidChange(to: .expanded)
        #expect(!router.models.activeRoute.isExpanded)
        #expect(router.detent == .expanded)
        router.setActiveRouteExpanded(true)
        router.setActiveRouteExpanded(false)
        #expect(router.detent == .expanded)
    }

    @Test func movingTheSheetWhileCollapsedChangesNothing() {
        let router = router(withActiveRoute: true)
        router.sheetDetentDidChange(to: .expanded)
        #expect(!router.models.activeRoute.isExpanded)
    }

    @Test func withoutAnActiveRouteNothingExpands() {
        let router = router(withActiveRoute: false)
        router.setActiveRouteExpanded(true)
        #expect(!router.models.activeRoute.isExpanded)
        #expect(router.detent == .medium)
    }

    @Test func endingTheExpandedRouteRestoresTheSheet() async {
        let router = router(withActiveRoute: true)
        router.detent = .medium
        router.setActiveRouteExpanded(true)
        await router.endActiveRoute(liveActivityManager: LiveActivityManager())
        #expect(!router.models.activeRoute.isActive)
        #expect(router.detent == .medium)
    }

    @Test func pastSelectedRouteCannotBeStarted() {
        let router = router(withActiveRoute: false)
        let planner = router.models.routePlanner
        planner.routeOptions = [option(departingIn: -30 * 60)]
        #expect(!router.canStartSelectedRoute)
        planner.routeOptions = [option(departingIn: 5 * 60)]
        #expect(router.canStartSelectedRoute)
    }

    @Test func detentsLeaveRoomForTheActiveRoute() {
        let reserved = SheetDetent.presentationDetents(reservingActiveRoute: true)
        #expect(reserved.contains(SheetDetent.minimizedPresentationDetent))
        #expect(reserved.contains(SheetDetent.activeRouteExpandedPresentationDetent))
        #expect(!reserved.contains(SheetDetent.expandedPresentationDetent))
        #expect(SheetDetent(presentationDetent: SheetDetent.activeRouteExpandedPresentationDetent) == .expanded)
        #expect(SheetDetent(presentationDetent: SheetDetent.minimizedPresentationDetent) == .minimized)
        #expect(SheetDetent.minimized.presentationDetent(reservingActiveRoute: false) == SheetDetent.mediumPresentationDetent)
    }

    @Test func reservedSpaceGrowsWithTextSize() {
        let standard = ActiveRouteBannerMetrics.reservedHeight(for: .large)
        let larger = ActiveRouteBannerMetrics.reservedHeight(for: .accessibility1)
        let largest = ActiveRouteBannerMetrics.reservedHeight(for: .accessibility5)
        #expect(larger > standard)
        #expect(largest == ActiveRouteBannerMetrics.reservedHeight(for: ActiveRouteBannerMetrics.largestTypeSize))
    }

    // MARK: - Fixtures

    private func router(withActiveRoute: Bool) -> SheetRouter {
        let store = ActiveRouteStore(
            directory: FileManager.default.temporaryDirectory.appending(path: "SheetRouterActiveRouteTests-\(UUID())")
        )
        let activeRoute = ActiveRouteModel(
            route: withActiveRoute
                ? ActiveRoute(option: option(departingIn: 300), originTitle: "A", destinationTitle: "B", startedAt: anchor)
                : nil,
            store: store,
            now: { anchor }
        )
        return SheetRouter(
            models: FeatureModels(routePlanner: RoutePlannerModel(now: { anchor }), activeRoute: activeRoute),
            locationService: LocationService(),
            routeService: MapKitRouteService(),
            gtfsService: UnavailableGTFSService()
        )
    }

    private func option(departingIn offset: TimeInterval) -> RouteOption {
        let leg = RoutePlan.Leg(
            id: "bus",
            mode: .bus,
            transportKind: .transit,
            routeName: "16",
            origin: .init(latitude: 49.6, longitude: 6.1),
            destination: .init(latitude: 49.62, longitude: 6.14),
            departureTime: anchor.addingTimeInterval(offset),
            arrivalTime: anchor.addingTimeInterval(offset + 600)
        )
        return RouteOption(
            id: "route",
            plan: RoutePlan(
                id: "route",
                origin: leg.origin,
                destination: leg.destination,
                expectedTravelTime: 600,
                distanceMeters: nil,
                legs: [leg],
                dataSource: .local
            ),
            mapOverlay: nil
        )
    }
}

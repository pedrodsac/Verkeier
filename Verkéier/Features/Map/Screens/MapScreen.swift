import Combine
import CoreSpotlight
import SwiftData
import SwiftUI

/// The full-screen map with the main sheet on top. It starts the app's data
/// loading and passes location updates and incoming links to the models.
struct MapScreen: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(MapModel.self) private var map
    @Environment(StopDetailModel.self) private var stopDetail
    @Environment(TripDetailModel.self) private var tripDetail
    @Environment(RoutePlannerModel.self) private var routePlanner
    @Environment(SearchModel.self) private var search
    @Environment(FavouritesModel.self) private var favourites
    @Environment(AlertsModel.self) private var alerts
    @Environment(ActiveRouteModel.self) private var activeRoute
    @Environment(SheetRouter.self) private var router
    @Environment(LocationService.self) private var locationService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.modelContext) private var modelContext
    /// Told once the onboarding cover has finished dismissing. Absent in previews.
    @Environment(RootModel.self) private var rootModel: RootModel?
    @Environment(\.gtfsService) private var gtfsService
    @Environment(\.liveTransitService) private var liveTransitService
    @Environment(\.routeService) private var routeService
    @Environment(\.tripDetailService) private var tripDetailService
    @Environment(\.walkingRouter) private var walkingRouter
    @Environment(\.bikeShareService) private var bikeShareService
    @Environment(\.avlClient) private var avlClient
    @Environment(\.disruptionAlertService) private var disruptionAlertService
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.activeRouteRealtimeService) private var activeRouteRealtimeService
    @Environment(\.watchSync) private var watchSync
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: PersistedFavouriteStop.displayOrder) private var savedFavourites: [PersistedFavouriteStop]

    @State private var isMainSheetPresented = false
    @State private var isOnboardingPresented = false
    @State private var mapHeight: CGFloat = 0
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some View {
        ZStack(alignment: .bottom) {
            StopsMap()
            locationButton
        }
        .overlay(alignment: .top) {
            ActiveRouteBanner(maxExpandedHeight: mapHeight * 0.66)
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            mapHeight = $0
        }
        .sensoryFeedback(.selection, trigger: stopDetail.selectedStop?.id)
        .sensoryFeedback(.impact(weight: .light), trigger: favourites.favouriteStops.count)
        .sheet(isPresented: $isMainSheetPresented) { mainSheet }
        .fullScreenCover(isPresented: onboardingPresentationBinding, onDismiss: onboardingDidDismiss) {
            onboarding
        }
        .task { await loadAppData() }
        .task(id: router.liveTripDetailSelection) { await followTripDetail() }
        .task(id: favouriteBoardsRefreshID) { await keepFavouriteBoardsCurrent() }
        .task(id: networkLinesLoadID) { await loadNetworkLines() }
        .task(id: activeRouteFollowID) {
            await router.followActiveRoute(using: activeRouteRealtimeService, liveActivityManager: liveActivityManager)
        }
        .onAppear(perform: appear)
        .onChange(of: isMainSheetPresented) { keepMainSheetPresented() }
        // Watch the stops, not the models: editing a favourite keeps the same objects.
        .onChange(of: savedFavourites.map(\.stop)) { syncSavedFavourites() }
        .onChange(of: locationService.currentLocation) { locationDidChange() }
        .onChange(of: router.detent) { _, detent in router.sheetDetentDidChange(to: detent) }
        .onChange(of: activeRoute.route, initial: true) { _, route in watchSync.update(route: route) }
        .onChange(of: router.tripDetailSelection) { _, selection in router.tripDetailSelectionDidChange(to: selection) }
        .onChange(of: tripDetail.snapshot?.instance) { router.fitMapToTripIfNeeded() }
        .onChange(of: preferences.includedRouteModes, initial: true) {
            router.includeRouteModes(preferences.includedRouteModes)
        }
        .onChange(of: scenePhase, initial: true) { router.isSceneActive = scenePhase == .active }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            openPendingHandoff()
        }
        // An intent performs after the app has come forward, so becoming active is too early for it.
        .onReceive(
            NotificationCenter.default.publisher(for: TransitIntentHandoff.didSaveNotification)
                .receive(on: DispatchQueue.main)
        ) { _ in
            openPendingHandoff()
        }
        .onOpenURL { open(TransitIntentHandoff(url: $0)) }
        .onContinueUserActivity(CSSearchableItemActionType) { open(TransitIntentHandoff(spotlightActivity: $0)) }
        .onContinueUserActivity(StopUserActivity.type) { open(StopUserActivity.handoff(from: $0)) }
    }
}

// MARK: - Subviews

private extension MapScreen {
    static let regularWidthPresentationDetent = PresentationDetent.fraction(1)

    var locationButton: some View {
        VStack {
            HStack {
                Spacer()
                LocationPermissionButton(
                    authorizationStatus: locationService.authorizationStatus,
                    requestLocation: router.requestLocation
                )
                .padding(.trailing, 16)
                .padding(
                    .top,
                    activeRoute.isActive ? ActiveRouteBannerMetrics.reservedHeight(for: dynamicTypeSize) + 8 : 12
                )
            }

            Spacer()
        }
    }

    var mainSheet: some View {
        MainSheet(isPeeking: reservesActiveRoute && router.detent == .minimized)
            .safePresentationPlacement()
            .presentationDetents(
                sizeClass == .compact
                    ? SheetDetent.presentationDetents(reservingActiveRoute: reservesActiveRoute)
                    : [Self.regularWidthPresentationDetent],
                selection: sheetPresentationDetent
            )
            .presentationBackground(Color(uiColor: .systemBackground))
            .presentationBackgroundInteraction(backgroundInteraction)
            .presentationCornerRadius(40)
            .interactiveDismissDisabled()
            // Keep the observation-based preference dependency explicit at
            // this presentation boundary. Sheets have a separate hosting
            // hierarchy, so relying on an inherited object can crash before
            // the sheet's first body is rendered.
            .environment(preferences)
            .featureModels(router.models)
            .environment(router)
            .environment(router.locationService)
    }

    var onboarding: some View {
        OnboardingView {
            hasCompletedOnboarding = true
            isOnboardingPresented = false
        }
        .ignoresSafeArea()
    }

    /// While a route is active, the compact sheet stops below the pinned route.
    var reservesActiveRoute: Bool {
        sizeClass == .compact && activeRoute.isActive
    }

    var backgroundInteraction: PresentationBackgroundInteraction {
        guard sizeClass == .compact else { return .enabled }
        // The pinned route stays usable above the sheet at every height. Name the
        // custom tallest detent, so UIKit leaves the map undimmed and accessible there.
        return reservesActiveRoute
            ? .enabled(upThrough: SheetDetent.activeRouteExpandedPresentationDetent)
            : .enabled(upThrough: SheetDetent.mediumPresentationDetent)
    }

    var sheetPresentationDetent: Binding<PresentationDetent> {
        Binding(
            get: {
                // Regular width (iPad) only supports a single detent, so the
                // selection must match it or UIKit throws.
                sizeClass == .compact
                    ? router.detent.presentationDetent(reservingActiveRoute: reservesActiveRoute)
                    : Self.regularWidthPresentationDetent
            },
            set: { presentationDetent in
                guard sizeClass == .compact else { return }
                router.detent = SheetDetent(presentationDetent: presentationDetent)
            }
        )
    }

    var onboardingPresentationBinding: Binding<Bool> {
        Binding(
            get: { isOnboardingPresented },
            set: { presented in
                isOnboardingPresented = presented
                if !presented {
                    // Preserve the previous swipe-to-dismiss behaviour while
                    // waiting for the cover's dismissal callback before
                    // presenting the main sheet.
                    hasCompletedOnboarding = true
                }
            }
        )
    }
}

// MARK: - Lifecycle

private extension MapScreen {
    /// Restarts following the active route when it changes or the app becomes active.
    var activeRouteFollowID: String {
        guard let route = activeRoute.route else { return "none" }
        return "\(route.id)|\(route.startedAt.timeIntervalSince1970)|\(router.isSceneActive)"
    }

    /// Restarts the favourite board refresh when the favourites change, Home is
    /// shown or hidden, or boards become loadable.
    var favouriteBoardsRefreshID: String {
        let canLoadBoards = liveTransitService.isConfigured || favourites.gtfsFeedStatus.isReady
        let stopIDs = favourites.favouriteStops.map(\.id).joined(separator: "|")
        return "\(stopIDs)|\(router.selectedTab == .home)|\(canLoadBoards)"
    }

    /// Reloads the network lines when a feed is installed or updated, once any are wanted.
    var networkLinesLoadID: String {
        let status = favourites.gtfsFeedStatus
        let downloadedAt = status.downloadedAt?.timeIntervalSince1970 ?? 0
        return "\(status.isReady)|\(downloadedAt)|\(!preferences.networkLineModes.isEmpty)"
    }

    func loadNetworkLines() async {
        guard favourites.gtfsFeedStatus.isReady, !preferences.networkLineModes.isEmpty else { return }
        await map.loadNetworkLines(using: gtfsService)
    }

    func appear() {
        if !isMainSheetPresented, !isOnboardingPresented {
            if hasCompletedOnboarding {
                isMainSheetPresented = true
            } else {
                isOnboardingPresented = true
            }
        }
        syncSavedFavourites()
        openPendingHandoff()
    }

    /// Loads what the map and Home show once the map is on screen.
    func loadAppData() async {
        activeRoute.restore()
        routePlanner.loadRoutePlanner()
        search.loadRecentStops()
        locationService.startUpdatingIfAllowed()
        await favourites.refreshFeedStatus(using: gtfsService)
        (routeService as? MobiliteitRouteService)?.prepareForRouting()
        await map.loadBikeShareStations(using: bikeShareService)
        await map.loadStops(
            near: locationService.currentLocation,
            using: liveTransitService,
            gtfsService: gtfsService,
            walkingRouter: walkingRouter
        )
        await alerts.refresh(using: avlClient, disruptionAlertService: disruptionAlertService)
    }

    func followTripDetail() async {
        guard let selection = router.liveTripDetailSelection else {
            tripDetail.deactivate()
            return
        }
        await tripDetail.observe(selection, using: tripDetailService)
    }

    func keepFavouriteBoardsCurrent() async {
        guard router.selectedTab == .home else { return }
        await favourites.keepBoardsCurrent(using: liveTransitService, gtfsService: gtfsService)
    }

    func syncSavedFavourites() {
        favourites.savedFavouritesDidChange(savedFavourites.map(\.stop), in: modelContext)
    }

    func locationDidChange() {
        map.locationDidChange(
            to: locationService.currentLocation,
            using: liveTransitService,
            gtfsService: gtfsService,
            walkingRouter: walkingRouter
        )
        router.calculateWaitingRouteIfNeeded()
    }

    func keepMainSheetPresented() {
        if !isMainSheetPresented, hasCompletedOnboarding, !isOnboardingPresented {
            isMainSheetPresented = true
        }
    }

    func onboardingDidDismiss() {
        if hasCompletedOnboarding {
            isMainSheetPresented = true
            rootModel?.onboardingDidFinish()
        }
    }

    func openPendingHandoff() {
        open(TransitIntentHandoff.consumePending())
    }

    func open(_ handoff: TransitIntentHandoff?) {
        guard let handoff else { return }
        router.handle(handoff)
    }
}

extension View {
    func safePresentationPlacement() -> some View {
        if #available(anyAppleOS 27.0, *) {
            return self.presentationPlacement(.leading)
        } else {
            return self
        }
    }
}

#Preview {
    MapScreen()
        .previewEnvironment()
}

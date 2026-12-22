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
    @Environment(NavigationModel.self) private var navigation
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
    @Query(sort: PersistedFavouriteStop.displayOrder) private var savedFavourites: [PersistedFavouriteStop]

    @State private var isMainSheetPresented = false
    @State private var isOnboardingPresented = false
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some View {
        ZStack(alignment: .bottom) {
            StopsMap()
            if navigation.isOnScreen {
                NavigationScreen()
                    .transition(.opacity)
            } else {
                locationButton
            }
        }
        .sensoryFeedback(.selection, trigger: stopDetail.selectedStop?.id)
        .sensoryFeedback(.impact(weight: .light), trigger: favourites.favouriteStops.count)
        .sheet(isPresented: $isMainSheetPresented) { mainSheet }
        .sheet(item: Bindable(navigation).sheet) { navigationSheet($0) }
        .fullScreenCover(isPresented: onboardingPresentationBinding, onDismiss: onboardingDidDismiss) {
            onboarding
        }
        .task { await loadAppData() }
        .task(id: router.liveTripDetailSelection) { await followTripDetail() }
        .task(id: favouriteBoardsRefreshID) { await keepFavouriteBoardsCurrent() }
        .task(id: networkLinesLoadID) { await loadNetworkLines() }
        .onAppear(perform: appear)
        .onChange(of: isMainSheetPresented) { keepMainSheetPresented() }
        .onChange(of: navigation.isOnScreen, initial: true) { navigationDidAppearOrLeave() }
        // Watch the stops, not the models: editing a favourite keeps the same objects.
        .onChange(of: savedFavourites.map(\.stop)) { syncSavedFavourites() }
        .onChange(of: locationService.currentLocation) { locationDidChange() }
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
            if let instruction = navigation.instruction {
                NavigationMinimisedBar(instruction: instruction, expand: router.showNavigation)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
            }
            HStack(alignment: .top) {
                #if DEBUG || targetEnvironment(simulator)
                NavigationSimulationBar()
                    .padding([.leading, .top], 12)
                #endif
                Spacer()
                LocationPermissionButton(
                    authorizationStatus: locationService.authorizationStatus,
                    requestLocation: router.requestLocation
                )
                .padding(.trailing, 16)
                .padding(.top, 12)
            }

            Spacer()
        }
    }

    func navigationSheet(_ sheet: NavigationModel.Sheet) -> some View {
        Group {
            switch sheet {
            case .allSteps:
                NavigationStepsScreen()
                    .presentationDetents([.medium, .large])
                    .presentationBackground(Color(uiColor: .systemGroupedBackground))
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            case .end:
                NavigationEndScreen()
                    .presentationBackground(Color(uiColor: .systemGroupedBackground))
            }
        }
        .environment(preferences)
        .featureModels(router.models)
        .environment(router)
        .environment(router.locationService)
    }

    var mainSheet: some View {
        MainSheet()
            .safePresentationPlacement()
            .presentationDetents(
                sizeClass == .compact
                    ? SheetDetent.presentationDetents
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

    var backgroundInteraction: PresentationBackgroundInteraction {
        guard sizeClass == .compact else { return .enabled }
        return .enabled(upThrough: SheetDetent.mediumPresentationDetent)
    }

    var sheetPresentationDetent: Binding<PresentationDetent> {
        Binding(
            get: {
                // Regular width (iPad) only supports a single detent, so the
                // selection must match it or UIKit throws.
                sizeClass == .compact
                    ? router.detent.presentationDetent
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
    /// Restarts the favourite board refresh when the favourites change, Home is
    /// shown or hidden, or boards become loadable.
    var favouriteBoardsRefreshID: String {
        let canLoadBoards = liveTransitService.isConfigured || favourites.gtfsFeedStatus.isReady
        let stopIDs = favourites.favouriteStops.map(\.id).joined(separator: "|")
        return "\(stopIDs)|\(router.selectedTab == .home)|\(canLoadBoards)|\(isOutOfSight)"
    }

    /// Navigation keeps the app running with the screen off. Nothing behind it
    /// has to stay up to date then.
    var isOutOfSight: Bool {
        navigation.isOnScreen || (navigation.isActive && !router.isSceneActive)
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
        if !isMainSheetPresented, !isOnboardingPresented, !navigation.isOnScreen {
            if hasCompletedOnboarding {
                isMainSheetPresented = true
            } else {
                isOnboardingPresented = true
            }
        }
        syncSavedFavourites()
        map.centerOnLaunch(
            location: locationService.currentLocation,
            isAuthorized: [.authorizedAlways, .authorizedWhenInUse].contains(
                locationService.authorizationStatus
            )
        )
        openPendingHandoff()
    }

    /// Loads what the map and Home show once the map is on screen.
    func loadAppData() async {
        routePlanner.loadRoutePlanner()
        search.loadRecentStops()
        locationService.startUpdatingIfAllowed()
        // A new timetable would replace the one the trip under way is based on.
        if !navigation.isActive { await favourites.refreshFeedStatus(using: gtfsService) }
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
        guard router.selectedTab == .home, !isOutOfSight else { return }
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
        if !isMainSheetPresented, hasCompletedOnboarding, !isOnboardingPresented, !navigation.isOnScreen {
            isMainSheetPresented = true
        }
    }

    /// Navigation has its own card, so the main sheet leaves while it is open.
    func navigationDidAppearOrLeave() {
        if navigation.isOnScreen {
            isMainSheetPresented = false
        } else {
            keepMainSheetPresented()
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

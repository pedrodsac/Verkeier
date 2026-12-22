import MobiliteitKit
import SwiftData
import SwiftUI

@main
struct VerkéierApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var locationService: LocationService
    @State private var preferences = AppPreferences.shared
    @State private var featureModels: FeatureModels
    @State private var router: SheetRouter
    private let configuration: AppConfiguration
    private let avlClient: any AVLClient
    private let bikeShareService: any BikeShareService
    private let gtfsService: any GTFSService
    private let liveTransitService: any LiveTransitService
    private let routeService: any RouteService
    private let tripDetailService: any TripDetailService
    private let routeRealtimeService: any RouteRealtimeService
    private let walkingRouter: any WalkingRouting
    private let bundledRoutingDatasetInstaller: BundledRoutingDatasetInstaller
    private let routingOptimisationService: any RoutingOptimisationService
    @State private var rootModel: RootModel
    private let modelContainer: ModelContainer
    @State private var liveActivityManager: LiveActivityManager
    @State private var departureReminderService = DepartureReminderService()
    @State private var disruptionAlertService = DisruptionAlertService()
    @State private var commuteReminderService: CommuteReminderService
    private let navigationGuidance: NavigationGuidanceService
    #if DEBUG || targetEnvironment(simulator)
    private let navigationSimulator: NavigationSimulator
    #endif

    init() {
        let configuration = AppConfiguration.current
        self.configuration = configuration
        let avlClient = LiveAVLClient(feedURL: configuration.avlMessagesURL)
        self.avlClient = avlClient
        bikeShareService = JCDecauxBikeShareService(configuration: configuration)
        let gtfsService = MobiliteitGTFSService(supplementBaseURL: configuration.apiProxyURL)
        self.gtfsService = gtfsService
        #if targetEnvironment(simulator) || ROUTING_BENCHMARK
        let liveTransitService = MobiliteitLiveTransitService(
            proxyURL: configuration.apiProxyURL,
            diagnostics: SimulatorRouteBenchmark.enabled ? BenchmarkNetworkRecorder.shared.observer : nil
        )
        #else
        let liveTransitService = MobiliteitLiveTransitService(proxyURL: configuration.apiProxyURL)
        #endif
        self.liveTransitService = liveTransitService
        let routingDatasetManager = RoutingDatasetManager()
        let transferWalkStore = TransferWalkStore.makeDefault()
        let walkingRouter = LocalFirstWalkingRouter(
            datasetManager: routingDatasetManager,
            transferWalkStore: transferWalkStore
        )
        self.walkingRouter = walkingRouter
        let bundledRoutingDatasetInstaller = BundledRoutingDatasetInstaller(
            datasetManager: routingDatasetManager
        )
        self.bundledRoutingDatasetInstaller = bundledRoutingDatasetInstaller
        let graphInstall = Task(priority: .utility) {
            await bundledRoutingDatasetInstaller.installIfNeeded()
        }
        let graphPreparation = Task(priority: .utility) {
            _ = await graphInstall.value
            await walkingRouter.prepareLocalGraph()
        }
        let routeService = MobiliteitRouteService(
            gtfsService: gtfsService,
            realtimeClient: liveTransitService.realtimeRoutingClient,
            bikeShareService: bikeShareService,
            walkingRouter: walkingRouter,
            roadRouteProvider: LocalFirstRoadRouteProvider(walkingRouter: walkingRouter),
            bicycleRouter: walkingRouter,
            graphPreparation: graphPreparation,
            snapshotCacheDirectory: MobiliteitGTFSService.routingSnapshotCacheDirectory
        )
        #if targetEnvironment(simulator) || ROUTING_BENCHMARK
        if !SimulatorRouteBenchmark.enabled { routeService.prepareForRouting() }
        #else
        routeService.prepareForRouting()
        #endif
        self.routeService = routeService
        self.tripDetailService = routeService
        self.routeRealtimeService = routeService
        let optimisationEnvironment = RoutingOptimisationEnvironment.production(store: transferWalkStore)
        routingOptimisationService =
            optimisationEnvironment.mode == .off
            ? UnavailableRoutingOptimisationService()
            : TransferWalkOptimisationService(
                environment: optimisationEnvironment,
                computer: walkingRouter,
                timetable: gtfsService,
                transferRequests: { [engine = routeService.engine] url in
                    try await engine.router(for: url).transferWalkingRequests()
                },
                graphInstall: graphInstall
            )
        _rootModel = State(
            initialValue: RootModel(
                initialRequirement: optimisationEnvironment.mode == .off
                    ? .notNeeded : RoutingOptimisationLaunchCheck.requirement(in: optimisationEnvironment),
                needsTimetable: MobiliteitGTFSService.installedTimetableIdentity() == nil,
                onboardingCompleted: UserDefaults.standard.bool(forKey: "hasCompletedOnboarding"),
                background: UIKitBackgroundActivity()
            )
        )
        let locationWakes = SignificantChangeLocationWakes()
        let commuteReminderService = CommuteReminderService(
            calendarService: EventKitCalendarEventService(),
            resolver: EventDestinationResolver(
                geocoder: MapKitPlaceGeocoder(),
                coverage: TimetableTransitCoverage(gtfsService: gtfsService),
                store: .shared
            ),
            routeService: routeService,
            scheduler: BackgroundTaskCommuteRefreshScheduler(),
            locationWakes: locationWakes
        )
        locationWakes.onMove = { [weak commuteReminderService] location in
            await commuteReminderService?.refreshAfterMove(to: location, preferences: .shared)
        }
        commuteReminderService.updateLocationWakes()
        _commuteReminderService = State(initialValue: commuteReminderService)
        AppNotificationResponder.shared.register()
        let modelContainer = AppModelContainer.make()
        self.modelContainer = modelContainer
        let locationService = LocationService()
        let featureModels = FeatureModels()
        _locationService = State(initialValue: locationService)
        _featureModels = State(initialValue: featureModels)
        let router = SheetRouter(
            models: featureModels,
            locationService: locationService,
            routeService: routeService,
            gtfsService: gtfsService
        )
        _router = State(initialValue: router)
        let liveActivityManager = LiveActivityManager()
        navigationGuidance = Self.makeNavigationGuidance(
            model: featureModels.navigation,
            routeService: routeService,
            bikeShareService: bikeShareService,
            paths: walkingRouter,
            liveActivityManager: liveActivityManager
        )
        navigationGuidance.resume()
        #if DEBUG || targetEnvironment(simulator)
        navigationSimulator = Self.makeNavigationSimulator(
            frontOf: navigationGuidance,
            model: featureModels.navigation,
            paths: walkingRouter,
            liveActivityManager: liveActivityManager
        )
        navigationSimulator.clearLeftovers()
        #endif
        _liveActivityManager = State(initialValue: liveActivityManager)
        let watchTrips = WatchTripPlanner(
            routeService: routeService,
            favourite: { [modelContainer] id in
                let descriptor = FetchDescriptor<PersistedFavouriteStop>(predicate: #Predicate { $0.stopId == id })
                return try? modelContainer.mainContext.fetch(descriptor).first?.stop
            }
        )
        PhoneWatchSync.shared.tripHandler = { await watchTrips.reply(to: $0) }
        PhoneWatchSync.shared.activate()
        TransitIntentService(
            liveTransitService: liveTransitService,
            gtfsService: gtfsService,
            avlClient: avlClient,
            modelContainer: modelContainer,
            liveActivityManager: liveActivityManager
        )
        .register()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if targetEnvironment(simulator) || ROUTING_BENCHMARK
                #if DEBUG
                if RouteTracePreviewData.enabled {
                    RouteTracePreviewHost()
                } else if TripDetailPreviewData.enabled {
                    TripDetailPreviewHost()
                } else if TripContinuationPreviewHost.enabled {
                    TripContinuationPreviewHost()
                } else if SimulatorRouteBenchmark.enabled {
                    SimulatorRouteBenchmarkView()
                } else {
                    RootScreen(model: rootModel)
                }
                #else
                if SimulatorRouteBenchmark.enabled {
                    SimulatorRouteBenchmarkView()
                } else {
                    RootScreen(model: rootModel)
                }
                #endif
                #else
                RootScreen(model: rootModel)
                #endif
            }
            .environment(\.appConfiguration, configuration)
            .environment(\.routeService, routeService)
            .environment(\.tripDetailService, tripDetailService)
            .environment(\.routeRealtimeService, routeRealtimeService)
            .environment(\.walkingRouter, walkingRouter)
            .environment(\.routingOptimisationService, routingOptimisationService)
            .environment(\.gtfsService, gtfsService)
            .environment(\.liveTransitService, liveTransitService)
            .environment(\.bikeShareService, bikeShareService)
            .environment(\.avlClient, avlClient)
            .environment(\.liveActivityManager, liveActivityManager)
            #if DEBUG || targetEnvironment(simulator)
            .environment(\.navigationGuidance, navigationSimulator)
            .environment(\.navigationSimulator, navigationSimulator)
            .task { navigationSimulator.playRequested() }
            #else
            .environment(\.navigationGuidance, navigationGuidance)
            #endif
            .environment(\.departureReminderService, departureReminderService)
            .environment(\.disruptionAlertService, disruptionAlertService)
            .environment(\.commuteReminderService, commuteReminderService)
            .commuteReminderRefresh()
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                navigationGuidance.appDidBecomeActive()
                #if DEBUG || targetEnvironment(simulator)
                navigationSimulator.appDidBecomeActive()
                #endif
            }
            .environment(preferences)
            .featureModels(featureModels)
            .environment(router)
            .environment(locationService)
            .modelContainer(modelContainer)
            .preferredColorScheme(preferences.appearance.colorScheme)
            #if DEBUG && targetEnvironment(simulator)
            .task { LiveActivityPreviewData.startIfRequested() }
            #endif
        }
        .backgroundTask(.appRefresh(BackgroundTaskCommuteRefreshScheduler.identifier)) {
            [commuteReminderService, preferences] in
            await commuteReminderService.refreshInBackground(preferences: preferences)
        }
    }
}

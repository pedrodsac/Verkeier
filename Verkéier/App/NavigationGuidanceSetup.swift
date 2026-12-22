import UIKit

extension VerkéierApp {
    /// Navigation runs without any screen, so it is created at launch and only
    /// reports to the model.
    static func makeNavigationGuidance(
        model: NavigationModel,
        routeService: MobiliteitRouteService,
        bikeShareService: any BikeShareService,
        paths: any WalkGuidanceProviding,
        liveActivityManager: LiveActivityManager
    ) -> NavigationGuidanceService {
        let preferences = AppPreferences.shared
        var location: any NavigationLocationProviding = CoreNavigationLocationService()
        var realtime: any RouteRealtimeService = routeService
        var clock: () -> Date = { .now }
        #if targetEnvironment(simulator)
        let player = SimulatorNavigationPlayer.requested
        if let player {
            location = player
            realtime = player.realtime()
            clock = { player.now }
        }
        let ticksEverySecond = player == nil
        #else
        let ticksEverySecond = true
        #endif
        let guidance = NavigationGuidanceService(
            services: .init(
                location: location,
                paths: paths,
                rerouter: NavigationRerouter(
                    routeService: routeService,
                    bikeShareService: bikeShareService,
                    paths: paths
                ),
                realtime: realtime,
                details: routeService,
                stations: bikeShareService,
                presenter: NavigationActivityPresenter { await liveActivityManager.endTracking() },
                feedback: NavigationFeedback()
            ),
            preferences: preferences,
            clock: clock,
            ticksEverySecond: ticksEverySecond,
            isAppActive: { UIApplication.shared.applicationState == .active }
        )
        #if targetEnvironment(simulator)
        player?.guidance = guidance
        guidance.willStart = { player?.prepare(for: $0, from: $1) }
        #endif
        guidance.onChange = { [weak model] state, now in
            #if targetEnvironment(simulator)
            if let player { model?.simulatedRider = .init(coordinate: player.position) }
            #endif
            model?.update(
                state,
                at: now,
                usesMiles: preferences.distanceUnit == .imperial,
                turnsMap: preferences.navigationTurnsMap
            )
        }
        NavigationIntentActions.takeAlternative = { [weak guidance] id in
            guidance?.send(.takeAlternative(id: id))
        }
        NavigationIntentActions.keepRoute = { [weak guidance] problemID in
            guidance?.send(.keepRoute(problemID: problemID))
        }
        return guidance
    }
}

#if DEBUG || targetEnvironment(simulator)
extension VerkéierApp {
    /// Stands in front of the real guidance, for test builds. Its trips run in a
    /// guidance of their own, with everything but the street map made up.
    static func makeNavigationSimulator(
        frontOf guidance: NavigationGuidanceService,
        model: NavigationModel,
        paths: any WalkGuidanceProviding,
        liveActivityManager: LiveActivityManager
    ) -> NavigationSimulator {
        let simulator = NavigationSimulator(
            guidance: guidance,
            model: model,
            preferences: .shared,
            surroundings: .init(
                streetMap: paths,
                // Keeps the app running with the screen locked.
                background: CoreNavigationLocationService(),
                presenter: NavigationActivityPresenter { await liveActivityManager.endTracking() },
                feedback: NavigationFeedback(),
                isAppActive: { UIApplication.shared.applicationState == .active },
                searchTime: .seconds(2.5)
            )
        )
        NavigationIntentActions.takeAlternative = { [weak simulator] id in
            simulator?.send(.takeAlternative(id: id))
        }
        NavigationIntentActions.keepRoute = { [weak simulator] problemID in
            simulator?.send(.keepRoute(problemID: problemID))
        }
        return simulator
    }
}
#endif

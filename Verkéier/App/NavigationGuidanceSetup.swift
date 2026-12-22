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

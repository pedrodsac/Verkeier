import SwiftUI

/// Starting, following and ending the route the rider is on. The route stays
/// pinned above the sheet while the rest of the app is used, so these flows
/// change the active route, the sheet height and the Live Activity together.
extension SheetRouter {
    /// Whether the selected route option can be started.
    var canStartSelectedRoute: Bool {
        guard let option = models.routePlanner.selectedRouteOption, !option.transitLegs.isEmpty else { return false }
        return !(option.arrivalTime.map { $0 <= models.activeRoute.now() } ?? false)
    }

    /// Pins the selected route option and starts its Live Activity.
    func startSelectedRoute(liveActivityManager: LiveActivityManager) async {
        let planner = models.routePlanner
        guard canStartSelectedRoute, let option = planner.selectedRouteOption else { return }
        let activeRoute = models.activeRoute
        let route = ActiveRoute(
            option: option,
            originTitle: planner.originTitle,
            destinationTitle: planner.destinationTitle,
            startedAt: activeRoute.now(),
            lastRefreshedAt: planner.routeRealtimeUpdatedAt ?? planner.routeLastCalculatedAt
        )
        await start(route, liveActivityManager: liveActivityManager)
    }

    /// Pins a route and starts its Live Activity, replacing any route under way.
    /// Also used for routes started from Apple Watch, with the app in the background.
    func start(_ route: ActiveRoute, liveActivityManager: LiveActivityManager) async {
        let activeRoute = models.activeRoute
        activeRouteReturnDetent = nil
        animate {
            activeRoute.start(route)
            if detent == .expanded { detent = .medium }
        }
        let announcement = "Route to \(route.destinationTitle) started"
        AccessibilityNotification.Announcement(announcement).post()
        await liveActivityManager.startRouteTracking(route, now: activeRoute.now())
    }

    /// Ends the route the rider started.
    func endActiveRoute(liveActivityManager: LiveActivityManager) async {
        guard models.activeRoute.isActive else { return }
        collapseActiveRoute()
        animate { models.activeRoute.end() }
        AccessibilityNotification.Announcement("Route ended").post()
        await liveActivityManager.endRouteTracking()
    }

    /// Shows or hides the full live timeline of the active route. The sheet
    /// drops out of the way while it is shown and returns afterwards.
    func setActiveRouteExpanded(_ expanded: Bool) {
        let activeRoute = models.activeRoute
        guard activeRoute.isActive, activeRoute.isExpanded != expanded else { return }
        if expanded {
            activeRouteReturnDetent = detent
            animate {
                activeRoute.isExpanded = true
                detent = .minimized
            }
        } else {
            collapseActiveRoute()
        }
    }

    /// Opens a ride of the expanded active route in the sheet, putting the route away.
    func openTripFromActiveRoute(_ selection: TripDetailSelection) {
        collapseActiveRoute()
        let route = SheetRoute.tripDetail(selection)
        animate {
            switch selectedTab {
            case .home: homePath.append(route)
            case .plan: planPath.append(route)
            case .settings:
                selectedTab = .home
                homePath = [route]
            }
            detent = route.defaultDetent
        }
    }

    /// The rider moved the sheet. Pulling it up collapses the expanded route.
    func sheetDetentDidChange(to newDetent: SheetDetent) {
        guard models.activeRoute.isExpanded, newDetent != .minimized else { return }
        activeRouteReturnDetent = nil
        animate { models.activeRoute.isExpanded = false }
    }

    /// Reads live data for the active route now and passes it to the Live Activity.
    func refreshActiveRoute(
        using service: any ActiveRouteRealtimeService,
        liveActivityManager: LiveActivityManager
    ) async {
        let activeRoute = models.activeRoute
        await activeRoute.refresh(using: service)
        if let route = activeRoute.route {
            await liveActivityManager.updateRouteTracking(route, now: activeRoute.now())
        }
    }

    /// Keeps the active route current while the app is in use, and ends it
    /// once it is past its final arrival.
    func followActiveRoute(
        using service: any ActiveRouteRealtimeService,
        liveActivityManager: LiveActivityManager
    ) async {
        let activeRoute = models.activeRoute
        guard isSceneActive, let route = activeRoute.route else { return }
        await liveActivityManager.resumeRouteTracking(route, now: activeRoute.now())
        while !Task.isCancelled {
            if let finished = activeRoute.route, finished.hasEnded(at: activeRoute.now()) {
                collapseActiveRoute()
                animate { activeRoute.end() }
                await liveActivityManager.endRouteTracking(finished, now: activeRoute.now())
                return
            }
            await refreshActiveRoute(using: service, liveActivityManager: liveActivityManager)
            do { try await Task.sleep(for: activeRoute.refreshInterval) } catch { return }
        }
    }

    private func collapseActiveRoute() {
        let activeRoute = models.activeRoute
        guard activeRoute.isExpanded else { return }
        let returnDetent = activeRouteReturnDetent ?? .medium
        activeRouteReturnDetent = nil
        animate {
            activeRoute.isExpanded = false
            if detent == .minimized { detent = returnDetent }
        }
    }
}

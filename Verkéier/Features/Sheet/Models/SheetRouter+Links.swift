import Foundation

/// Opens what Siri, Shortcuts, widgets, deep links and Spotlight ask for.
extension SheetRouter {
    func handle(
        _ handoff: TransitIntentHandoff,
        liveTransitService: any LiveTransitService,
        liveActivityManager: LiveActivityManager
    ) {
        switch handoff {
        case .showNearbyStops:
            showHome()
        case let .openFavouriteStop(stopId):
            openFavouriteStop(id: stopId)
        case let .trackNextDeparture(stopId):
            guard let stop = openFavouriteStop(id: stopId) else { return }
            Task {
                await models.stopDetail.trackNextDeparture(
                    from: stop,
                    using: liveTransitService,
                    gtfsService: gtfsService,
                    liveActivityManager: liveActivityManager
                )
            }
        case let .planRoute(destinationName):
            planRoute(toPlaceNamed: destinationName)
        case let .planRouteArrivingBy(name, latitude, longitude, arriveBy):
            planRoute(
                to: LocationPoint(name: name, latitude: latitude, longitude: longitude),
                arrivingBy: arriveBy
            )
        }
    }

    /// Opens a favourite's departures, or search when it is no longer saved.
    @discardableResult
    private func openFavouriteStop(id stopId: String) -> Stop? {
        guard let stop = models.favourites.favouriteStops.first(where: { $0.id == stopId }) else {
            showSearch()
            return nil
        }
        selectStop(stop)
        show([.stopDetail(stop)], detent: .expanded)
        return stop
    }

    /// Plans to a calendar event's place, arriving in time when that is still possible.
    private func planRoute(to location: LocationPoint, arrivingBy arriveBy: Date) {
        let title = location.name ?? "Event"
        selectRouteOrigin(nil)
        selectRouteDestination(RoutePlace(title: title, location: location, source: .search))
        models.routePlanner.setRoutePlanningTime(arriveBy > Date() ? .arriveBy(arriveBy) : .leaveNow)
        showDirections()
    }

    /// Plans a route to the stop a spoken place name clearly refers to, or
    /// shows the search results to pick from.
    private func planRoute(toPlaceNamed name: String) {
        let search = models.search
        search.searchQuery = name
        Task {
            await search.searchStops(using: gtfsService)
            if let stop = search.confidentMatch(for: name) {
                selectStop(stop)
                Task { await models.map.loadGTFSMapStops(using: gtfsService) }
                showPlanTab()
            } else {
                showSearch()
            }
        }
    }
}

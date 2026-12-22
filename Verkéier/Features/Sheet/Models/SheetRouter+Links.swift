import Foundation

/// Opens what Siri, Shortcuts, controls, widgets, deep links and Spotlight ask for.
extension SheetRouter {
    func handle(_ handoff: TransitIntentHandoff) {
        // The rest of the app is behind the navigation screen.
        if handoff != .openNavigation { models.navigation.isMinimised = models.navigation.isActive }
        switch handoff {
        case .showNearbyStops, .openScreen(.nearby):
            showHome()
            requestLocation()
        case .openScreen(.search):
            showSearch()
        case .openScreen(.plan):
            showPlanTab()
        case .openScreen(.alerts):
            showAlerts()
        case let .openFavouriteStop(stopId):
            openStop(id: stopId)
        case let .planRoute(destinationName):
            planRoute(toPlaceNamed: destinationName)
        case let .planRouteToStop(stopId):
            planRoute(toStopWithID: stopId)
        case let .openCommute(id):
            planCommute(id: id)
        case let .planRouteArrivingBy(name, latitude, longitude, arriveBy):
            planRoute(
                to: LocationPoint(name: name, latitude: latitude, longitude: longitude),
                arrivingBy: arriveBy
            )
        case .openNavigation:
            showNavigation()
        case let .search(query):
            search(for: query)
        }
    }

    /// Opens a stop's departures, or search when the app no longer knows it.
    private func openStop(id stopId: String) {
        guard let stop = stop(withID: stopId) else {
            showSearch()
            return
        }
        stopOpenedFromLink = stop.id
        selectStop(stop)
        show([.stopDetail(stop)], detent: .expanded)
    }

    private func planRoute(toStopWithID stopId: String) {
        guard let stop = stop(withID: stopId) else {
            showSearch()
            return
        }
        planRouteFromHere(to: stop)
    }

    /// From where the rider is now, whatever was planned before.
    private func planRouteFromHere(to stop: Stop) {
        selectRouteOrigin(nil)
        selectRouteDestination(RoutePlace(stop: stop, source: .selectedStop))
        showDirections()
    }

    /// From where the rider is now to a place, arriving by a time that has
    /// not passed yet, as a calendar commute reminder asks.
    private func planRoute(to location: LocationPoint, arrivingBy arriveBy: Date) {
        let title = location.name ?? "Event"
        selectRouteOrigin(nil)
        selectRouteDestination(RoutePlace(title: title, location: location, source: .search))
        models.routePlanner.setRoutePlanningTime(arriveBy > Date() ? .arriveBy(arriveBy) : .leaveNow)
        showDirections()
    }

    private func planCommute(id: String) {
        // A link can arrive before the planner has loaded its saved commutes.
        models.routePlanner.loadRoutePlanner(using: plannerStore)
        guard models.routePlanner.commutePresets.contains(where: { $0.id == id }) else {
            showPlanTab()
            return
        }
        applyCommutePreset(id)
        showDirections()
    }

    private func search(for query: String) {
        models.search.searchQuery = query
        // The search screen runs the search.
        showSearch()
    }

    /// Plans a route to the place a name clearly refers to, or shows the
    /// planner's matches to pick the destination from.
    private func planRoute(toPlaceNamed name: String) {
        models.routePlanner.clearEndpoints()
        showPlanTab()
        Task {
            if let place = await models.search.place(named: name, using: gtfsService) {
                planRouteFromHere(to: place)
            } else {
                showRoutePlaceSearch(.destination, query: name)
            }
        }
    }

    private func stop(withID id: String) -> Stop? {
        models.favourites.favouriteStops.first { $0.id == id } ?? knownStops.stop(withID: id)
    }
}

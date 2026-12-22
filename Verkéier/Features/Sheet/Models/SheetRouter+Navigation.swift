import Foundation

/// Leaving the navigation screen for the rest of the app.
extension SheetRouter {
    /// Plans from here to the same destination. The trip goes on in the bar
    /// until the rider starts another one.
    func showOtherRoutes() {
        guard let destination = models.navigation.state?.trip.destination else { return }
        models.navigation.isMinimised = true
        selectRouteOrigin(nil)
        selectRouteDestination(
            RoutePlace(title: destination.name ?? "", location: destination, source: .search)
        )
        models.routePlanner.setRoutePlanningTime(.leaveNow)
        showDirections()
    }

    /// Opens the trip under way, for example from its Live Activity.
    func showNavigation() {
        guard models.navigation.isActive else { return }
        models.navigation.isMinimised = false
    }
}

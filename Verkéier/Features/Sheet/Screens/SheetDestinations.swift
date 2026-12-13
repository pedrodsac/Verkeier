import SwiftUI

/// Maps each sheet route to its screen, for the Home and Plan navigation stacks.
/// ``SheetRouter`` prepares the feature models when a route is shown.
struct SheetDestinations: View {
    let route: SheetRoute

    var body: some View {
        switch route {
        case .search:
            SearchScreen()
                // It already leaves room for the search bar, as at the root.
                .ignoresSafeArea(.container, edges: .top)
        case .stopGroup:
            StopGroupScreen()
        case let .stopDetail(stop):
            StopDetailScreen(stop: stop)
        case .directionsForPreset:
            RoutePlannerScreen(context: .commute)
        case let .routePlaceSearch(endpoint, query):
            PlaceSearchScreen(endpoint: endpoint, query: query)
        case .nearbyDestinations:
            NearbyDestinationsScreen()
        case .routeTimeline:
            RouteTimelineScreen()
        case let .departureTrip(departure, stop):
            DepartureTripScreen(departure: departure, stop: stop)
        case let .tripDetail(selection):
            TripDetailScreen(selection: selection)
        case let .lineDetail(route):
            LineDetailScreen(route: route)
        case .alerts:
            AlertsScreen()
        }
    }
}

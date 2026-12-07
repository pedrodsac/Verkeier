import SwiftUI

/// Nearby stops to choose a route destination from, pushed from the place search.
struct NearbyDestinationsScreen: View {
    @Environment(MapModel.self) private var map
    @Environment(SheetRouter.self) private var router

    var body: some View {
        List(map.distinctNearbyStops) { stop in
            let place = RoutePlace(stop: stop, source: .search)
            Button {
                router.selectRouteDestination(place)
                router.closeRoutePlaceSearch()
            } label: {
                RoutePlaceRow(place: place)
            }
            .buttonStyle(.plain)
        }
        .listStyle(.insetGrouped)
        .overlay {
            // The list reloads as the rider moves.
            if map.distinctNearbyStops.isEmpty {
                if map.isLoadingNearbyStops {
                    ProgressView("Finding nearby stops")
                } else {
                    ContentUnavailableView("No nearby stops", systemImage: "mappin.slash")
                }
            }
        }
        .navigationTitle("Nearby Stops")
        .toolbarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
    }
}

#Preview {
    let models = FeatureModels()
    models.map.nearbyStops = [
        Stop(
            id: "stop-1",
            name: "Hamilius",
            locality: "Luxembourg",
            location: LocationPoint(latitude: 49.6107, longitude: 6.1268),
            modes: [.bus, .tram],
            dataSource: .mock
        )
    ]
    return NavigationStack {
        NearbyDestinationsScreen()
    }
    .previewEnvironment(models)
}

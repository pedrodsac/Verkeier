import SwiftUI

/// Search destination pushed from a Plan endpoint. The endpoint's current
/// value and the device location stay above the recent places. Nearby stops are
/// listed for an origin, and one tap away for a destination.
struct PlaceSearchScreen: View {
    @Environment(RoutePlannerModel.self) private var model
    @Environment(MapModel.self) private var map
    @Environment(SheetRouter.self) private var router
    @Environment(LocationService.self) private var locationService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.gtfsService) private var gtfsService
    @Environment(\.placeSearchService) private var placeSearchService

    let endpoint: RouteEndpoint

    @State private var query: String
    @State private var results: [RoutePlace] = []
    @State private var isSearching = false
    @State private var isSearchActive = true
    @State private var focusSearch = true

    /// `query` fills in the search, as when Siri heard a name but not which place.
    init(endpoint: RouteEndpoint, query: String = "") {
        self.endpoint = endpoint
        _query = State(initialValue: query)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var selectedPlace: RoutePlace? {
        model.selectedPlace(for: endpoint)
    }

    private var currentLocation: RoutePlace? {
        locationService.currentRoutePlace
    }

    /// Nearby stops, without the one already selected above them.
    private var nearbyPlaces: [RoutePlace] {
        map.distinctNearbyStops
            .map { RoutePlace(stop: $0, source: .search) }
            .filter { $0.id != selectedPlace?.id }
    }

    var body: some View {
        // Keep the search bar in a stable host while the results content changes.
        // Replacing the root conditional view on the first keystroke can otherwise
        // recreate the UIKit search bar and resign its first responder.
        ZStack(alignment: .top) {
            searchContent
        }
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            StopSearchBar(
                text: $query,
                isActive: $isSearchActive,
                focusRequested: $focusSearch,
                placeholder: endpoint.searchPrompt,
                accessibilityIdentifier: "route-place-search",
                accessibilityLabel: endpoint.searchTitle,
                onActivate: {},
                onCancel: dismiss.callAsFunction
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
        }
        .onAppear {
            isSearchActive = true
            focusSearch = true
        }
        .task(id: query) {
            await updateResults()
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        if trimmedQuery.isEmpty {
            List {
                Section {
                    currentLocationButton

                    if let selectedPlace,
                        selectedPlace.id != currentLocation?.id
                    {
                        placeButton(selectedPlace)
                    }

                    // Riders seldom travel to a stop they are already near.
                    if endpoint == .destination, !nearbyPlaces.isEmpty {
                        NavigationLink(value: SheetRoute.nearbyDestinations) {
                            RoutePlaceRow(
                                title: String(localized: "Nearby Stops"),
                                subtitle: nil,
                                systemImage: "mappin.and.ellipse",
                                tint: .blue
                            )
                        }
                    }
                }

                let recents = model.recentPlaces(excludingPinnedFor: endpoint, currentLocation: currentLocation)
                if endpoint == .origin, !nearbyPlaces.isEmpty {
                    Section("Nearby") {
                        // Fewer when there are recents, so they stay in reach.
                        ForEach(nearbyPlaces.prefix(recents.isEmpty ? 6 : 4)) { place in
                            placeButton(place)
                        }
                    }
                }

                if !recents.isEmpty {
                    Section("Recent") {
                        ForEach(recents) { place in
                            placeButton(place)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        } else if isSearching && results.isEmpty {
            ProgressView("Searching")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if results.isEmpty {
            ContentUnavailableView(
                "No matches",
                systemImage: "mappin.slash",
                description: Text("Try another stop, address, or place name.")
            )
        } else {
            List {
                let stops = results.filter(\.isStop)
                let places = results.filter { !$0.isStop }
                if !stops.isEmpty {
                    Section("Stops") {
                        ForEach(stops) { placeButton($0) }
                    }
                }
                if !places.isEmpty {
                    Section("Places & Addresses") {
                        ForEach(places) { placeButton($0) }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    private var currentLocationButton: some View {
        Button(action: selectCurrentLocation) {
            RoutePlaceRow(
                title: "Current Location",
                subtitle: currentLocation?.subtitle ?? "Live device location",
                systemImage: "location.fill",
                tint: .blue
            )
        }
        .buttonStyle(.plain)
        .disabled(endpoint == .destination && currentLocation == nil)
    }

    private func placeButton(_ place: RoutePlace) -> some View {
        Button {
            select(place)
            dismiss()
        } label: {
            RoutePlaceRow(place: place)
        }
        .buttonStyle(.plain)
    }

    private func selectCurrentLocation() {
        guard endpoint == .origin || currentLocation != nil else { return }
        select(endpoint == .origin ? nil : currentLocation)
        dismiss()
    }

    private func select(_ place: RoutePlace?) {
        switch endpoint {
        case .origin:
            router.selectRouteOrigin(place)
        case .destination:
            guard let place else { return }
            router.selectRouteDestination(place)
        }
    }

    private func updateResults() async {
        let current = trimmedQuery
        guard !current.isEmpty else {
            results = []
            isSearching = false
            return
        }

        // Clear stale results immediately so a previous query is never shown
        // as if it matched the current text. The short debounce keeps the
        // search services from being hit for every keystroke.
        results = []
        isSearching = true
        try? await Task.sleep(for: .milliseconds(180))
        guard !Task.isCancelled else { return }

        async let stopMatches = gtfsService.searchStops(query: current)
        async let placeMatches = placeSearchService.searchPlaces(
            query: current,
            near: currentLocation?.location
        )
        let stops = await stopMatches
        guard !Task.isCancelled else { return }
        results = mergedResults(stops: stops, places: [])

        let places = await placeMatches
        guard !Task.isCancelled else { return }
        results = mergedResults(stops: stops, places: places)
        isSearching = false
    }

    private func mergedResults(stops: [Stop], places: [RoutePlace]) -> [RoutePlace] {
        var seenIDs = Set<String>()
        let stopResults =
            stops
            .deduplicatedByExactName()
            .prefix(30)
            .map { RoutePlace(stop: $0, source: .search) }
        let placeResults = Array(places.prefix(10))
        return (stopResults + placeResults)
            .filter { seenIDs.insert($0.id).inserted }
            .prefix(40)
            .map { $0 }
    }
}

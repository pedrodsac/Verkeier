import SwiftUI

extension EnvironmentValues {
    /// The room `SearchScreen`'s lists leave for the search bar above them.
    @Entry var searchListTopMargin: CGFloat = 75
}

/// Stops and places matching the search, or nearby and recent stops before the rider types.
struct SearchScreen: View {
    @Environment(SearchModel.self) private var search
    @Environment(MapModel.self) private var map
    @Environment(SheetRouter.self) private var router
    @Environment(\.gtfsService) private var gtfsService
    @Environment(\.placeSearchService) private var placeSearchService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.searchListTopMargin) private var searchListTopMargin

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if search.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                SearchSuggestions(
                    nearbyStops: map.distinctNearbyStops,
                    recentStops: search.distinctRecentStops,
                    isLoadingNearbyStops: map.isLoadingNearbyStops
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if search.searchResults.isEmpty, search.placeResults.isEmpty {
                ContentUnavailableView(
                    "No matches",
                    systemImage: "magnifyingglass",
                    description: Text("Try another stop, address, or place name.")
                )
                .transition(.opacity)
            } else {
                resultsList
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(
            Animation.respectingReduceMotion(.snappy(duration: 0.24), reduceMotion),
            value: search.searchQuery.isEmpty
        )
        .animation(
            Animation.respectingReduceMotion(.snappy(duration: 0.24), reduceMotion),
            value: search.searchResults.count + search.placeResults.count
        )
        .onAppear {
            Task { await search.search(using: gtfsService, places: placeSearchService) }
        }
    }

    private var resultsList: some View {
        nativeStopList {
            if !search.searchResults.isEmpty {
                Section("Stops") {
                    ForEach(search.searchResults) { stop in
                        NavigationLink(value: SheetRoute.stopDetail(stop)) {
                            StopRow(stop: stop)
                        }
                    }
                }
            }

            if !search.placeResults.isEmpty {
                Section("Places & Addresses") {
                    ForEach(search.placeResults) { place in
                        placeButton(place)
                    }
                }
            }
        }
    }

    /// Places have no departures, so they open the planner instead.
    private func placeButton(_ place: RoutePlace) -> some View {
        Button {
            router.planRoute(to: place)
        } label: {
            HStack {
                RoutePlaceRow(place: place)
                Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Plans a route here")
    }

    private func nativeStopList<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        List {
            content()
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, searchListTopMargin, for: .scrollContent)
    }
}

/// Nearby stops, then recent ones.
private struct SearchSuggestions: View {
    let nearbyStops: [Stop]
    let recentStops: [Stop]
    let isLoadingNearbyStops: Bool

    @Environment(\.searchListTopMargin) private var searchListTopMargin

    var body: some View {
        if nearbyStops.isEmpty, recentStops.isEmpty {
            if isLoadingNearbyStops {
                ProgressView("Finding nearby stops")
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ContentUnavailableView(
                    "Verkéier",
                    systemImage: "tram",
                    description: Text("Start typing to search places and addresses.")
                )
            }
        } else {
            List {
                if !nearbyStops.isEmpty {
                    Section("Nearby") {
                        // Fewer when there are recents, so they stay in reach.
                        rows(nearbyStops.prefix(recentStops.isEmpty ? 6 : 4))
                    }
                }

                if !recentStops.isEmpty {
                    Section("Recent Stops") {
                        rows(recentStops.prefix(8))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.top, searchListTopMargin, for: .scrollContent)
        }
    }

    private func rows(_ stops: ArraySlice<Stop>) -> some View {
        ForEach(stops) { stop in
            NavigationLink(value: SheetRoute.stopDetail(stop)) {
                StopRow(stop: stop)
            }
        }
    }
}

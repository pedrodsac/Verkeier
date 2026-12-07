import SwiftUI

/// Stop search results, or nearby and recent stops before the rider types.
struct SearchScreen: View {
    @Environment(SearchModel.self) private var search
    @Environment(MapModel.self) private var map
    @Environment(\.gtfsService) private var gtfsService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if search.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                SearchSuggestions(
                    nearbyStops: map.distinctNearbyStops,
                    recentStops: search.distinctRecentStops,
                    isLoadingNearbyStops: map.isLoadingNearbyStops
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if search.searchResults.isEmpty {
                ContentUnavailableView(
                    "No matches",
                    systemImage: "magnifyingglass",
                    description: Text("Try another stop name.")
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
            value: search.searchResults.count
        )
        .onAppear {
            Task { await search.searchStops(using: gtfsService) }
        }
    }

    private var resultsList: some View {
        nativeStopList {
            Section {
                ForEach(search.searchResults) { stop in
                    NavigationLink(value: SheetRoute.stopDetail(stop)) {
                        StopRow(stop: stop)
                    }
                }
            }
        }
    }

    private func nativeStopList<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        List {
            content()
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 75, for: .scrollContent)
    }
}

/// Nearby stops, then recent ones.
private struct SearchSuggestions: View {
    let nearbyStops: [Stop]
    let recentStops: [Stop]
    let isLoadingNearbyStops: Bool

    var body: some View {
        if nearbyStops.isEmpty, recentStops.isEmpty {
            if isLoadingNearbyStops {
                ProgressView("Finding nearby stops")
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ContentUnavailableView(
                    "Search stops",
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
            .contentMargins(.top, 75, for: .scrollContent)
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

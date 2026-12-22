import SwiftData
import SwiftUI

/// The Home tab: disruptions, special events, the commute suggestion, then
/// favourite, nearby and recent stops.
struct HomeScreen: View {
    @Environment(MapModel.self) private var map
    @Environment(SearchModel.self) private var search
    @Environment(AlertsModel.self) private var alerts
    @Environment(RoutePlannerModel.self) private var routePlanner
    @Environment(FavouritesModel.self) private var favourites
    @Environment(SheetRouter.self) private var router
    @Environment(\.liveTransitService) private var liveTransitService
    @Environment(\.gtfsService) private var gtfsService
    @Environment(\.modelContext) private var modelContext
    @Query(sort: PersistedFavouriteStop.displayOrder) private var favouriteStops: [PersistedFavouriteStop]

    @State private var editingFavourite: PersistedFavouriteStop?
    @State private var showsFavouritesManager = false
    @State private var changingStop: FavouriteStopChangeRequest?
    @State private var lastEditedFavouriteID: String?
    @AccessibilityFocusState private var focusedFavouriteID: String?

    var body: some View {
        let specialEvents = SpecialEventCatalog.activeEvents()
        let recentStops = search.distinctRecentStops

        List {
            if alerts.activeAlertCount > 0 || !specialEvents.isEmpty || routePlanner.suggestedCommutePreset != nil {
                dashboardCards(specialEvents: specialEvents)
            }

            if !favouriteStops.isEmpty {
                favouritesSection
            }

            nearbySection

            if !recentStops.isEmpty {
                recentsSection(recentStops)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(16)
        .scrollIndicators(.hidden)
        .sheet(item: $editingFavourite, onDismiss: restoreEditedFavouriteFocus) { favourite in
            FavouriteEditorSheet(
                stop: favourite.stop,
                initialLabel: favourite.displayLabel,
                initialColorHex: favourite.colorHex,
                initialIconName: favourite.iconName
            ) { label, colorHex, iconName in
                favourites.updateAppearance(
                    stopID: favourite.stopId,
                    label: label,
                    colorHex: colorHex,
                    iconName: iconName,
                    in: modelContext
                )
            }
        }
        .sheet(isPresented: $showsFavouritesManager) {
            FavouritesManagerSheet()
                .featureModels(router.models)
                .environment(router)
                .environment(router.locationService)
        }
        .sheet(item: $changingStop) { request in
            NavigationStack {
                FavouriteStopPickerScreen(favouriteStopID: request.id)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { changingStop = nil }
                        }
                    }
            }
            .featureModels(router.models)
            .environment(router)
            .environment(router.locationService)
        }
    }
}

/// A favourite's row values, read when Home renders.
private struct FavouriteRowItem {
    let favourite: PersistedFavouriteStop
    let stop: Stop
    let displayLabel: String?
    let colorHex: String?
    let iconName: String?

    init(_ favourite: PersistedFavouriteStop) {
        self.favourite = favourite
        stop = favourite.stop
        displayLabel = favourite.displayLabel
        colorHex = favourite.colorHex
        iconName = favourite.iconName
    }
}

/// Identifies the favourite whose stop is being changed, by its current stop ID.
private struct FavouriteStopChangeRequest: Identifiable {
    let id: String
}

// MARK: - Sections

private extension HomeScreen {
    @ViewBuilder
    func dashboardCards(specialEvents: [SpecialEvent]) -> some View {
        if alerts.activeAlertCount > 0 {
            Section {
                AlertsSummaryRow(alertCount: alerts.activeAlertCount)
            }
            .listRowBackground(Color.orange.opacity(0.12))
        }

        Section {
            ForEach(specialEvents) { event in
                // TODO: Open the event's stop. The lookup was lost in a581393, so this does nothing yet.
                SpecialEventRow(event: event) {}
            }

            if let preset = routePlanner.suggestedCommutePreset {
                CommuteSuggestionRow(preset: preset)
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .listRowSeparator(.hidden)
    }

    var favouritesSection: some View {
        Section {
            // Snapshot each favourite here so an edit, such as a changed stop,
            // re-renders the paged rows instead of leaving their stale copies.
            pagedListSection(favouriteStops.map { FavouriteRowItem($0) }, favorite: true) { item in
                favouriteRow(item)
            }
        } header: {
            HStack {
                Text("Favourites")
                Spacer()
                Button("Edit") { showsFavouritesManager = true }
                    .font(.subheadline)
                    .textCase(nil)
                    .accessibilityLabel("Edit favourites")
            }
            .safeAreaPadding(.horizontal, 16)
        }
        .listSectionMarginsIfAvailable(.horizontal, 0)
    }

    var nearbySection: some View {
        Section {
            let nearbyStops = map.distinctNearbyStops
            if map.isLoadingNearbyStops, nearbyStops.isEmpty {
                DepartureLoadingCard(title: "Finding nearby stops")
            } else if let errorMessage = map.nearbyStopsErrorMessage {
                pagedListSection([0], isStatus: true) { _ in
                    StatusRow(
                        title: "Nearby stops unavailable",
                        message: errorMessage,
                        systemImage: "location.slash"
                    )
                }
            } else if nearbyStops.isEmpty {
                pagedListSection([0], isStatus: true) { _ in
                    StatusRow(
                        title: "No nearby stops",
                        message: "Use search to find and save a stop.",
                        systemImage: "mappin.slash"
                    )
                }
            } else {
                pagedListSection(Array(nearbyStops.prefix(6))) { stop in
                    stopNavigationRow(stop, routes: map.nearbyStopRoutes[stop.id] ?? [])
                }
            }
        } header: {
            Text("Nearby")
                .safeAreaPadding(.horizontal, 16)
        }
        .listSectionMarginsIfAvailable(.horizontal, 0)
        .listRowSeparator(.hidden)
    }

    func recentsSection(_ recentStops: [Stop]) -> some View {
        carouselSection("Recents") {
            pagedListSection(recentStops) { stop in
                stopNavigationRow(stop)
            }
        }
    }

    func carouselSection<Content: View>(
        _ title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Section {
            content()
        } header: {
            Text(title)
                .safeAreaPadding(.horizontal, 16)
        }
        .listSectionMarginsIfAvailable(.horizontal, 0)
    }

    func pagedListSection<Item, Row: View>(
        _ items: [Item],
        favorite: Bool = false,
        isStatus: Bool = false,
        @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        PagedListSection(items: items, row: row, favorite: favorite, isStatus: isStatus)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

// MARK: - Rows

private extension HomeScreen {
    func stopNavigationRow(_ stop: Stop, routes: [TransitRoute] = []) -> some View {
        NavigationLink(value: SheetRoute.stopDetail(stop)) {
            StopRow(stop: stop, routes: routes)
        }
    }

    func favouriteRow(_ item: FavouriteRowItem) -> some View {
        let favourite = item.favourite
        let stop = item.stop
        return Button {
            openStop(stop)
        } label: {
            StopRow(
                stop: stop,
                markerColor: item.colorHex.map { Color(hex: $0) } ?? stop.modes.primaryMode.tint,
                title: item.displayLabel ?? stop.displayName,
                subtitle: stop.modes.contains(.train) ? stop.displaySubtitle : stop.fullName,
                iconName: item.iconName
            )
        }
        .foregroundStyle(.primary)
        .accessibilityFocused($focusedFavouriteID, equals: stop.id)
        .accessibilityHint("Opens departures for this stop")
        .accessibilityAction(named: "Plan to \(stop.displayName)") {
            router.planRoute(to: stop)
        }
        .accessibilityAction(named: "Plan from \(stop.displayName)") {
            router.planRoute(from: stop)
        }
        .accessibilityAction(named: "Change stop") {
            changingStop = FavouriteStopChangeRequest(id: stop.id)
        }
        .contextMenu {
            favouriteContextMenu(for: favourite, stop: stop)
        }
    }

    @ViewBuilder
    func favouriteContextMenu(for favourite: PersistedFavouriteStop, stop: Stop) -> some View {
        Button {
            openStop(stop)
        } label: {
            Label("Open departures", systemImage: "clock")
        }
        Button {
            router.planRoute(to: stop)
        } label: {
            Label("Plan to this stop", systemImage: "arrow.right.circle")
        }
        Button {
            router.planRoute(from: stop)
        } label: {
            Label("Plan from this stop", systemImage: "arrow.left.circle")
        }
        Button {
            Task {
                await favourites.refreshFavouriteDeparture(
                    stop: stop,
                    using: liveTransitService,
                    gtfsService: gtfsService
                )
            }
        } label: {
            Label("Refresh departures", systemImage: "arrow.clockwise")
        }
        Button {
            lastEditedFavouriteID = favourite.stopId
            editingFavourite = favourite
        } label: {
            Label("Customize favourite", systemImage: "paintpalette")
        }
        Button {
            changingStop = FavouriteStopChangeRequest(id: favourite.stopId)
        } label: {
            Label("Change stop", systemImage: "arrow.triangle.swap")
        }
        Button {
            showsFavouritesManager = true
        } label: {
            Label("Reorder favourites", systemImage: "arrow.up.arrow.down")
        }
        Divider()
        Button(role: .destructive) {
            favourites.remove(stopID: stop.id, in: modelContext)
        } label: {
            Label("Remove favourite", systemImage: "star.slash")
        }
    }
}

// MARK: - Helpers

private extension HomeScreen {
    func openStop(_ stop: Stop) {
        router.show([.stopDetail(stop)], detent: .medium)
    }

    func restoreEditedFavouriteFocus() {
        guard let lastEditedFavouriteID else { return }
        Task { @MainActor in
            focusedFavouriteID = lastEditedFavouriteID
            self.lastEditedFavouriteID = nil
        }
    }
}

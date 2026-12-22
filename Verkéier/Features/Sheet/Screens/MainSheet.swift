import SwiftUI

struct MainSheet: View {
    private let minimumSearchBarContentTopPadding: CGFloat = 80
    private let searchBarContentSpacing: CGFloat = 4

    @Environment(AppPreferences.self) private var preferences
    @Environment(SheetRouter.self) private var router
    @Environment(SearchModel.self) private var search
    @Environment(\.gtfsService) private var gtfsService
    @Environment(\.placeSearchService) private var placeSearchService

    @State private var isSearchActive = false
    @State private var focusSearch = false
    @State private var searchBarHeight: CGFloat = 0

    var body: some View {
        tabView
            // A sheet has its own presentation host. Keep its preferred scheme
            // connected to the shared preference so changing the theme while
            // the sheet is open updates the sheet as well as the map window.
            .preferredColorScheme(preferences.appearance.colorScheme)
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarBackground(tabBarBackground, for: .tabBar)
            .onChange(of: router.homePath) { oldPath, newPath in
                isSearchActive = newPath.last == .search
                focusSearch = newPath.last == .search
                router.pathDidChange(from: oldPath, to: newPath)
            }
            .onChange(of: router.planPath) { oldPath, newPath in
                router.pathDidChange(from: oldPath, to: newPath)
            }
            .onChange(of: search.searchQuery) {
                search.queryDidChange(using: gtfsService, places: placeSearchService)
            }
            .onAppear {
                isSearchActive = isSearchRoute
                focusSearch = isSearchRoute
            }
            .task {
                await search.searchTypedQueries(using: gtfsService, places: placeSearchService)
            }
    }

    private var tabView: some View {
        TabView(selection: Bindable(router).selectedTab) {
            homeTab
                .tabItem { Label("Home", systemImage: "train.side.front.car") }
                .tag(SheetTab.home)

            planTab
                .tabItem { Label("Plan", systemImage: "arrow.triangle.turn.up.right.diamond") }
                .tag(SheetTab.plan)

            settingsTab
                .tabItem { Label("Settings", systemImage: "gear") }
                .tag(SheetTab.settings)
        }
        .tabBarNeverMinimizes()
    }

    private var homeTab: some View {
        NavigationStack(path: Bindable(router).homePath) {
            homeRoot
                .navigationDestination(for: SheetRoute.self) { route in
                    SheetDestinations(route: route)
                }
        }
        .environment(\.searchListTopMargin, searchBarContentTopPadding - 5)
        .toolbar(navigationBarVisibility, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            if shouldShowSearchBar {
                StopSearchBar(
                    text: Bindable(search).searchQuery,
                    isActive: $isSearchActive,
                    focusRequested: $focusSearch,
                    onActivate: activateSearch,
                    onCancel: cancelSearch
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { searchBarHeight = $0 }
            }
        }
    }

    /// Keeps the first row below the search bar, which grows with the text size.
    private var searchBarContentTopPadding: CGFloat {
        max(minimumSearchBarContentTopPadding, searchBarHeight + searchBarContentSpacing)
    }

    /// Search results while searching, the dashboard otherwise.
    @ViewBuilder
    private var homeRoot: some View {
        if isSearchActive {
            SearchScreen()
        } else {
            HomeScreen()
                .contentMargins(.top, shouldShowSearchBar ? searchBarContentTopPadding : 0, for: .scrollContent)
        }
    }

    private var planTab: some View {
        NavigationStack(path: Bindable(router).planPath) {
            RoutePlannerScreen()
                .navigationDestination(for: SheetRoute.self) { route in
                    SheetDestinations(route: route)
                }
        }
    }

    private var settingsTab: some View {
        NavigationStack {
            SettingsScreen()
                .navigationTitle("Settings")
                .toolbarTitleDisplayMode(.inline)
        }
    }

    private var tabBarBackground: AnyShapeStyle {
        return AnyShapeStyle(.regularMaterial)
    }

    private var isSearchRoute: Bool {
        router.homePath.last == .search
    }

    private var shouldShowSearchBar: Bool {
        router.selectedTab == .home && (router.homePath.isEmpty || isSearchRoute)
    }

    private var navigationBarVisibility: Visibility {
        if shouldShowSearchBar {
            .hidden
        } else {
            .visible
        }
    }

    private func cancelSearch() {
        search.searchQuery = ""
        isSearchActive = false
        focusSearch = false
        router.showHome()
    }

    private func activateSearch() {
        guard router.detent != .expanded else { return }
        router.expand()
    }
}

import SwiftUI

struct MainSheet: View {
    private let searchBarContentTopPadding: CGFloat = 80

    @Environment(AppPreferences.self) private var preferences
    @Environment(SheetRouter.self) private var router
    @Environment(SearchModel.self) private var search
    @Environment(\.gtfsService) private var gtfsService
    @Environment(\.placeSearchService) private var placeSearchService

    @State private var isSearchActive = false
    @State private var focusSearch = false

    /// Whether the sheet only peeks out below the expanded active route.
    private let isPeeking: Bool

    init(isPeeking: Bool = false) {
        self.isPeeking = isPeeking
    }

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
                .toolbar(tabBarVisibility, for: .tabBar)
                .tabItem { Label("Home", systemImage: "train.side.front.car") }
                .tag(SheetTab.home)

            planTab
                .toolbar(tabBarVisibility, for: .tabBar)
                .tabItem { Label("Plan", systemImage: "arrow.triangle.turn.up.right.diamond") }
                .tag(SheetTab.plan)

            settingsTab
                .toolbar(tabBarVisibility, for: .tabBar)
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
            }
        }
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

    /// The tab bar would cover the peeking sheet's top row, so it hides until
    /// the sheet grows again.
    private var tabBarVisibility: Visibility {
        isPeeking ? .hidden : .visible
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

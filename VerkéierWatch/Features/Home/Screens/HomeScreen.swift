import SwiftUI

/// The watch's only list: the started route, favourites, and nearby stops.
/// Search, alerts and settings stay on iPhone; routes to favourites can start
/// here, and iPhone plans them.
struct HomeScreen: View {
    @Environment(HomeModel.self) private var model
    @Environment(WatchLocationService.self) private var location
    @Environment(\.watchDepartureService) private var service
    @Environment(\.watchPhoneLink) private var phoneLink
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [HomeDestination] = []

    var body: some View {
        NavigationStack(path: $path) {
            TimelineView(.periodic(from: .timelineAnchor, by: Date.countdownInterval)) { context in
                list(at: context.date)
            }
            .navigationTitle("Verkéier")
            .navigationDestination(for: HomeDestination.self) { destination in
                switch destination {
                case .route:
                    if let route = model.route {
                        RouteScreen(route: route)
                    } else {
                        ContentUnavailableView("Route ended", systemImage: "flag.checkered")
                    }
                case .stop(let stop): StopBoardScreen(stop: stop, board: model.boards[stop.id])
                }
            }
        }
        .sheet(isPresented: tripIsShown) {
            TripStartView()
        }
        .onChange(of: model.startedTrips) {
            // A route started from the watch: open it in place of the stop.
            path = [.route]
        }
        .onOpenURL { url in
            // A tapped complication opens its stop's board.
            guard let id = WatchComplicationLink.stopID(from: url),
                let stop = model.favourites.first(where: { $0.id == id })
            else { return }
            path = [.stop(stop)]
        }
        .task { await followPhone() }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            async let favourites: Void = model.refreshFavourites(using: service)
            async let nearby: Void = model.loadNearby(using: service, location: location)
            _ = await (favourites, nearby)
        }
        .task(id: model.favourites.map(\.id)) {
            await model.refreshFavourites(using: service)
        }
    }

    private var tripIsShown: Binding<Bool> {
        Binding(
            get: { model.trip != .idle },
            set: { shown in if !shown { model.dismissTrip() } }
        )
    }

    private func list(at now: Date) -> some View {
        List {
            if let route = model.currentRoute(at: now) {
                Section {
                    NavigationLink(value: HomeDestination.route) {
                        RouteSummaryCard(route: route, now: now)
                    }
                    .listItemTint(.green)
                }
            }

            Section("Favourites") {
                if model.favourites.isEmpty {
                    Text(
                        model.hasReceivedPhoneData
                            ? "Add favourite stops in Verkéier on iPhone."
                            : "Open Verkéier on iPhone to bring over your favourites."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(model.favourites) { stop in
                        NavigationLink(value: HomeDestination.stop(stop)) {
                            StopListRow(stop: stop)
                        }
                    }
                }
            }

            Section("Nearby") {
                nearbyRows
            }
        }
    }

    @ViewBuilder
    private var nearbyRows: some View {
        switch model.nearby {
        case .idle, .loading:
            HStack(spacing: 6) {
                ProgressView().frame(width: 20)
                Text("Finding stops").foregroundStyle(.secondary)
            }
            .font(.footnote)
            .listRowBackground(Color.clear)
        case .locationDenied:
            Label("Allow location in Settings to see stops near you.", systemImage: "location.slash")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .listRowBackground(Color.clear)
        case .failed(let message):
            Button {
                Task { await model.loadNearby(using: service, location: location) }
            } label: {
                Label {
                    VStack(alignment: .leading) {
                        Text(message)
                        Text("Tap to try again").foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
                .font(.footnote)
            }
        case .loaded(let stops) where stops.isEmpty:
            Text("No stops within walking distance.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .listRowBackground(Color.clear)
        case .loaded(let stops):
            ForEach(stops) { stop in
                NavigationLink(value: HomeDestination.stop(stop)) {
                    StopListRow(stop: stop)
                }
            }
        }
    }

    private func followPhone() async {
        if let latest = phoneLink.latest { model.apply(latest) }
        for await payload in phoneLink.updates() {
            model.apply(payload)
        }
    }
}

enum HomeDestination: Hashable {
    case route
    case stop(WatchStop)
}

#Preview("With a route") {
    HomeScreen()
        .watchPreviewEnvironment(payload: WatchPreviewData.payload(), route: WatchPreviewData.route(startingIn: -2))
}

#Preview("First launch") {
    HomeScreen()
        .watchPreviewEnvironment(payload: nil)
}

import SwiftUI

/// A stop's live departures, refreshed every 30 seconds while shown.
struct StopBoardScreen: View {
    @Environment(\.watchDepartureService) private var service
    @Environment(\.watchPhoneLink) private var phoneLink
    @Environment(HomeModel.self) private var home
    @Environment(WatchLocationService.self) private var location
    @State private var model: StopBoardModel

    init(stop: WatchStop, board: SharedDepartureBoard? = nil) {
        _model = State(initialValue: StopBoardModel(stop: stop, board: board))
    }

    var body: some View {
        TimelineView(.periodic(from: .timelineAnchor, by: Date.countdownInterval)) { context in
            content(at: context.date)
        }
        .navigationTitle(model.stop.displayName)
        .toolbar {
            if home.isFavourite(model.stop) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill") {
                        Task { await home.startTrip(to: model.stop, link: phoneLink, location: location) }
                    }
                    .disabled(home.trip.isBusy)
                }
            }
        }
        .task { await model.keepCurrent(using: service) }
    }

    @ViewBuilder
    private func content(at now: Date) -> some View {
        let departures = model.departures(at: now)
        switch model.state {
        case .loading where departures.isEmpty:
            ProgressView("Loading")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message) where departures.isEmpty:
            ContentUnavailableView {
                Label("No departures", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await model.refresh(using: service) } }
            }
        default:
            if departures.isEmpty {
                ContentUnavailableView(
                    "No departures",
                    systemImage: "moon.zzz",
                    description: Text("Nothing leaves here in the next two hours.")
                )
            } else {
                List {
                    ForEach(departures) {
                        DepartureRow(departure: $0, now: now, stopLocality: model.stop.localityName)
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        StopBoardScreen(stop: WatchPreviewData.favourites[0], board: WatchPreviewData.board())
    }
    .environment(\.watchDepartureService, FixtureWatchDepartureService())
    .watchPreviewEnvironment(payload: WatchPreviewData.payload(withRoute: false))
}

import SwiftUI

@main
struct VerkéierWatchApp: App {
    @State private var home: HomeModel
    @State private var location = WatchLocationService()
    private let departureService: any WatchDepartureService
    private let phoneLink: any WatchPhoneLink

    init() {
        let connectivity = ConnectivityWatchPhoneLink.shared
        connectivity.activate()
        var phoneLink: any WatchPhoneLink = connectivity
        let home = HomeModel(payload: connectivity.latest)
        var departureService: any WatchDepartureService =
            RelayWatchDepartureService.configured() ?? UnavailableWatchDepartureService()
        #if DEBUG && targetEnvironment(simulator)
        // Simulator only: shows fixture data with a route under way, for UI checks.
        if ProcessInfo.processInfo.arguments.contains("-WatchDemo") {
            let payload = WatchPreviewData.payload()
            home.apply(payload)
            if !ProcessInfo.processInfo.arguments.contains("-NoRoute") {
                home.show(startedRoute: WatchPreviewData.route(startingIn: -2))
            }
            departureService = FixtureWatchDepartureService()
            phoneLink = PreviewWatchPhoneLink(payload)
        }
        #endif
        self.phoneLink = phoneLink
        _home = State(initialValue: home)
        self.departureService = departureService
    }

    var body: some Scene {
        WindowGroup {
            HomeScreen()
                .environment(home)
                .environment(location)
                .environment(\.watchDepartureService, departureService)
                .environment(\.watchPhoneLink, phoneLink)
        }
    }
}

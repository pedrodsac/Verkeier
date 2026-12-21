import SwiftUI

extension EnvironmentValues {
    @Entry var watchDepartureService: any WatchDepartureService = UnavailableWatchDepartureService()
    @Entry var watchPhoneLink: any WatchPhoneLink = PreviewWatchPhoneLink(nil)
}

extension View {
    /// Models and fixture services for previews.
    func watchPreviewEnvironment(payload: WatchSyncPayload?, route: WatchRoute? = nil) -> some View {
        environment(HomeModel(payload: payload, route: route))
            .environment(WatchLocationService())
            .environment(\.watchDepartureService, FixtureWatchDepartureService())
            .environment(\.watchPhoneLink, PreviewWatchPhoneLink(payload))
    }
}

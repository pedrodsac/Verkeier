import SwiftUI

extension EnvironmentValues {
    @Entry var watchDepartureService: any WatchDepartureService = UnavailableWatchDepartureService()
    @Entry var watchPhoneLink: any WatchPhoneLink = PreviewWatchPhoneLink(nil)
}

extension View {
    /// Models and fixture services for previews.
    func watchPreviewEnvironment(payload: WatchSyncPayload?) -> some View {
        environment(HomeModel(payload: payload))
            .environment(WatchLocationService())
            .environment(\.watchDepartureService, FixtureWatchDepartureService())
            .environment(\.watchPhoneLink, PreviewWatchPhoneLink(payload))
    }
}

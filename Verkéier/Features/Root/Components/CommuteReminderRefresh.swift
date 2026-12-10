import CoreLocation
import EventKit
import SwiftUI

/// Refreshes the calendar commute reminder whenever the app has a reason to.
///
/// See `docs/CALENDAR_COMMUTE_REMINDERS.md`: on becoming active, on the first
/// location fix, and on calendar changes while the app runs. Going to the
/// background makes sure a background refresh is requested.
private struct CommuteReminderRefreshModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.commuteReminderService) private var commuteReminderService
    @Environment(LocationService.self) private var locationService
    @Environment(AppPreferences.self) private var preferences

    func body(content: Content) -> some View {
        content
            .task(id: scenePhase) {
                switch scenePhase {
                case .active: await refresh(force: false)
                case .background: commuteReminderService.scheduleBackgroundRefresh()
                default: break
                }
            }
            .onChange(of: locationService.currentLocation == nil) { _, hasNoLocation in
                guard !hasNoLocation, scenePhase == .active else { return }
                Task { await refresh(force: true) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
                Task { await refresh(force: true) }
            }
    }

    private func refresh(force: Bool) async {
        await commuteReminderService.refresh(
            origin: locationService.currentLocation,
            filters: preferences.defaultRouteFilters,
            realtimeRefreshPolicy: preferences.realtimeRefreshPolicy,
            force: force
        )
    }
}

extension CommuteReminderService {
    /// The work of the background app refresh task. iOS allows about 30
    /// seconds, so live data that takes longer than 8 is replaced by the
    /// timetable, and the origin is the last one seen in the foreground.
    func refreshInBackground(preferences: AppPreferences) async {
        await refresh(
            origin: nil,
            filters: preferences.defaultRouteFilters,
            realtimeRefreshPolicy: preferences.realtimeRefreshPolicy,
            liveDataTimeout: .seconds(8)
        )
    }
}

extension CommuteReminderService {
    /// The work of a location wake. It has only a few seconds, so live data
    /// gets 5 and places are never looked up.
    func refreshAfterMove(to location: CLLocation, preferences: AppPreferences) async {
        await refresh(
            origin: location,
            filters: preferences.defaultRouteFilters,
            realtimeRefreshPolicy: preferences.realtimeRefreshPolicy,
            liveDataTimeout: .seconds(5),
            allowPlaceLookup: false
        )
    }
}

extension AppPreferences {
    fileprivate var realtimeRefreshPolicy: RouteRealtimeRefreshPolicy {
        offlineMode ? .scheduleOnly : .forceRefresh
    }
}

extension View {
    func commuteReminderRefresh() -> some View {
        modifier(CommuteReminderRefreshModifier())
    }
}

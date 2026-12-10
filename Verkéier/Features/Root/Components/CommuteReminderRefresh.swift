import EventKit
import SwiftUI

/// Refreshes the calendar commute reminder whenever the app has a reason to.
///
/// Phase 1 of `docs/CALENDAR_COMMUTE_REMINDERS.md`: on becoming active, on the
/// first location fix, and on calendar changes while the app runs.
private struct CommuteReminderRefreshModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.commuteReminderService) private var commuteReminderService
    @Environment(LocationService.self) private var locationService
    @Environment(AppPreferences.self) private var preferences

    func body(content: Content) -> some View {
        content
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await refresh(force: false)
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
            realtimeRefreshPolicy: preferences.offlineMode ? .scheduleOnly : .forceRefresh,
            force: force
        )
    }
}

extension View {
    func commuteReminderRefresh() -> some View {
        modifier(CommuteReminderRefreshModifier())
    }
}

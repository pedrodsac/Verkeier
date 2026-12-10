import SwiftUI
import UIKit

/// Settings for "time to leave" reminders for calendar events.
struct CalendarRemindersScreen: View {
    @Environment(\.commuteReminderService) private var service
    @Environment(LocationService.self) private var locationService
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.openURL) private var openURL
    /// Keeps the switch on while the permission prompts are up.
    @State private var isTurningOn = false

    var body: some View {
        List {
            Section {
                Toggle("Remind me when to leave", isOn: enabledBinding)
                statusRow
            } footer: {
                Text(
                    "For your next event with a place, Verkéier plans a public transport route that arrives in time and tells you when to leave, with live delays. Your calendar stays on this iPhone: only the event's location is used to plan the route."
                )
            }

            if service.settings.isEnabled {
                Section {
                    Picker("Remind Me", selection: binding(\.leadTimeMinutes)) {
                        ForEach(CommuteReminderSettings.leadTimeOptions, id: \.self) { minutes in
                            Text("\(minutes) min before leaving").tag(minutes)
                        }
                    }
                    Picker("Arrive Early", selection: binding(\.arriveEarlyMinutes)) {
                        ForEach(CommuteReminderSettings.arriveEarlyOptions, id: \.self) { minutes in
                            Text(minutes == 0 ? "On time" : "\(minutes) min early").tag(minutes)
                        }
                    }
                    Picker("Events Within", selection: binding(\.lookAheadHours)) {
                        ForEach(CommuteReminderSettings.lookAheadOptions, id: \.self) { hours in
                            Text("\(hours) hours").tag(hours)
                        }
                    }
                } footer: {
                    Text(
                        "Reminders are updated when you open Verkéier and, when iOS allows, in the background, so they show the latest delays."
                    )
                }

                Section {
                    Toggle("Update When You Move", isOn: movingBinding)
                    if service.settings.updatesWhenMoving, locationService.authorizationStatus != .authorizedAlways {
                        settingsRow(
                            "Choose “Always” for Location in Settings so Verkéier can update reminders when you move."
                        )
                    }
                } footer: {
                    Text(
                        "While a reminder is waiting, Verkéier replans from where you are each time you move about 500 m, even when the app is closed. This needs Always location."
                    )
                }

                if !service.calendars.isEmpty {
                    Section("Calendars") {
                        ForEach(service.calendars) { calendar in
                            Toggle(calendar.title, isOn: calendarBinding(calendar.id))
                        }
                    }
                }
            }
        }
        .navigationTitle("Calendar Events")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await service.loadStatus()
            // Works out what is planned; skipped when a refresh just ran.
            await refresh(force: false)
        }
        .onChange(of: locationService.authorizationStatus) {
            service.updateLocationWakes()
            Task { await refresh() }
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        switch service.status {
        case .off:
            EmptyView()
        case .needsCalendarAccess:
            settingsRow("Allow full calendar access in Settings to get reminders.")
        case .needsNotificationAccess:
            settingsRow("Allow notifications in Settings to get reminders.")
        case .needsLocation:
            switch locationService.authorizationStatus {
            case .notDetermined:
                VStack(alignment: .leading, spacing: 8) {
                    Label("Verkéier needs your location to know where you leave from.", systemImage: "location.slash")
                        .foregroundStyle(.secondary)
                    Button("Allow Location Access") { locationService.requestWhenInUseAuthorization() }
                }
            case .authorizedWhenInUse, .authorizedAlways:
                // Allowed, but no position found yet.
                Label("Finding your location to plan from where you are.", systemImage: "location")
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .combine)
            default:
                settingsRow("Allow location access in Settings so Verkéier knows where you leave from.")
            }
        case .noUpcomingEvent:
            Label("No upcoming events with a place you can reach by public transport.", systemImage: "calendar")
                .foregroundStyle(.secondary)
        case .timetableUnavailable:
            Label("Timetable still downloading. Reminders start once it is ready.", systemImage: "arrow.down.circle")
                .foregroundStyle(.secondary)
        case let .noRoute(eventTitle):
            Label(
                "No public transport route arrives in time for \(eventTitle).",
                systemImage: "exclamationmark.triangle"
            )
            .foregroundStyle(.secondary)
        case let .scheduled(eventTitle, leaveBy):
            Label {
                Text("Leave by \(leaveBy, format: .dateTime.hour().minute()) for \(eventTitle)")
            } icon: {
                Image(systemName: "bell.badge")
            }
        }
    }

    private func settingsRow(_ message: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.circle")
                .foregroundStyle(.secondary)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { service.settings.isEnabled || isTurningOn },
            set: { isOn in
                Task {
                    if isOn {
                        isTurningOn = true
                        await service.enable()
                        isTurningOn = false
                        await refresh()
                    } else {
                        service.disable()
                    }
                }
            }
        )
    }

    private var movingBinding: Binding<Bool> {
        Binding(
            get: { service.settings.updatesWhenMoving },
            set: { isOn in
                var settings = service.settings
                settings.updatesWhenMoving = isOn
                apply(settings)
            }
        )
    }

    private func binding(_ keyPath: WritableKeyPath<CommuteReminderSettings, Int>) -> Binding<Int> {
        Binding(
            get: { service.settings[keyPath: keyPath] },
            set: { value in
                var settings = service.settings
                settings[keyPath: keyPath] = value
                apply(settings)
            }
        )
    }

    private func calendarBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !service.settings.excludedCalendarIDs.contains(id) },
            set: { included in
                var settings = service.settings
                if included {
                    settings.excludedCalendarIDs.remove(id)
                } else {
                    settings.excludedCalendarIDs.insert(id)
                }
                apply(settings)
            }
        )
    }

    private func apply(_ settings: CommuteReminderSettings) {
        service.update(settings)
        Task { await refresh() }
    }

    private func refresh(force: Bool = true) async {
        await service.refresh(
            origin: locationService.currentLocation,
            filters: preferences.defaultRouteFilters,
            realtimeRefreshPolicy: preferences.offlineMode ? .scheduleOnly : .forceRefresh,
            force: force
        )
    }
}

#Preview {
    NavigationStack {
        CalendarRemindersScreen()
    }
    .environment(LocationService())
    .environment(AppPreferences())
}

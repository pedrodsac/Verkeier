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
                    Text("Reminders are updated whenever you open Verkéier, so they show the latest delays.")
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
        .task { await service.loadStatus() }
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
            if locationService.authorizationStatus == .notDetermined {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Verkéier needs your location to know where you leave from.", systemImage: "location.slash")
                        .foregroundStyle(.secondary)
                    Button("Allow Location Access") { locationService.requestWhenInUseAuthorization() }
                }
            } else {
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

    private func refresh() async {
        await service.refresh(
            origin: locationService.currentLocation,
            filters: preferences.defaultRouteFilters,
            realtimeRefreshPolicy: preferences.offlineMode ? .scheduleOnly : .forceRefresh,
            force: true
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

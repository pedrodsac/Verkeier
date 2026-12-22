import AppIntents
import SwiftUI

struct SettingsScreen: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        @Bindable var prefs = preferences

        List {
            Section("Appearance") {
                Picker("Theme", selection: $prefs.appearance) {
                    ForEach(AppearancePreference.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Travel") {
                Toggle("Offline schedules", isOn: $prefs.offlineMode)
                Picker("Distance", selection: $prefs.distanceUnit) {
                    ForEach(DistanceUnitPreference.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                Toggle("Avoid tight transfers", isOn: $prefs.avoidTightTransfers)
            }

            Section {
                ForEach(RoutePlannerFilters.selectableModes) { mode in
                    Toggle(
                        isOn: Binding(
                            get: { preferences.includedRouteModes.contains(mode) },
                            set: { included in
                                if included {
                                    preferences.includedRouteModes.insert(mode)
                                } else {
                                    preferences.includedRouteModes.remove(mode)
                                }
                            }
                        )
                    ) {
                        Label {
                            Text(LocalizedStringKey(mode.displayName))
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: mode.symbolName)
                                .foregroundStyle(mode.tint)
                        }
                    }
                }
            } header: {
                Text("Transport in routes")
            } footer: {
                Text("Choose which transport modes route planning can use.")
            }

            Section {
                Toggle(isOn: $prefs.showBusStops) {
                    mapPinLabel("Bus stops", mode: .bus)
                }
                Toggle(isOn: $prefs.showTramStops) {
                    mapPinLabel("Tram stops", mode: .tram)
                }
                Toggle(isOn: $prefs.showTrainStations) {
                    mapPinLabel("Train stations", mode: .train)
                }
                Toggle(isOn: $prefs.showBikeShareStations) {
                    mapPinLabel("Bike share stations", mode: .bicycle)
                }
            } header: {
                Text("Map pins")
            } footer: {
                Text("Choose which stops and stations appear on the map.")
            }

            Section {
                Toggle(isOn: $prefs.showTrainLines) {
                    mapPinLabel("Train lines", mode: .train)
                }
                Toggle(isOn: $prefs.showTramLines) {
                    mapPinLabel("Tram lines", mode: .tram)
                }
            } header: {
                Text("Map lines")
            } footer: {
                Text("Draw the train and tram network on the map, including behind a route, line or trip.")
            }

            Section("Reminders") {
                Picker("Reminder", selection: $prefs.defaultReminderLeadTimeMinutes) {
                    ForEach(AppPreferences.reminderLeadTimeOptions, id: \.self) { minutes in
                        Text("\(minutes) min before").tag(minutes)
                    }
                }
                NavigationLink {
                    CalendarRemindersScreen()
                } label: {
                    Label("Calendar Events", systemImage: "calendar.badge.clock")
                }
            }

            Section {
                NavigationLink {
                    NavigationSettingsScreen()
                } label: {
                    Label {
                        Text(NavigationText.navigation)
                    } icon: {
                        Image(systemName: "arrow.triangle.turn.up.right.diamond")
                    }
                }
            }

            Section {
                NavigationLink {
                    NetworkMapsScreen()
                } label: {
                    Label("Network maps", systemImage: "map")
                }
            }

            Section {
                ShortcutsLink()
                    .shortcutsLinkStyle(.automatic)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            } header: {
                Text("Siri and Shortcuts")
            } footer: {
                Text(
                    "Ask Siri for departures, or add Verkéier to Control Center, the Lock Screen or the Action button."
                )
            }

            Section {
                NavigationLink {
                    AboutScreen()
                } label: {
                    Label("About & Legal", systemImage: "info.circle")
                }
            }

            #if DEBUG || targetEnvironment(simulator)
            Section {
                NavigationLink {
                    NavigationSimulationScreen()
                } label: {
                    Label {
                        Text(verbatim: "Navigation simulator")
                    } icon: {
                        Image(systemName: "play.rectangle")
                    }
                }
                #if DEBUG
                NavigationLink {
                    NavigationTestScreen()
                } label: {
                    Label {
                        Text(verbatim: "Navigation field test")
                    } icon: {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    }
                }
                #endif
            } header: {
                Text(verbatim: "Debug")
            }
            #endif
        }
        .symbolRenderingMode(.hierarchical)
    }

    @ViewBuilder
    private func mapPinLabel(_ title: LocalizedStringKey, mode: TransportMode) -> some View {
        Label {
            Text(title)
                .foregroundStyle(.primary)
        } icon: {
            Image(systemName: mode.symbolName)
                .foregroundStyle(mode.tint)
        }
    }

}

#Preview {
    SettingsScreen()
        .environment(AppPreferences())
}

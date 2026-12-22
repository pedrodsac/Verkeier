import SwiftUI

/// Which moments make a sound, and how the screen behaves.
struct NavigationSettingsScreen: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                alert(.turns, NavigationText.turns, NavigationText.turnsDetail)
                alert(.boarding, NavigationText.boarding, NavigationText.boardingDetail)
                alert(.yourStop, NavigationText.yourStop, NavigationText.yourStopDetail)
                alert(.problems, NavigationText.problems, NavigationText.problemsDetail)
            } header: {
                Text(NavigationText.alerts)
            } footer: {
                Text(NavigationText.alertsFooter)
            }
            Section {
                toggle(
                    $preferences.navigationKeepsScreenOn,
                    NavigationText.keepScreenOn,
                    NavigationText.keepScreenOnDetail
                )
                toggle($preferences.navigationTurnsMap, NavigationText.turnMap, NavigationText.turnMapDetail)
            } header: {
                Text(NavigationText.screen)
            }
        }
        .navigationTitle(Text(NavigationText.navigation))
        .toolbarTitleDisplayMode(.inline)
    }

    private func alert(
        _ kind: NavigationAlert.Kind,
        _ title: LocalizedStringResource,
        _ detail: LocalizedStringResource
    ) -> some View {
        let isOn = Binding {
            preferences.navigationAlerts.contains(kind)
        } set: { isOn in
            if isOn { preferences.navigationAlerts.insert(kind) } else { preferences.navigationAlerts.remove(kind) }
        }
        return toggle(isOn, title, detail)
    }

    private func toggle(
        _ isOn: Binding<Bool>,
        _ title: LocalizedStringResource,
        _ detail: LocalizedStringResource
    ) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
            Text(detail)
        }
    }
}

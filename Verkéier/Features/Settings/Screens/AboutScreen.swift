import SwiftData
import SwiftUI

struct AboutScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(NavigationModel.self) private var navigation
    @Environment(\.navigationGuidance) private var navigationGuidance
    @State private var showDeleteConfirm = false

    private var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        List {
            Section("About") {
                LabeledContent("App", value: "Verkéier")
                LabeledContent("Version", value: versionText)
            }

            Section("Data sources") {
                LabeledContent("Schedules", value: "ATP · data.public.lu")
                LabeledContent("Live departures", value: "mobiliteit.lu")
                LabeledContent("Service alerts", value: "Ville de Luxembourg · AVL")
                LabeledContent("Bike share", value: "vel'OH! · JCDecaux")
                LabeledContent("Maps", value: "Apple Maps")
                Link(destination: URL(string: "https://www.openstreetmap.org/copyright")!) {
                    HStack {
                        Text("Walking routes")
                        Spacer()
                        Text("© OpenStreetMap contributors · ODbL")
                            .foregroundStyle(.secondary)
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .foregroundStyle(.primary)
            }

            Section("Privacy") {
                Text("Location is used on device. Saved places and trips stay on this device. No account or ads.")
                    .foregroundStyle(.secondary)
                NavigationLink {
                    OpenSourceScreen()
                } label: {
                    Text("Open-source libraries")
                }
            }

            Section("Legal") {
                Text("Verkéier is independent and not affiliated with Luxembourg public transport operators.")
                    .foregroundStyle(.secondary)
                Text("Information may be incomplete or delayed.")
                    .foregroundStyle(.secondary)
            }

            Section("Your data") {
                Button("Delete local data", role: .destructive) {
                    showDeleteConfirm = true
                }
                .confirmationDialog(
                    "Delete local data?",
                    isPresented: $showDeleteConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Delete everything", role: .destructive) {
                        deleteAllLocalData()
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Removes favourites, recent stops, trips, and commute presets from this device.")
                }
            }
        }
        .navigationTitle("About & Legal")
        .toolbarTitleDisplayMode(.inline)
    }

    private func deleteAllLocalData() {
        try? modelContext.delete(model: PersistedFavouriteStop.self)
        try? modelContext.save()
        RoutePlannerStore.shared.clearAll()
        SharedTransitDataStore.saveTrackedReminder(nil)
        KnownStopStore.shared.clearAll()
        FavouriteStopMirror.clearAll()
        IntentDonations.deleteAll()
        navigation.end(using: navigationGuidance)
        NavigationTripStore.standard.clear()
    }
}

#Preview {
    NavigationStack {
        AboutScreen()
    }
}

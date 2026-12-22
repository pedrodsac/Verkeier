#if DEBUG || targetEnvironment(simulator)
import SwiftUI

/// Every situation of an active route, to watch in the real navigation screens.
struct NavigationSimulationScreen: View {
    @Environment(\.navigationSimulator) private var simulator
    @Environment(\.navigationGuidance) private var guidance
    @Environment(NavigationModel.self) private var navigation
    /// The scenario without location begins with the question for it.
    @State private var askingFor: SimulationScenario?

    /// A trip of the rider's own is never interrupted.
    private var isBlocked: Bool { simulator == nil || (navigation.isActive && simulator?.playing == nil) }

    var body: some View {
        List {
            Section {
                Button {
                    simulator?.playAll()
                } label: {
                    Label {
                        Text(verbatim: "Play all")
                    } icon: {
                        Image(systemName: "play.fill")
                    }
                    .font(.headline)
                }
                .accessibilityIdentifier("simulation-play-all")
            } footer: {
                Text(
                    verbatim: isBlocked
                        ? "End your trip first."
                        : "Made-up trips on real streets. Your location, times and vehicles are simulated, and your saved trip stays as it is."
                )
            }
            ForEach(SimulationScenario.Group.allCases, id: \.self) { group in
                Section {
                    ForEach(SimulationScenario.all.filter { $0.group == group }) { row($0) }
                } header: {
                    Text(verbatim: group.rawValue)
                }
            }
        }
        .disabled(isBlocked)
        .navigationTitle(Text(verbatim: "Navigation simulator"))
        .toolbarTitleDisplayMode(.inline)
        .sheet(item: $askingFor) { scenario in
            NavigationLocationScreen(access: .denied) { _ in
                askingFor = nil
                simulator?.play(scenario)
            }
            .environment(\.navigationGuidance, guidance)
        }
    }

    private func row(_ scenario: SimulationScenario) -> some View {
        Button {
            if scenario.usesLocation { simulator?.play(scenario) } else { askingFor = scenario }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: scenario.title)
                    .foregroundStyle(.primary)
                Text(verbatim: scenario.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("simulation-\(scenario.id)")
    }
}

#Preview {
    NavigationStack { NavigationSimulationScreen() }
        .previewEnvironment()
}
#endif

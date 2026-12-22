import SwiftUI

/// Starts guiding along a route, asking for the location first when needed.
struct NavigationStartButton: View {
    let option: RouteOption

    @Environment(NavigationModel.self) private var model
    @Environment(RoutePlannerModel.self) private var planner
    @Environment(\.navigationGuidance) private var guidance
    @State private var missingAccess: MissingAccess?

    /// What keeps the trip from following the rider.
    private struct MissingAccess: Identifiable {
        let access: NavigationLocationAccess
        var id: NavigationLocationAccess { access }
    }

    var body: some View {
        Button(action: tap) { Text(NavigationText.start).fontWeight(.semibold) }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("navigation-start")
            .sheet(item: $missingAccess) { missing in
                NavigationLocationScreen(access: missing.access) { usesLocation in
                    missingAccess = nil
                    start(usesLocation: usesLocation)
                }
                .environment(\.navigationGuidance, guidance)
            }
    }

    private func tap() {
        Task {
            // The system asks once. After that only the rider can change it.
            let access = guidance.access == .notAsked ? await guidance.requestAccess() : guidance.access
            if access == .full { start(usesLocation: true) } else { missingAccess = .init(access: access) }
        }
    }

    private func start(usesLocation: Bool) {
        let place = planner.routeDestination.flatMap { $0.source == .currentLocation ? nil : $0.title }
        model.start(option.namingDestination(place), usesLocation: usesLocation, using: guidance)
    }
}

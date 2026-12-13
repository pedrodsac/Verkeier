import CoreSpotlight
import SwiftUI

/// Root of the app: shows the map, or the blocking preparation screen while the
/// first timetable downloads or stored transfer walks are built after an update.
struct RootScreen: View {
    let model: RootModel

    @Environment(\.routingOptimisationService) private var optimisationService
    @Environment(\.gtfsService) private var gtfsService

    var body: some View {
        // The container keeps one identity, so swapping the content never restarts the task.
        Group {
            switch model.presentation() {
            case .map:
                MapScreen()
                    .environment(model)
            case .timetableDownload(let progress):
                RoutePreparationScreen(state: .downloadingTimetable(progress)).handlingLinks(model)
            case .timetableFailure:
                RoutePreparationScreen(
                    state: .timetableFailed,
                    onRetry: { model.retryTimetableDownload() },
                    onContinue: { model.continueWithoutTimetable() }
                )
                .handlingLinks(model)
            case .placeholder:
                placeholder.handlingLinks(model)
            case .optimisation(let progress):
                RoutePreparationScreen(state: .working(progress)).handlingLinks(model)
            case .failure:
                RoutePreparationScreen(state: .failed, onContinue: { model.dismissFailure() }).handlingLinks(model)
            }
        }
        .task { await model.run(using: optimisationService, timetable: gtfsService) }
    }

    /// The launch screen's icon on the system background. The storyboard lays the
    /// icon out at 200 pt on a 414 pt screen and scales it with the width.
    private var placeholder: some View {
        GeometryReader { proxy in
            Color(.systemBackground)
                .overlay {
                    Image("Icon").resizable().scaledToFit()
                        .frame(width: 200 * proxy.size.width / 414, height: 200 * proxy.size.width / 414)
                        .accessibilityHidden(true)
                }
        }
        .ignoresSafeArea()
    }
}

private extension View {
    /// While the map is not mounted, store incoming links for it to replay.
    func handlingLinks(_ model: RootModel) -> some View {
        onOpenURL { model.forward($0) }
            .onContinueUserActivity(CSSearchableItemActionType) { model.forwardSpotlight($0) }
            .onContinueUserActivity(StopUserActivity.type) { model.forwardStop($0) }
    }
}

#Preview("Preparing") {
    RootScreen(
        model: RootModel(
            initialRequirement: .needsFull,
            onboardingCompleted: true,
            presentationDelay: .zero
        )
    )
    .environment(\.routingOptimisationService, FixtureRoutingOptimisationService(stepDelay: .seconds(1)))
}

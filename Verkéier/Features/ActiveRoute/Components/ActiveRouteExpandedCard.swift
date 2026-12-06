import SwiftUI

/// The active route's live timeline, shown when its pinned card is pulled down.
/// It reads like the route detail in the sheet; pulling the timeline down
/// refreshes its live times.
struct ActiveRouteExpandedCard: View {
    @Environment(ActiveRouteModel.self) private var activeRoute
    @Environment(AlertsModel.self) private var alerts
    @Environment(SheetRouter.self) private var router
    @Environment(\.activeRouteRealtimeService) private var realtimeService
    @Environment(\.liveActivityManager) private var liveActivityManager
    @State private var contentHeight: CGFloat = 0

    let route: ActiveRoute
    /// The tallest the card may grow before its timeline scrolls.
    let maxHeight: CGFloat

    /// Room above the timeline that it scrolls under, so it fades out beneath
    /// the header instead of being cut off at the header's edge.
    private static let topInset: CGFloat = 12

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    contentHeight = $0
                }
        }
        // Always bounce, so a short timeline can still be pulled to refresh.
        .scrollBounceBehavior(.always)
        .safeAreaBar(edge: .top, spacing: 0) {
            Color.clear.frame(height: Self.topInset)
        }
        .scrollEdgeEffectStyle(.soft, for: .vertical)
        .refreshable {
            await router.refreshActiveRoute(using: realtimeService, liveActivityManager: liveActivityManager)
        }
        .frame(height: contentHeight > 0 ? min(contentHeight + Self.topInset, maxHeight) : maxHeight)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            RouteTimelineSummaryCard(option: route.option)

            RouteLegList(
                legs: route.option.plan.legs,
                legAlerts: alerts.legAlerts(forRoute: route.option)
            )
            .environment(\.opensTripDetailInSheet, true)

            if let message = activeRoute.statusMessage {
                RouteStatusMessage(text: message)
            }

            Button(role: .destructive) {
                Task { await router.endActiveRoute(liveActivityManager: liveActivityManager) }
            } label: {
                Label("End route", systemImage: "xmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }
}

#if DEBUG
#Preview {
    ActiveRouteExpandedCard(route: .preview, maxHeight: 520)
        .background(Color(uiColor: .systemBackground))
        .environment(\.activeRouteRealtimeService, FixtureActiveRouteRealtimeService())
        .previewEnvironment(FeatureModels(activeRoute: ActiveRouteModel(route: .preview)))
}
#endif

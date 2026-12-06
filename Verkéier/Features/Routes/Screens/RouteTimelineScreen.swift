import SwiftUI

/// The step-by-step timeline of the selected route option: a summary card for
/// the option, then the vertical leg list.
struct RouteTimelineScreen: View {
    @Environment(RoutePlannerModel.self) private var model
    @Environment(AlertsModel.self) private var alerts
    @Environment(ActiveRouteModel.self) private var activeRoute
    @Environment(SheetRouter.self) private var router
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.routeService) private var routeService
    @Environment(\.activeRouteRealtimeService) private var runRefresher

    var body: some View {
        ScrollView {
            content
                .safeAreaPadding(.horizontal, 16)
        }
        .refreshable {
            await model.refreshSelectedRouteRealtime(using: routeService, runRefresher: runRefresher)
        }
        .navigationTitle("Selected route")
        .toolbarTitleDisplayMode(.inline)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let selectedOption = model.selectedRouteOption {
                RouteTimelineSummaryCard(option: selectedOption)

                RouteLegList(
                    legs: selectedOption.plan.legs,
                    legAlerts: alerts.legAlerts(forRoute: selectedOption)
                )

                if let message = model.routeStatusMessage {
                    RouteStatusMessage(text: message)
                }

                let routeAlerts = alerts.alerts(forRoute: selectedOption)
                if !routeAlerts.isEmpty {
                    RouteAlertsSection(alerts: routeAlerts)
                }

                routeControl(for: selectedOption)

                ShareLink(
                    item: selectedOption.shareText(
                        originTitle: model.originTitle,
                        destinationTitle: model.destinationTitle
                    )
                ) {
                    Label("Share route", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.primary)
            } else {
                CompactUnavailableCard(
                    title: "No route selected",
                    message: "Choose a route option to see its step-by-step timeline.",
                    systemImage: "point.topleft.down.curvedto.point.bottomright.up"
                )
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Starts the route, or shows that it is the active one with a way to end it.
    @ViewBuilder
    private func routeControl(for option: RouteOption) -> some View {
        if activeRoute.isActive(optionID: option.id) {
            HStack(spacing: 12) {
                Label("Active route", systemImage: "location.north.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("End", role: .destructive) {
                    Task { await router.endActiveRoute(liveActivityManager: liveActivityManager) }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityLabel("End route")
            }
        } else if router.canStartSelectedRoute {
            Button {
                Task { await router.startSelectedRoute(liveActivityManager: liveActivityManager) }
            } label: {
                Label(
                    activeRoute.isActive ? "Start this route instead" : "Start route",
                    systemImage: "location.north.fill"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityHint("Pins the route above the map and keeps its times live")
        }
    }
}

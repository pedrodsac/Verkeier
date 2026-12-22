import SwiftUI

/// The step-by-step timeline of the selected route option: a summary card for
/// the option, then the vertical leg list.
struct RouteTimelineScreen: View {
    @Environment(RoutePlannerModel.self) private var model
    @Environment(AlertsModel.self) private var alerts
    @Environment(\.routeService) private var routeService
    @Environment(\.routeRealtimeService) private var runRefresher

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
        .toolbar {
            if let option = model.selectedRouteOption {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationStartButton(option: option)
                }
            }
        }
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
                ContentUnavailableView(
                    "No route selected",
                    systemImage: "point.topleft.down.curvedto.point.bottomright.up",
                    description: Text("Choose a route option to see its step-by-step timeline.")
                )
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

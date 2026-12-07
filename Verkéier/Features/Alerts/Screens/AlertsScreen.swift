import SwiftUI

/// Current service alerts from the AVL feed.
struct AlertsScreen: View {
    @Environment(AlertsModel.self) private var model
    @Environment(\.avlClient) private var avlClient
    @Environment(\.disruptionAlertService) private var disruptionAlertService

    @State private var expandedAlertIDs: Set<AlertMessage.ID> = []

    var body: some View {
        List(model.alerts) { alert in
            AlertRow(alert: alert, isExpanded: isExpanded(alert))
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 8, for: .scrollContent)
        .overlay {
            if model.alerts.isEmpty {
                emptyState
            }
        }
        .navigationTitle("Service Alerts")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: refresh) {
                    Label("Refresh alerts", systemImage: "arrow.clockwise")
                }
                .disabled(model.isLoadingAlerts)
            }
        }
    }
}

// MARK: - Subviews

private extension AlertsScreen {
    @ViewBuilder
    var emptyState: some View {
        if model.isLoadingAlerts {
            ProgressView("Loading alerts")
        } else if let errorMessage = model.alertsErrorMessage {
            ContentUnavailableView(
                "Alerts unavailable",
                systemImage: "wifi.exclamationmark",
                description: Text(errorMessage)
            )
        } else {
            ContentUnavailableView(
                "No current alerts",
                systemImage: "checkmark.circle",
                description: Text("No AVL messages are available.")
            )
        }
    }

    func isExpanded(_ alert: AlertMessage) -> Binding<Bool> {
        Binding {
            expandedAlertIDs.contains(alert.id)
        } set: { expanded in
            if expanded {
                expandedAlertIDs.insert(alert.id)
            } else {
                expandedAlertIDs.remove(alert.id)
            }
        }
    }

    func refresh() {
        Task {
            await model.refresh(using: avlClient, disruptionAlertService: disruptionAlertService)
        }
    }
}

#Preview {
    let models = FeatureModels()
    models.alerts.alerts = [
        AlertMessage(
            id: "alert-1",
            title: "Line 16 diverted",
            body:
                "Due to roadworks on Avenue de la Gare, buses are diverting via Rue du Fort Rheinsheim until further notice.",
            severity: .warning,
            affectedStopIds: ["stop-1", "stop-2"],
            affectedRouteIds: ["2", "4", "10", "14", "16", "18", "21", "22", "29", "30"],
            startsAt: .now,
            endsAt: nil,
            dataSource: .mock
        ),
        AlertMessage(
            id: "alert-2",
            title: "T1 service restored",
            body: "Tram service between Rout Bréck–Pafendall and Luxexpo has resumed normal operation.",
            severity: .info,
            affectedStopIds: ["stop-3"],
            affectedRouteIds: ["T1"],
            startsAt: .now,
            endsAt: nil,
            dataSource: .mock
        ),
    ]
    return NavigationStack {
        AlertsScreen()
    }
    .previewEnvironment(models)
}

import AppIntents
import SwiftUI

/// Reads out the current service alerts without opening the app.
struct GetServiceAlertsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Service Alerts"
    static let description = IntentDescription(
        "Gets the current disruptions and service messages.",
        categoryName: "Alerts",
        resultValueName: "Alerts"
    )

    @Dependency private var service: TransitIntentService

    func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog & ShowsSnippetView {
        let alerts = try await service.alerts()
        return .result(
            value: alerts.map(\.title),
            dialog: Self.dialog(for: alerts),
            view: ServiceAlertsSnippetView(alerts: alerts)
        )
    }

    static func dialog(for alerts: [AlertMessage]) -> IntentDialog {
        guard let first = alerts.first else { return "There are no service alerts right now." }
        return alerts.count == 1
            ? "There is one service alert. \(first.title)"
            : "There are \(alerts.count) service alerts. The first is: \(first.title)"
    }
}

import SwiftUI

/// The service alerts Siri and Shortcuts show with their answer.
struct ServiceAlertsSnippetView: View {
    let alerts: [AlertMessage]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if alerts.isEmpty {
                Label("No service alerts", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            ForEach(alerts.prefix(4)) { alert in
                Label {
                    Text(alert.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(alert.severity == .info ? .blue : .orange)
                }
            }
            if alerts.count > 4 {
                Text("\(alerts.count - 4) more in Verkéier")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

#Preview {
    ServiceAlertsSnippetView(alerts: AVLPreviewFixtures.messages)
}

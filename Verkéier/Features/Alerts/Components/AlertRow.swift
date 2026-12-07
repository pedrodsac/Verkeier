import SwiftUI

/// One service alert in a list: its severity, title, affected lines and details.
/// Long details are cut short until the row is tapped.
struct AlertRow: View {
    let alert: AlertMessage
    @Binding var isExpanded: Bool

    @ScaledMetric(relativeTo: .headline) private var iconWidth = 28
    @State private var visibleBodyHeight: CGFloat = 0
    @State private var fullBodyHeight: CGFloat = 0

    private var canExpand: Bool {
        isExpanded || fullBodyHeight > visibleBodyHeight + 1
    }

    var body: some View {
        Button {
            withAnimation { isExpanded.toggle() }
        } label: {
            content
        }
        .tint(.primary)
        .allowsHitTesting(canExpand)
        .accessibilityRemoveTraits(canExpand ? [] : .isButton)
        .accessibilityHint(hint)
    }

    private var hint: Text {
        guard canExpand else { return Text(verbatim: "") }
        return isExpanded ? Text("Shows less") : Text("Shows the full alert")
    }

    private var content: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: iconName)
                .font(.title3)
                .foregroundStyle(iconColor)
                .frame(width: iconWidth)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(alert.title)
                    .font(.headline)
                    .foregroundStyle(Color.primary)

                if !alert.affectedRouteIds.isEmpty {
                    AffectedLineBadges(lines: alert.affectedRouteIds.sorted(using: .localizedStandard))
                }

                if !alert.body.isEmpty {
                    details
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }

            if canExpand {
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(uiColor: .tertiaryLabel))
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        // On screen, the icon shows the severity.
        .accessibilityValue(severityTitle)
    }

    private var details: some View {
        Text(alert.body)
            .font(.subheadline)
            .foregroundStyle(Color.secondary)
            .lineLimit(isExpanded ? nil : 3)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleBodyHeight = $0 }
            .background(alignment: .top) {
                // Measures the whole text, to know whether some is cut off.
                Text(alert.body)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .accessibilityHidden(true)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { fullBodyHeight = $0 }
            }
    }

    private var severityTitle: Text {
        switch alert.severity {
        case .info: Text("Info")
        case .warning: Text("Disruption")
        case .severe: Text("Severe")
        case .unknown: Text("Notice")
        }
    }

    private var iconName: String {
        switch alert.severity {
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .severe: "xmark.octagon.fill"
        case .unknown: "bell.circle.fill"
        }
    }

    private var iconColor: Color {
        switch alert.severity {
        case .info: .blue
        case .warning: .orange
        case .severe: .red
        case .unknown: .secondary
        }
    }
}

private struct AffectedLineBadges: View {
    let lines: [String]

    var body: some View {
        FlexibleWrappingRow(spacing: 6) {
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Color(uiColor: .tertiarySystemFill),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
            }
        }
    }
}

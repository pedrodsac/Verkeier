import SwiftUI

/// A place offered as a route origin or destination.
struct RoutePlaceRow: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(tint.gradient, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        guard let subtitle, !subtitle.isEmpty else { return title }
        return "\(title), \(subtitle)"
    }
}

extension RoutePlaceRow {
    init(place: RoutePlace) {
        self.init(
            title: place.displayTitle,
            subtitle: place.subtitle,
            systemImage: place.searchSystemImage,
            tint: place.searchIconTint
        )
    }
}

private extension RoutePlace {
    var searchSystemImage: String {
        guard stopId != nil else { return "mappin.circle.fill" }
        if modes.contains(.train) { return "train.side.front.car" }
        if modes.contains(.bus) { return "bus.fill" }
        if modes.contains(.tram) { return "tram.fill" }
        return "train.side.front.car"
    }

    var searchIconTint: Color {
        guard stopId != nil else { return .red }
        if modes.contains(.train) { return .red }
        if modes.contains(.bus) { return .blue }
        if modes.contains(.tram) { return .orange }
        return .red
    }
}

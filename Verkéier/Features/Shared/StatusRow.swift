import SwiftUI

/// A plain row for empty and error states.
/// It relies on the surrounding list row for its background, so it adds no card of its own.
struct StatusRow: View {
    let title: LocalizedStringKey
    let message: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(.primary)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    List {
        StatusRow(
            title: "Nearby stops unavailable",
            message: "Nearby stops could not be loaded.",
            systemImage: "location.slash"
        )
    }
}

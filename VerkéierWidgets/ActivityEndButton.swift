import AppIntents
import SwiftUI

/// Ends what a Live Activity is following, from the Lock Screen.
struct ActivityEndButton<Intent: AppIntent>: View {
    let label: LocalizedStringKey
    let intent: Intent

    var body: some View {
        Button(intent: intent) {
            Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(.white.opacity(0.18), in: Circle())
                .contentShape(Circle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The same in the expanded Dynamic Island, where there is room for words.
struct ActivityEndIslandButton<Intent: AppIntent>: View {
    let label: LocalizedStringKey
    let intent: Intent

    var body: some View {
        Button(intent: intent) {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(.white.opacity(0.18), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        // Clear of the island's round corners.
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

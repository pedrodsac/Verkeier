import SwiftUI

/// Navigation while the rider looks at the rest of the app.
struct NavigationMinimisedBar: View {
    let instruction: NavigationInstruction
    let expand: () -> Void

    @ScaledMetric(relativeTo: .headline) private var glyphSize = 30.0

    var body: some View {
        Button(action: expand) {
            HStack(spacing: 12) {
                NavigationGlyphView(glyph: instruction.symbol.glyph, size: min(glyphSize, 44))
                Text(instruction.short)
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
                    .strikethrough(instruction.isValueStruck)
                    .foregroundStyle(
                        instruction.tone == .act ? NavigationStyle.late : NavigationStyle.color(instruction.tone.card)
                    )
                    .layoutPriority(1)
                Text(instruction.summary)
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up").font(.headline)
            }
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 60)
            .background(NavigationStyle.panel, in: .capsule)
            .overlay { Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1) }
            .shadow(color: .black.opacity(0.24), radius: 10, y: 4)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(instruction.spoken)
        .accessibilityHint(Text(NavigationText.returnToNavigation))
        .accessibilityIdentifier("navigation-bar")
    }
}

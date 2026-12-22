import SwiftUI

/// The current instruction, at the top of the navigation screen.
struct NavigationPanel: View {
    let instruction: NavigationInstruction

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize = 44.0
    @ScaledMetric(relativeTo: .largeTitle) private var glyphSize = 56.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if typeSize.isAccessibilitySize { largeText } else { regular }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            if let notice = instruction.notice, let text = instruction.noticeText {
                strip(noticeSymbol(notice), text)
                    .foregroundStyle(NavigationStyle.onLate)
                    .background(NavigationStyle.late)
            } else if let next = instruction.next, !typeSize.isAccessibilitySize {
                nextStrip(next)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
        .clipShape(.rect(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.24), radius: 14, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(instruction.spoken)
        .accessibilityAddTraits([.updatesFrequently, .isHeader])
        .accessibilityIdentifier("navigation-instruction")
    }

    private var regular: some View {
        HStack(alignment: .top, spacing: 16) {
            glyph
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    value
                    Spacer(minLength: 0)
                    if let detail = instruction.detail {
                        Text(detail)
                            .font(.headline)
                            .foregroundStyle(secondary)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                }
                sentence
                if let place = instruction.place {
                    Text(place)
                        .font(.callout)
                        .foregroundStyle(secondary)
                }
            }
        }
    }

    /// Only the value and the sentence, so both stay readable.
    private var largeText: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                glyph
                value
            }
            sentence
        }
    }

    private var glyph: some View {
        NavigationGlyphView(
            glyph: instruction.symbol.glyph,
            size: min(glyphSize, 84),
            isInverted: instruction.tone == .act
        )
    }

    private var value: some View {
        Text(instruction.value)
            .font(.system(size: min(valueSize, 68), weight: .heavy))
            .monospacedDigit()
            .strikethrough(instruction.isValueStruck)
            .foregroundStyle(NavigationStyle.color(instruction.tone.card))
            .lineLimit(1)
            .minimumScaleFactor(0.55)
    }

    private var sentence: some View {
        Text(instruction.sentence)
            .font(.title3.weight(.semibold))
            .lineLimit(typeSize.isAccessibilitySize ? 4 : 3)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func nextStrip(_ next: NavigationInstruction.Next) -> some View {
        HStack(spacing: 10) {
            if let symbol = next.symbol {
                NavigationGlyphView(glyph: symbol.glyph, size: 24)
            }
            Text(next.text)
                .font(.callout.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.white.opacity(0.12))
    }

    private func strip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
            Text(text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
    }

    private func noticeSymbol(_ notice: NavigationInstruction.Notice) -> String {
        switch notice {
        case .weakLocation, .noLocation: "location.slash.fill"
        case .offline: "wifi.slash"
        }
    }

    private var isActing: Bool { instruction.tone == .act }
    private var secondary: Color { isActing ? .white : Color(white: 0.78) }
    private var background: Color {
        guard isActing, case let .line(_, mode) = instruction.symbol else { return NavigationStyle.panel }
        return NavigationStyle.color(mode.navigationVehicle)
    }
}

import SwiftUI

/// Colours of navigation. White on the system's orange or teal is hard to
/// read, so vehicles use darker shades here.
nonisolated enum NavigationStyle {
    static let panel = Color(red: 0.11, green: 0.11, blue: 0.118)
    static let onTime = Color(red: 0.357, green: 0.882, blue: 0.478)
    static let late = Color(red: 1, green: 0.702, blue: 0.251)
    static let cancelled = Color(red: 1, green: 0.541, blue: 0.502)
    static let bike = Color(red: 0.043, green: 0.459, blue: 0.49)
    static let walk = Color(red: 0.118, green: 0.557, blue: 0.243)
    /// Text on the amber notice.
    static let onLate = Color(red: 0.141, green: 0.082, blue: 0)

    static func color(_ vehicle: NavigationGlyph.Vehicle) -> Color {
        switch vehicle {
        case .bus: Color(red: 0.039, green: 0.388, blue: 0.839)
        case .tram: Color(red: 0.761, green: 0.314, blue: 0.039)
        case .train: Color(red: 0.8, green: 0.165, blue: 0.125)
        case .funicular: Color(red: 0.541, green: 0.247, blue: 0.78)
        }
    }

    static func color(_ tone: NavigationCard.Tone) -> Color {
        switch tone {
        case .normal, .act: .white
        case .onTime: onTime
        case .late: late
        case .cancelled: cancelled
        }
    }
}

/// Draws a ``NavigationGlyph`` in a square of `size`, wider for long line numbers.
struct NavigationGlyphView: View {
    let glyph: NavigationGlyph
    let size: CGFloat
    /// White tile, for use on the line's colour.
    var isInverted = false
    var symbolColor = Color.white

    var body: some View {
        switch glyph {
        case let .symbol(name):
            Image(systemName: name)
                .resizable()
                .scaledToFit()
                .fontWeight(.bold)
                .foregroundStyle(symbolColor)
                .padding(size * 0.12)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        case let .line(name, vehicle):
            line(name, vehicle)
        case .bike:
            disc("bicycle", background: NavigationStyle.bike, foreground: .white, shape: tile)
        case .arrived:
            disc("checkmark", background: .green, foreground: .black, shape: Circle())
        case .problem:
            disc("exclamationmark.triangle", background: NavigationStyle.late, foreground: .black, shape: Circle())
        case .cancelled:
            disc("xmark", background: NavigationStyle.cancelled, foreground: .black, shape: Circle())
        }
    }

    private var tile: RoundedRectangle { RoundedRectangle(cornerRadius: size * 0.27, style: .continuous) }

    private func line(_ name: String, _ vehicle: NavigationGlyph.Vehicle) -> some View {
        let color = NavigationStyle.color(vehicle)
        return Group {
            if vehicle == .funicular {
                Image(systemName: "cablecar.fill")
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.2)
            } else {
                Text(verbatim: name)
                    .font(.system(size: size * (name.count < 3 ? 0.5 : 0.42), weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, size * 0.16)
            }
        }
        .foregroundStyle(isInverted ? color : .white)
        .frame(minWidth: size, maxWidth: size * 1.6, minHeight: size, maxHeight: size)
        .background(isInverted ? .white : color, in: tile)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
    }

    private func disc(
        _ symbol: String,
        background: Color,
        foreground: Color,
        shape: some Shape
    ) -> some View {
        Image(systemName: symbol)
            .resizable()
            .scaledToFit()
            .fontWeight(.bold)
            .foregroundStyle(foreground)
            .padding(size * 0.22)
            .frame(width: size, height: size)
            .background(background, in: shape)
            .accessibilityHidden(true)
    }
}

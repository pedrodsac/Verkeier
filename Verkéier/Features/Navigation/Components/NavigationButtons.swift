import SwiftUI

/// The wide buttons of navigation.
struct NavigationButtonStyle: ButtonStyle {
    enum Kind { case primary, quiet, danger }

    let kind: Kind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .multilineTextAlignment(.center)
            // The largest text would push the card off the screen.
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(foreground)
            .background(background, in: .rect(cornerRadius: 25, style: .continuous))
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary: .white
        case .quiet: .primary
        case .danger:
            Color(light: .init(red: 0.71, green: 0.12, blue: 0.09), dark: .init(red: 1, green: 0.6, blue: 0.56))
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Color(red: 0.039, green: 0.42, blue: 0.878)
        case .quiet: Color(uiColor: .tertiarySystemFill)
        case .danger:
            Color(
                light: .init(red: 0.984, green: 0.894, blue: 0.886),
                dark: .init(red: 0.29, green: 0.137, blue: 0.125)
            )
        }
    }
}

extension ButtonStyle where Self == NavigationButtonStyle {
    static func navigation(_ kind: NavigationButtonStyle.Kind) -> NavigationButtonStyle { .init(kind: kind) }
}

/// A round button on the map.
struct NavigationMapButton: View {
    let title: LocalizedStringResource
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                // The circle keeps its size, so the map stays visible.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(.primary)
                .frame(width: 48, height: 48)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
            }
        }
    }
}

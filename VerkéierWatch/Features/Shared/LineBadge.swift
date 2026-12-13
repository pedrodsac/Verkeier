import SwiftUI

/// A line's name on its mode colour, such as a blue "16" or a red "RE 11".
struct LineBadge: View {
    let name: String
    let mode: WatchRoute.Mode
    var size: Size = .regular

    enum Size {
        case small
        case regular
        case large
    }

    var body: some View {
        Text(name)
            .font(font)
            .fontWeight(.bold)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(.white)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(minWidth: minWidth)
            .background(mode.tint.gradient, in: .rect(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityElement()
            .accessibilityLabel("\(mode.spokenName) \(name)")
    }

    private var font: Font {
        switch size {
        case .small: .caption2
        case .regular: .footnote
        case .large: .title3
        }
    }

    private var horizontalPadding: CGFloat {
        switch size {
        case .small: 4
        case .regular: 6
        case .large: 8
        }
    }

    private var verticalPadding: CGFloat {
        switch size {
        case .small: 1
        case .regular: 2
        case .large: 3
        }
    }

    private var minWidth: CGFloat {
        switch size {
        case .small: 22
        case .regular: 30
        case .large: 40
        }
    }

    private var cornerRadius: CGFloat {
        switch size {
        case .small: 4
        case .regular: 6
        case .large: 8
        }
    }
}

#Preview {
    VStack(spacing: 8) {
        LineBadge(name: "16", mode: .bus, size: .small)
        LineBadge(name: "T1", mode: .tram)
        LineBadge(name: "RE 11", mode: .train, size: .large)
    }
}

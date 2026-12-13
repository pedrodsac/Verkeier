import SwiftUI

/// Short facts on one line, separated by thin vertical dividers, such as
/// "140 m | Luxembourg" or "18:41 +5 min | P.3".
struct DividedText: View {
    let parts: [String]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                if index > 0 {
                    Rectangle()
                        .frame(width: 1)
                        .frame(maxHeight: 10)
                        .opacity(0.5)
                        .accessibilityHidden(true)
                }
                Text(part)
                    .lineLimit(1)
                    .layoutPriority(index == 0 ? 1 : 0)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    VStack(alignment: .leading) {
        DividedText(parts: ["140 m", "Luxembourg"])
        DividedText(parts: ["18:41 +5 min", "P.3"]).foregroundStyle(.orange)
    }
    .font(.footnote)
}

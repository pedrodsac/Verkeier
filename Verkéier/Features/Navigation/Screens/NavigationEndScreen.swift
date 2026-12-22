import SwiftUI

/// Asks before a trip is ended, because the button is close to others.
struct NavigationEndScreen: View {
    @Environment(NavigationModel.self) private var model
    @Environment(\.navigationGuidance) private var guidance
    @State private var height = 260.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(NavigationText.endQuestion)
                .font(.title2.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Text(NavigationText.endMessage)
                .foregroundStyle(Color.navigationSecondary)
                .padding(.bottom, 8)
            Button {
                model.end(using: guidance)
            } label: {
                Text(NavigationText.endNavigation)
            }
            .buttonStyle(.navigation(.danger))
            .accessibilityIdentifier("navigation-end-confirm")
            Button {
                model.sheet = nil
            } label: {
                Text(NavigationText.keepGoing)
            }
            .buttonStyle(.navigation(.quiet))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            height = $0
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}

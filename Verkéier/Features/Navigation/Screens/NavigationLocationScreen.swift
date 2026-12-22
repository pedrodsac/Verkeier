import SwiftUI

/// Asks for the location navigation needs, or starts without it.
struct NavigationLocationScreen: View {
    let access: NavigationLocationAccess
    /// Told whether the trip follows the rider's location.
    let start: (_ usesLocation: Bool) -> Void

    @Environment(\.navigationGuidance) private var guidance
    @Environment(\.openURL) private var openURL
    @State private var height = 380.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "location.fill")
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(.blue, in: .circle)
                .accessibilityHidden(true)
            Text(access == .reduced ? NavigationText.turnOnPrecise : NavigationText.turnOnLocation)
                .font(.title2.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Text(NavigationText.locationReason)
                .foregroundStyle(Color.navigationSecondary)
                .padding(.bottom, 8)
            Button(action: turnOn) {
                Text(access == .denied ? NavigationText.openSettings : NavigationText.turnOn)
            }
            .buttonStyle(.navigation(.primary))
            Button {
                start(false)
            } label: {
                Text(NavigationText.startWithoutLocation)
            }
            .buttonStyle(.navigation(.quiet))
            .accessibilityIdentifier("navigation-without-location")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            height = $0
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(height), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
    }

    private func turnOn() {
        guard access != .denied else {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            return
        }
        Task { if await guidance.requestAccess() == .full { start(true) } }
    }
}

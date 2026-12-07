import SwiftUI

/// Endpoint content with a visible handle; the enclosing List supports reordering.
struct RouteEndpointRow: View {
    let endpoint: RouteEndpoint
    let title: String
    let place: RoutePlace?
    let canSwap: Bool
    let select: () -> Void
    let swap: () -> Void

    @ScaledMetric(relativeTo: .body) private var badgeSize = 32

    var body: some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: badgeSymbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(badgeTint.gradient, in: badgeShape)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(endpoint == .origin ? Text("From: \(title)") : Text("To: \(title)"))
        .accessibilityHint("Choose a different place")
        .accessibilityActions {
            if canSwap {
                Button("Swap origin and destination", action: swap)
            }
        }
    }

    private var isCurrentLocation: Bool {
        place?.source == .currentLocation || (endpoint == .origin && place == nil)
    }

    /// Addresses and other places get a grey squircle with a pin, as in search.
    private var isAddress: Bool {
        guard let place, !isCurrentLocation else { return false }
        return !place.isStop
    }

    private var badgeSymbol: String {
        if isCurrentLocation { return "location.fill" }
        return isAddress ? "mappin" : mode.symbolName
    }

    private var badgeShape: AnyShape {
        isAddress ? AnyShape(.rect(cornerRadius: badgeSize / 4)) : AnyShape(.circle)
    }

    private var badgeTint: Color {
        if isCurrentLocation { return .blue }
        if isAddress { return .gray }
        return mode == .unknown ? .blue : mode.tint
    }

    private var mode: TransportMode { place?.modes.primaryMode ?? .unknown }
}

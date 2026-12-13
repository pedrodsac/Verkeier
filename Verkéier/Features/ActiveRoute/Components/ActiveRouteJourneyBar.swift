import SwiftUI

/// The route's legs as one bar, each sized by its duration and filled up to
/// where the rider is now. Decorative: the card's label reads the progress.
struct ActiveRouteJourneyBar: View {
    let progress: ActiveRouteProgress

    private static let height: CGFloat = 6
    private static let gap: CGFloat = 3
    private static let marker: CGFloat = 14

    var body: some View {
        Canvas { context, size in
            let segments = progress.segments
            let available = size.width - Self.gap * CGFloat(max(0, segments.count - 1))
            let barY = (size.height - Self.height) / 2
            var x: CGFloat = 0
            var markerX: CGFloat = 0
            for segment in segments {
                let width = max(available * segment.share, 0)
                let track = Path(
                    roundedRect: CGRect(x: x, y: barY, width: width, height: Self.height),
                    cornerRadius: Self.height / 2
                )
                let tint = color(for: segment.kind)
                context.fill(track, with: .color(tint.opacity(0.28)))
                if segment.completed > 0 {
                    var done = context
                    done.clip(to: Path(CGRect(x: x, y: 0, width: width * segment.completed, height: size.height)))
                    done.fill(track, with: .color(tint))
                    markerX = x + width * segment.completed
                }
                x += width + Self.gap
            }
            let center = CGPoint(
                x: min(max(markerX, Self.marker / 2), size.width - Self.marker / 2),
                y: size.height / 2
            )
            let outer = CGRect(
                x: center.x - Self.marker / 2,
                y: center.y - Self.marker / 2,
                width: Self.marker,
                height: Self.marker
            )
            var shadowed = context
            shadowed.addFilter(.shadow(color: .black.opacity(0.25), radius: 1.5, y: 1))
            shadowed.fill(Path(ellipseIn: outer), with: .color(.white))
            context.fill(Path(ellipseIn: outer.insetBy(dx: 2.5, dy: 2.5)), with: .color(.accentColor))
        }
        .frame(height: Self.marker)
        .accessibilityHidden(true)
    }

    private func color(for kind: ActiveRouteProgress.Segment.Kind) -> Color {
        switch kind {
        case .walk: Color(uiColor: .systemGray)
        case .bikeShare: TransportMode.bicycle.tint
        case let .ride(mode): mode.tint
        }
    }
}

#if DEBUG
#Preview(traits: .sizeThatFitsLayout) {
    ActiveRouteJourneyBar(
        progress: ActiveRouteProgress(legs: ActiveRoute.preview.option.plan.legs, at: .now.addingTimeInterval(8 * 60))
    )
    .padding()
}
#endif

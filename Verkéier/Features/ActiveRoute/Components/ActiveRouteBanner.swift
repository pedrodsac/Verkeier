import SwiftUI

/// The started route, pinned under the status bar above the main sheet.
///
/// Collapsed, it shows the next step, when it happens and how far along the
/// journey the rider is. Pulling it down, or tapping it, grows it in place
/// into the route's live timeline.
struct ActiveRouteBanner: View {
    @Environment(ActiveRouteModel.self) private var activeRoute
    @Environment(SheetRouter.self) private var router
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @GestureState private var pullDistance: CGFloat = 0

    /// The most height the expanded timeline may take.
    let maxExpandedHeight: CGFloat

    private static let expandThreshold: CGFloat = 40
    /// The main sheet's corner radius (see `MapScreen`), so the two read as one family.
    private static let cornerRadius: CGFloat = 40
    private let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

    var body: some View {
        if let route = activeRoute.route {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                card(route, now: context.date)
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 10)
            .padding(.top, ActiveRouteBannerMetrics.topSpacing)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func card(_ route: ActiveRoute, now: Date) -> some View {
        let header = ActiveRouteHeader(route: route, now: now, isStale: activeRoute.isStale(at: now))
        return VStack(spacing: 0) {
            header
                .frame(height: collapsedContentHeight, alignment: .top)
                .contentShape(.rect)
                .onTapGesture { router.setActiveRouteExpanded(!activeRoute.isExpanded) }
                .gesture(pullGesture)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(header.accessibilityLabel)
                .accessibilityHint(activeRoute.isExpanded ? "Hides the route timeline" : "Shows the route timeline")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { router.setActiveRouteExpanded(!activeRoute.isExpanded) }
                .accessibilityAction(named: "End route") {
                    Task { await router.endActiveRoute(liveActivityManager: liveActivityManager) }
                }

            if activeRoute.isExpanded {
                Divider()
                    .padding(.top, 12)
                ActiveRouteExpandedCard(
                    route: route,
                    maxHeight: max(120, maxExpandedHeight - collapsedContentHeight - 31)
                )
                .transition(.opacity)
            }

            grabber
        }
        // The same opaque surface as the sheet below it.
        .background(Color(uiColor: .systemBackground), in: shape)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.14), radius: 18, y: 6)
        .offset(y: pullOffset)
        .dynamicTypeSize(...ActiveRouteBannerMetrics.largestTypeSize)
    }

    private var grabber: some View {
        // Sized and coloured like the sheet's own grabber.
        Capsule()
            .fill(Color(uiColor: .tertiaryLabel))
            .frame(width: 36, height: 5)
            .padding(.top, 6)
            .padding(.bottom, 7)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .onTapGesture { router.setActiveRouteExpanded(!activeRoute.isExpanded) }
            .gesture(pullGesture)
            .accessibilityHidden(true)
    }

    // MARK: Pulling

    /// The header's height without the grabber, so the collapsed card matches
    /// the room the sheet leaves for it.
    private var collapsedContentHeight: CGFloat {
        ActiveRouteBannerMetrics.collapsedHeight(for: dynamicTypeSize) - 18
    }

    private var pullOffset: CGFloat {
        // A little give in the pull direction, with resistance.
        let toward = activeRoute.isExpanded ? min(0, pullDistance) : max(0, pullDistance)
        return toward / 4
    }

    private var pullGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($pullDistance) { value, state, _ in state = value.translation.height }
            .onEnded { value in
                let distance = value.translation.height
                if !activeRoute.isExpanded, distance > Self.expandThreshold {
                    router.setActiveRouteExpanded(true)
                } else if activeRoute.isExpanded, distance < -Self.expandThreshold {
                    router.setActiveRouteExpanded(false)
                }
            }
    }
}

#if DEBUG
#Preview("Collapsed") {
    let models = FeatureModels(activeRoute: ActiveRouteModel(route: .preview))
    return ZStack(alignment: .top) {
        Color.teal.opacity(0.3).ignoresSafeArea()
        ActiveRouteBanner(maxExpandedHeight: 500)
    }
    .previewEnvironment(models)
}

#Preview("Expanded") {
    let model = ActiveRouteModel(route: .preview)
    model.isExpanded = true
    return ZStack(alignment: .top) {
        Color.teal.opacity(0.3).ignoresSafeArea()
        ActiveRouteBanner(maxExpandedHeight: 560)
    }
    .previewEnvironment(FeatureModels(activeRoute: model))
}
#endif

import SwiftUI

/// The started route, pinned under the status bar above the main sheet.
///
/// Collapsed, it shows the next step and when it happens. Pulling it down, or
/// tapping it, grows it in place into the route's live timeline.
struct ActiveRouteBanner: View {
    @Environment(ActiveRouteModel.self) private var activeRoute
    @Environment(SheetRouter.self) private var router
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        let step = route.currentStep(at: now)
        let isStale = activeRoute.isStale(at: now)
        return VStack(spacing: 0) {
            header(route, step: step, isStale: isStale, now: now)
                .frame(height: collapsedContentHeight)
                .contentShape(.rect)
                .onTapGesture { router.setActiveRouteExpanded(!activeRoute.isExpanded) }
                .gesture(pullGesture)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabel(route, step: step, isStale: isStale, now: now))
                .accessibilityHint(activeRoute.isExpanded ? "Hides the route timeline" : "Shows the route timeline")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { router.setActiveRouteExpanded(!activeRoute.isExpanded) }
                .accessibilityAction(named: "End route") {
                    Task { await router.endActiveRoute(liveActivityManager: liveActivityManager) }
                }

            if activeRoute.isExpanded {
                ActiveRouteExpandedCard(
                    route: route,
                    maxHeight: max(120, maxExpandedHeight - collapsedContentHeight - 18)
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

    // MARK: Header

    private func header(_ route: ActiveRoute, step: ActiveRouteStep, isStale: Bool, now: Date) -> some View {
        HStack(alignment: .center, spacing: 12) {
            stepIcon(step)

            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.8)
                if !dynamicTypeSize.isAccessibilitySize {
                    detailLine(route, step: step)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            countdown(step, isStale: isStale, now: now)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func stepIcon(_ step: ActiveRouteStep) -> some View {
        let symbol =
            switch step.kind {
            case .walk: step.lineName == nil ? "figure.walk" : "figure.walk.departure"
            case .board, .ride: step.mode?.symbolName ?? "bus.fill"
            case .arrive: "flag.checkered"
            }
        let tint: Color = step.isCancelled ? .red : (step.mode?.tint ?? .accentColor)
        return Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(tint.gradient, in: Circle())
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func detailLine(_ route: ActiveRoute, step: ActiveRouteStep) -> some View {
        let status = statusText(step)
        HStack(spacing: 4) {
            if let status {
                Text(status.text)
                    .foregroundStyle(status.color)
                    .fontWeight(.semibold)
                Text("·")
            }
            Text(step.detail ?? "To \(route.destinationTitle)")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func countdown(_ step: ActiveRouteStep, isStale: Bool, now: Date) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            if let time = step.time, step.kind != .arrive {
                HStack(spacing: 5) {
                    Circle()
                        .fill(isStale ? Color.secondary : Color.green)
                        .frame(width: 6, height: 6)
                    Text(Self.minutesText(until: time, now: now))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .strikethrough(step.isCancelled)
                        .contentTransition(.numericText(countsDown: true))
                }
                Text(time, format: .dateTime.hour().minute())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
            }
        }
        .fixedSize()
    }

    /// Whole minutes until `time`, rounded down so the banner never promises
    /// more time than there is, or "Now" in the last minute.
    static func minutesText(until time: Date, now: Date) -> String {
        let minutes = SharedDepartureTiming.countdownMinutes(until: time, from: now)
        return minutes <= 0 ? "Now" : "\(minutes) min"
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

    // MARK: Text

    private func statusText(_ step: ActiveRouteStep) -> (text: String, color: Color)? {
        if step.isCancelled { return ("Cancelled", .red) }
        if step.isDisrupted { return ("Connection at risk", .orange) }
        guard step.kind == .board || step.kind == .ride, let delay = step.delayMinutes else { return nil }
        return delay > 0 ? ("+\(delay) min", .orange) : ("On time", .green)
    }

    private func accessibilityLabel(_ route: ActiveRoute, step: ActiveRouteStep, isStale: Bool, now: Date) -> String {
        var parts = ["Active route to \(route.destinationTitle)", "Next: \(step.title)"]
        if let time = step.time, step.kind != .arrive {
            let minutes = SharedDepartureTiming.countdownMinutes(until: time, from: now)
            parts.append(minutes <= 0 ? "now" : "in \(minutes) \(minutes == 1 ? "minute" : "minutes")")
        }
        if let status = statusText(step) { parts.append(status.text) }
        if isStale { parts.append("Live times may be out of date") }
        return parts.joined(separator: ", ")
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

import SwiftUI

/// The card at the bottom: the next ride, the rider's button, arrival and End.
struct NavigationBottomSheet: View {
    @Environment(NavigationModel.self) private var model
    @Environment(SheetRouter.self) private var router
    @Environment(\.navigationGuidance) private var guidance
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var heightClass

    /// Leaves the map visible above a long list of stops.
    let maximumBodyHeight: CGFloat
    /// The card scrolls together with the instruction. Nothing stays in place then.
    var isInScrollView = false

    var body: some View {
        VStack(spacing: 10) {
            handle
            HeightLimit(maximum: bodyHeight, ideal: isShort ? 60 : nil) {
                ScrollView {
                    details
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            if let problem = model.problem {
                if pinsTakeButton, let option = problem.option { NavigationTakeButton(option: option, send: send) }
            } else {
                if let button = model.content.button, button.isPinned { riderButton(button) }
                if model.content.showsSteps { backAndNext }
            }
            if model.content.summary == nil, !isShort { footer }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .background(
            Color(uiColor: .systemGroupedBackground),
            in: .rect(cornerRadius: 38, style: .continuous)
        )
        .shadow(color: .black.opacity(0.2), radius: 15, y: 4)
    }

    /// Where a problem is higher than the card, the way out must not need scrolling.
    private var pinsTakeButton: Bool { !isInScrollView && (textSize.isAccessibilitySize || heightClass == .compact) }

    /// A problem on a landscape phone: the text gives way to the button.
    private var isShort: Bool { !isInScrollView && heightClass == .compact && model.problem != nil }

    private var bodyHeight: CGFloat { isInScrollView && model.problem != nil ? .infinity : maximumBodyHeight }

    private var footer: some View {
        NavigationTripFooter(content: model.content, prefersOneRow: true) { model.sheet = .end }
    }

    /// Opens all steps with a tap or a pull upwards.
    private var handle: some View {
        Button {
            model.sheet = .allSteps
        } label: {
            Capsule()
                .fill(.tertiary)
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity, minHeight: 18)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 16).onEnded { if $0.translation.height < -24 { model.sheet = .allSteps } }
        )
        .accessibilityLabel(Text(NavigationText.allSteps))
        .accessibilityIdentifier("navigation-all-steps")
    }

    @ViewBuilder private var details: some View {
        VStack(spacing: 10) {
            if let summary = model.content.summary {
                NavigationArrivedView(summary: summary) {
                    model.end(using: guidance)
                    router.showHome()
                }
            } else if let problem = model.problem {
                NavigationProblemView(problem: problem, showsTakeButton: !pinsTakeButton, send: send) {
                    router.showOtherRoutes()
                }
                if isShort { footer }
            } else {
                step
            }
        }
    }

    @ViewBuilder private var step: some View {
        let content = model.content
        if !content.stops.isEmpty {
            NavigationStopList(stops: content.stops, mode: content.mode)
        }
        if let ride = content.ride { NavigationRideCard(ride: ride) }
        if let bike = content.bike { NavigationBikeCard(bike: bike) }
        if let destination = content.destination { NavigationDestinationCard(name: destination) }
        if model.waitingRideID != nil, let line = content.ride?.line, !model.laterDepartures.isEmpty {
            NavigationLaterDepartures(line: line, times: model.laterDepartures)
        }
        if let button = content.button, !button.isPinned { riderButton(button) }
    }

    private func riderButton(_ button: NavigationSheetContent.Button) -> some View {
        Button(button.title) { send(button.action) }
            .buttonStyle(.navigation(button.isProminent ? .primary : .quiet))
            .accessibilityIdentifier("navigation-rider-button")
    }

    private var backAndNext: some View {
        HStack(spacing: 10) {
            Button {
                send(.back)
            } label: {
                Text(NavigationText.back)
            }
            .buttonStyle(.navigation(.quiet))
            .disabled(!model.content.canGoBack)
            .opacity(model.content.canGoBack ? 1 : 0.4)
            Button {
                send(.next)
            } label: {
                Text(NavigationText.next)
            }
            .buttonStyle(.navigation(.primary))
        }
    }

    private func send(_ action: NavigationAction) { model.send(action, using: guidance) }
}

/// The same line again, from the timetable.
private struct NavigationLaterDepartures: View {
    let line: String
    let times: [String]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Text(NavigationText.nextDepartures(line))
                    .foregroundStyle(Color.navigationSecondary)
                ForEach(times, id: \.self) { time in
                    Text(time)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Color(uiColor: .tertiarySystemFill), in: .capsule)
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 6)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .combine)
    }
}

private struct NavigationArrivedView: View {
    let summary: NavigationSheetContent.Summary
    let done: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) { figures }
            VStack(alignment: .leading, spacing: 10) { figures }
        }
        .modifier(NavigationCardBackground())
        Button(action: done) { Text(NavigationText.done) }
            .buttonStyle(.navigation(.primary))
            .accessibilityIdentifier("navigation-done")
    }

    @ViewBuilder private var figures: some View {
        NavigationFigure(value: summary.arrived, label: NavigationText.arrivedAt)
        NavigationFigure(value: summary.total, label: NavigationText.total)
        if let walked = summary.walked {
            NavigationFigure(value: walked, label: NavigationText.walked)
        }
    }
}

/// As tall as its content, up to a limit. A scroll view alone takes all the
/// space it is offered.
struct HeightLimit: Layout {
    let maximum: CGFloat
    /// Enough where space is short. It still grows to the limit when there is more.
    var ideal: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let ideal = subview.sizeThatFits(.init(width: proposal.width, height: nil))
        return CGSize(
            width: proposal.width ?? ideal.width,
            height: min(ideal.height, maximum, proposal.height ?? self.ideal ?? maximum)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(bounds.size))
    }
}

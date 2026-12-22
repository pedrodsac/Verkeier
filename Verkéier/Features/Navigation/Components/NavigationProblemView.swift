import SwiftUI

/// Follows the route that is offered.
struct NavigationTakeButton: View {
    let option: NavigationProblemPresentation.Option
    let send: (NavigationAction) -> Void

    var body: some View {
        Button(option.takeTitle) { send(.takeAlternative(id: option.id)) }
            .buttonStyle(.navigation(.primary))
            .accessibilityIdentifier("navigation-take")
    }
}

/// What went wrong, another route, and the choice between both.
struct NavigationProblemView: View {
    let problem: NavigationProblemPresentation
    /// Off when the sheet keeps that button in view below this one.
    let showsTakeButton: Bool
    let send: (NavigationAction) -> Void
    let showOtherRoutes: () -> Void

    @ScaledMetric(relativeTo: .title2) private var iconSize = 44.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                NavigationGlyphView(
                    glyph: problem.kind == .cancelled ? .cancelled : .problem,
                    size: min(iconSize, 60)
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(problem.title)
                        .font(.title2.weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    if let message = problem.message {
                        Text(message).font(.body).foregroundStyle(Color.navigationSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 6)

            if let option = problem.option {
                optionCard(option)
                if showsTakeButton { NavigationTakeButton(option: option, send: send) }
            } else if let status = problem.status {
                HStack(spacing: 12) {
                    if problem.isSearching { ProgressView() }
                    Text(status).font(.headline)
                }
                .modifier(NavigationCardBackground())
            }
            Button(problem.keepTitle, action: keep)
                .buttonStyle(.navigation(.quiet))
                .accessibilityIdentifier("navigation-keep")
            if problem.kind != .stationFull {
                Button(action: showOtherRoutes) {
                    Text(NavigationText.otherRoutes)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
    }

    /// Staying on past the stop is not a choice. The rider can only say that the
    /// app is wrong about it.
    private func keep() {
        send(problem.kind == .passedStop ? .notOnBoard : .keepRoute(problemID: problem.problemID))
    }

    private func optionCard(_ option: NavigationProblemPresentation.Option) -> some View {
        // One row where the lines, the stop and the arrival fit beside each other.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                lines(of: option)
                departure(of: option).lineLimit(1)
                Spacer(minLength: 0)
                arrival(of: option).fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    lines(of: option)
                    Spacer(minLength: 0)
                    arrival(of: option)
                }
                departure(of: option)
            }
        }
        .modifier(NavigationCardBackground())
        .accessibilityElement(children: .combine)
    }

    private func lines(of option: NavigationProblemPresentation.Option) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(option.lines.enumerated()), id: \.offset) { _, line in glyph(line) }
        }
    }

    private func departure(of option: NavigationProblemPresentation.Option) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(option.title).font(.headline).monospacedDigit()
            if let subtitle = option.subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(Color.navigationSecondary)
            }
        }
    }

    private func arrival(of option: NavigationProblemPresentation.Option) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(option.arrival).font(.headline.weight(.bold)).monospacedDigit()
            Text(option.change)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(
                    option.isLater ? NavigationSheetContent.Level.tight.color : NavigationSheetContent.Level.good.color
                )
        }
    }

    @ViewBuilder
    private func glyph(_ line: NavigationProblemPresentation.Line) -> some View {
        switch line.mode {
        case .bicycle: NavigationGlyphView(glyph: .bike, size: 32)
        case .walking:
            NavigationGlyphView(glyph: .symbol("figure.walk"), size: 32, symbolColor: .primary)
        default: NavigationGlyphView(glyph: .line(line.name, line.mode.navigationVehicle), size: 32)
        }
    }
}

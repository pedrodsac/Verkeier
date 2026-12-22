import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The trip under way: one instruction and nothing else.
struct NavigationActivityWidget: Widget {
    var body: some WidgetConfiguration {
        Self.configuration
    }

    /// Also shown on Apple Watch and CarPlay.
    @available(iOS 18.0, *)
    struct Supplemental: Widget {
        var body: some WidgetConfiguration {
            NavigationActivityWidget.configuration
                .supplementalActivityFamilies([.small])
        }
    }
}

extension NavigationActivityWidget {
    @MainActor static var configuration: some WidgetConfiguration {
        ActivityConfiguration(for: NavigationActivityAttributes.self) { context in
            let content = NavigationActivityContent(state: context.state, isStale: context.isStale)
            ActivityFamilyContent {
                NavigationActivitySmallView(content: content)
            } medium: {
                NavigationActivityLockScreenView(content: content)
            }
            .activityBackgroundTint(content.background)
            .activitySystemActionForegroundColor(.white)
            .environment(\.colorScheme, .dark)
            .widgetURL(TransitDeepLink.openNavigation.url)
        } dynamicIsland: { context in
            let content = NavigationActivityContent(state: context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    NavigationGlyphView(glyph: content.glyph, size: 36, symbolColor: content.symbolColor)
                        .padding(.leading, 6)
                        .frame(maxHeight: .infinity, alignment: .center)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    NavigationIslandValue(content: content)
                        .padding(.trailing, 6)
                        .frame(maxHeight: .infinity, alignment: .center)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    NavigationIslandDetails(content: content)
                }
            } compactLeading: {
                NavigationGlyphView(glyph: content.glyph, size: 24, symbolColor: content.symbolColor)
            } compactTrailing: {
                Text(content.short)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .strikethrough(content.isStruck)
                    .foregroundStyle(content.islandColor)
                    .frame(maxWidth: 72, alignment: .trailing)
            } minimal: {
                NavigationGlyphView(glyph: content.glyph, size: 22, symbolColor: content.symbolColor)
            }
            .widgetURL(TransitDeepLink.openNavigation.url)
            .keylineTint(content.keyline)
        }
    }
}

/// What to show now: the instruction, a problem, or what stays true when
/// updates have stopped.
struct NavigationActivityContent {
    let card: NavigationCard
    let problem: NavigationProblemCard?
    let isStale: Bool

    init(state: NavigationActivityAttributes.ContentState, isStale: Bool) {
        self.isStale = isStale
        card = isStale ? state.stale : state.card
        problem = isStale ? nil : state.problem
    }

    var isActing: Bool { problem == nil && card.tone == .act }
    var glyph: NavigationGlyph { problem?.glyph ?? card.glyph }
    var short: String { problem?.short ?? card.short }
    var isStruck: Bool { problem == nil && card.isValueStruck }
    var symbolColor: Color { isStale ? Color(white: 0.7) : .white }
    var valueColor: Color { NavigationStyle.color(card.tone) }

    /// The island stays black, so acting now shows in amber there.
    var islandColor: Color {
        if let problem { return problem.glyph == .cancelled ? NavigationStyle.cancelled : NavigationStyle.late }
        return isActing ? NavigationStyle.late : valueColor
    }

    var background: Color {
        guard isActing, case let .line(_, vehicle) = card.glyph else { return NavigationStyle.panel }
        return NavigationStyle.color(vehicle)
    }

    var keyline: Color? {
        switch glyph {
        case let .line(_, vehicle): NavigationStyle.color(vehicle)
        case .bike: NavigationStyle.bike
        case .problem: NavigationStyle.late
        case .cancelled: NavigationStyle.cancelled
        case .symbol, .arrived: nil
        }
    }
}

private struct NavigationActivityLockScreenView: View {
    let content: NavigationActivityContent

    var body: some View {
        Group {
            if let problem = content.problem {
                NavigationActivityProblemView(problem: problem)
            } else {
                instruction
            }
        }
        .foregroundStyle(.white)
        .padding(18)
    }

    private var instruction: some View {
        HStack(alignment: .top, spacing: 16) {
            NavigationGlyphView(
                glyph: content.glyph,
                size: 56,
                isInverted: content.isActing,
                symbolColor: content.symbolColor
            )
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(content.card.value)
                        .font(.system(size: 42, weight: .heavy))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .strikethrough(content.isStruck)
                        .foregroundStyle(content.valueColor)
                        .accessibilityLabel(content.card.spokenValue ?? content.card.value)
                    Spacer(minLength: 8)
                    if let detail = content.card.detail {
                        Text(detail)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(secondary)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                }
                Text(content.card.sentence)
                    .font(.system(size: 19, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let place = content.card.place {
                    Text(place)
                        .font(.system(size: 16))
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                        // The platform is at the end and has to stay.
                        .truncationMode(.middle)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var secondary: Color { content.isActing ? .white : Color(white: 0.78) }
}

private struct NavigationActivityProblemView: View {
    let problem: NavigationProblemCard

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                NavigationGlyphView(glyph: problem.glyph, size: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(problem.title)
                        .font(.system(size: 21, weight: .heavy))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                    if let message = problem.message {
                        Text(message)
                            .font(.system(size: 16))
                            .foregroundStyle(Color(white: 0.9))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            NavigationActivityButtons(problem: problem)
        }
    }
}

/// Both carry the id of what they answer, so a late tap changes nothing.
private struct NavigationActivityButtons: View {
    let problem: NavigationProblemCard

    var body: some View {
        HStack(spacing: 10) {
            if let option = problem.option {
                Button(intent: TakeNavigationAlternativeIntent(alternativeID: option.id)) {
                    label(option.takeTitle)
                        .foregroundStyle(.black)
                        .background(.white, in: .capsule)
                }
            }
            Button(intent: KeepNavigationRouteIntent(problemID: problem.problemID)) {
                label(problem.keepTitle)
                    .foregroundStyle(.white)
                    .background(Color(white: 0.29), in: .capsule)
            }
        }
        .buttonStyle(.plain)
    }

    private func label(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 16, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
    }
}

/// The value beside the camera, or the new arrival when something went wrong.
private struct NavigationIslandValue: View {
    let content: NavigationActivityContent

    var body: some View {
        Text(content.problem?.option?.arrival ?? (content.problem == nil ? content.card.value : content.short))
            .font(.system(size: 25, weight: .heavy))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .strikethrough(content.isStruck)
            .foregroundStyle(content.islandColor)
            .accessibilityLabel(content.problem == nil ? content.card.spokenValue ?? content.card.value : content.short)
    }
}

private struct NavigationIslandDetails: View {
    let content: NavigationActivityContent

    var body: some View {
        Group {
            if let problem = content.problem {
                VStack(alignment: .leading, spacing: 10) {
                    Text(problem.title)
                        .font(.system(size: 19, weight: .bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    NavigationActivityButtons(problem: problem)
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(content.card.sentence)
                        .font(.system(size: 19, weight: .semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    if let place = content.card.place {
                        Text(place)
                            .font(.system(size: 15))
                            .foregroundStyle(Color(white: 0.78))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .minimumScaleFactor(0.8)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.top, 6)
    }
}

/// Apple Watch and CarPlay.
private struct NavigationActivitySmallView: View {
    let content: NavigationActivityContent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                NavigationGlyphView(glyph: content.glyph, size: 26, symbolColor: content.symbolColor)
                Text(content.short)
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .strikethrough(content.isStruck)
                    .foregroundStyle(content.islandColor)
            }
            Text(content.problem?.message ?? content.problem?.title ?? content.card.summary)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
private extension NavigationActivityAttributes.ContentState {
    static let turn = Self.make(
        .init(
            glyph: .symbol("arrow.turn.up.left"), value: "80 m", sentence: "Turn left onto Rue Michel Rodange",
            short: "80 m", summary: "Rue Michel Rodange", spokenValue: "80 metres"
        )
    )
    static let boardNow = Self.make(
        .init(
            glyph: .line("T1", .tram), value: "Board now", sentence: "Towards Findel - Luxembourg Airport",
            place: "Place de Metz, Platform 1", tone: .act, short: "Now", summary: "Platform 1, towards Findel"
        )
    )
    static let missed = Self.make(
        boardNow.card,
        problem: .init(
            problemID: "preview", glyph: .problem, title: "You'll miss bus 211",
            message: "Bus 201 gets you there at 15:37",
            option: .init(id: "preview", arrival: "15:37", takeTitle: "Take bus 201"), keepTitle: "Keep", short: "Missed"
        )
    )

    static func make(_ card: NavigationCard, problem: NavigationProblemCard? = nil) -> Self {
        .init(
            card: card,
            problem: problem,
            stale: .init(
                glyph: .line("T1", .tram), value: "14:16", sentence: "Place de Metz, Platform 1",
                place: "Open Verkéier to continue", short: "14:16", summary: "Open Verkéier to continue"
            )
        )
    }
}

#Preview("Lock Screen", as: .content, using: NavigationActivityAttributes(tripID: UUID()),
         widget: { NavigationActivityWidget() },
         contentStates: { NavigationActivityAttributes.ContentState.turn; .boardNow; .missed })
#Preview("Island", as: .dynamicIsland(.expanded), using: NavigationActivityAttributes(tripID: UUID()),
         widget: { NavigationActivityWidget() },
         contentStates: { NavigationActivityAttributes.ContentState.turn; .boardNow; .missed })
#endif

import SwiftUI

/// The whole trip as a list, with the current step marked.
struct NavigationStepsScreen: View {
    @Environment(NavigationModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.steps) { NavigationStepView(step: $0) }
                }
                .padding(6)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: .rect(cornerRadius: 26, style: .continuous)
                )
                .padding(.horizontal, 16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .safeAreaInset(edge: .bottom) {
                NavigationTripFooter(content: model.content) { model.sheet = .end }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.bar)
            }
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: { frame in
                // At full height no map is left to arrange.
                if frame.minY > 200 { model.stepsHeight = frame.height }
            }
            .navigationTitle(Text(NavigationText.allSteps))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        NavigationSettingsScreen()
                    } label: {
                        Label {
                            Text(NavigationText.navigation)
                        } icon: {
                            Image(systemName: "gearshape")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Label {
                            Text(NavigationText.done)
                        } icon: {
                            Image(systemName: "xmark")
                        }
                    }
                }
            }
        }
    }
}

private struct NavigationStepView: View {
    let step: NavigationStepRow

    private var isCurrent: Bool { step.state == .current }

    var body: some View {
        HStack(spacing: 14) {
            glyph
                .frame(minWidth: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(step.title).font(.headline)
                if let subtitle = step.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(isCurrent ? Color.white.opacity(0.8) : .navigationSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let time = step.time {
                Text(time).font(.headline).monospacedDigit()
            }
        }
        .foregroundStyle(isCurrent ? .white : step.state == .done ? Color.navigationSecondary : .primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(isCurrent ? NavigationStyle.panel : .clear, in: .rect(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    @ViewBuilder private var glyph: some View {
        if step.state == .done {
            Image(systemName: "checkmark")
                .font(.headline.weight(.bold))
                .foregroundStyle(NavigationSheetContent.Level.good.color)
        } else {
            NavigationGlyphView(
                glyph: step.symbol.glyph,
                size: 32,
                symbolColor: isCurrent ? .white : .primary
            )
        }
    }
}

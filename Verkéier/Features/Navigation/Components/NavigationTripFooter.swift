import SwiftUI

/// Arrival, time left and End.
struct NavigationTripFooter: View {
    let content: NavigationSheetContent
    /// With large text, leaves out the time left before it takes a second row.
    var prefersOneRow = false
    let end: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                figures
                Spacer(minLength: 0)
                endButton
            }
            if prefersOneRow {
                HStack(spacing: 20) {
                    arrival
                    Spacer(minLength: 0)
                    endButton
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 20) { figures }
                endButton.frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
    }

    @ViewBuilder private var arrival: some View {
        if let arrival = content.arrival {
            NavigationFigure(value: arrival, label: NavigationText.arrival)
        }
    }

    @ViewBuilder private var figures: some View {
        arrival
        if let timeLeft = content.timeLeft {
            NavigationFigure(value: timeLeft, label: NavigationText.timeLeft)
        }
    }

    private var endButton: some View {
        Button(action: end) { Text(NavigationText.end) }
            .buttonStyle(.navigation(.danger))
            .fixedSize()
            .accessibilityLabel(Text(NavigationText.endNavigation))
            .accessibilityIdentifier("navigation-end")
    }
}

/// A large value above its name.
struct NavigationFigure: View {
    let value: String
    let label: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.title2.weight(.heavy))
                .monospacedDigit()
                .lineLimit(1)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Color.navigationSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

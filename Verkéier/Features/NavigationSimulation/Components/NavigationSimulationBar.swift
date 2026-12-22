#if DEBUG || targetEnvironment(simulator)
import SwiftUI

/// Says that the trip on screen is made up and what happens, and controls it.
/// Empty while nothing is simulated.
///
/// Test builds only, so its text is verbatim: it must not reach the String
/// Catalog that translators work from.
struct NavigationSimulationBar: View {
    @Environment(\.navigationSimulator) private var simulator
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("navigationSimulationBarIsCollapsed") private var isCollapsedNormally = false
    /// Starts folded: the largest text needs the room.
    @AppStorage("navigationSimulationBarIsCollapsedForLargeText") private var isCollapsedForLargeText = true

    private var isCollapsed: Bool {
        dynamicTypeSize.isAccessibilitySize ? isCollapsedForLargeText : isCollapsedNormally
    }

    var body: some View {
        if let simulator, let scenario = simulator.playing {
            VStack(alignment: .leading, spacing: 4) {
                header(simulator, title: scenario.title)
                if !isCollapsed {
                    Text(verbatim: simulator.caption)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("simulation-caption")
                    NavigationSimulationControls(simulator: simulator)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: isCollapsed ? nil : 330, alignment: .leading)
            .background(.regularMaterial, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.orange.opacity(0.7), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            // It covers the map the viewer came to see.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Navigation simulator"))
        }
    }

    private func header(_ simulator: NavigationSimulator, title: String) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                if dynamicTypeSize.isAccessibilitySize {
                    isCollapsedForLargeText.toggle()
                } else {
                    isCollapsedNormally.toggle()
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: "Simulated")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.orange, in: .capsule)
                    .fixedSize()
                if !isCollapsed {
                    Text(verbatim: [simulator.progress, title].compactMap(\.self).joined(separator: " · "))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 28)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: isCollapsed ? "Simulated. Show controls" : "Simulated. Hide controls"))
        .accessibilityIdentifier("simulation-header")
    }
}

private struct NavigationSimulationControls: View {
    @Bindable var simulator: NavigationSimulator

    var body: some View {
        HStack(spacing: 4) {
            if simulator.hasEnded {
                button("Play again", symbol: "arrow.counterclockwise", action: simulator.replay)
            } else {
                button(
                    simulator.isPaused ? "Go on" : "Pause",
                    symbol: simulator.isPaused ? "play.fill" : "pause.fill"
                ) { simulator.isPaused.toggle() }
                button("Jump to the next moment", symbol: "forward.fill", action: simulator.skip)
                    .disabled(simulator.isSkipping)
            }
            button("Next scenario", symbol: "forward.end.fill", action: simulator.next)
            options
            Spacer(minLength: 0)
            button("Stop the simulation", symbol: "xmark", action: simulator.stop)
        }
    }

    private var options: some View {
        Menu {
            Picker(selection: $simulator.speed) {
                ForEach(NavigationSimulator.Speed.allCases) { Text(verbatim: $0.rawValue).tag($0) }
            } label: {
                Text(verbatim: "Speed")
            }
            Toggle(isOn: $simulator.tapsForRider) { Text(verbatim: "Taps for me") }
        } label: {
            Text(verbatim: simulator.speed.rawValue)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 40)
                .background(Color(uiColor: .tertiarySystemFill), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Speed and taps"))
        .accessibilityValue(Text(verbatim: simulator.speed.rawValue))
        .accessibilityIdentifier("simulation-options")
    }

    private func button(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 40)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier("simulation-\(symbol)")
    }
}
#endif

import SwiftUI

/// Guides the rider: the instruction at the top, the map behind, and the next
/// ride and arrival at the bottom. The map belongs to the map screen.
struct NavigationScreen: View {
    @Environment(NavigationModel.self) private var model
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.gtfsService) private var gtfsService
    #if DEBUG || targetEnvironment(simulator)
    @Environment(\.navigationSimulator) private var simulator
    #endif
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Panel and card share one column beside the map in landscape and on iPad.
    private var isWide: Bool { widthClass == .regular || heightClass == .compact }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if isWide { wide(proxy) } else { tall(proxy) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: model.instruction?.sentence)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: model.problem)
        .task(id: model.waitingRideID) { await model.loadLaterDepartures(using: timetable) }
        .onChange(of: preferences.navigationKeepsScreenOn, initial: true) { _, keepsOn in
            UIApplication.shared.isIdleTimerDisabled = keepsOn
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: announcement) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private func tall(_ proxy: GeometryProxy) -> some View {
        VStack(spacing: 12) {
            panel
            mapTools
            Spacer(minLength: 0)
            followButton
            card(maximumBodyHeight: proxy.size.height * 0.44)
        }
    }

    private func wide(_ proxy: GeometryProxy) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // Large text needs more than a landscape phone is high.
            ViewThatFits(in: .vertical) {
                column(proxy)
                ScrollView { column(proxy, isInScrollView: true) }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
            }
            .frame(width: min(360, proxy.size.width * 0.46))
            Spacer(minLength: 0)
            VStack(alignment: .trailing) {
                mapTools
                Spacer(minLength: 0)
                followButton
            }
        }
        .onChange(of: proxy.size, initial: true) {
            model.mapInsets.leading = min(360, proxy.size.width * 0.46) + 24
        }
        .onDisappear { model.mapInsets.leading = 0 }
    }

    private func column(_ proxy: GeometryProxy, isInScrollView: Bool = false) -> some View {
        VStack(spacing: 10) {
            panel
            Spacer(minLength: 0)
            card(
                maximumBodyHeight: heightClass == .compact ? 220 : proxy.size.height * 0.5,
                isInScrollView: isInScrollView
            )
        }
    }

    // MARK: Parts

    @ViewBuilder private var panel: some View {
        if let instruction = model.instruction {
            NavigationPanel(instruction: instruction)
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).maxY
                } action: {
                    model.mapInsets.top = isWide ? 0 : $0
                }
        }
    }

    private func card(maximumBodyHeight: CGFloat, isInScrollView: Bool = false) -> some View {
        NavigationBottomSheet(maximumBodyHeight: maximumBodyHeight, isInScrollView: isInScrollView)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                model.mapInsets.bottom = isWide ? 0 : $0
            }
    }

    private var mapTools: some View {
        HStack(alignment: .top, spacing: 12) {
            #if DEBUG || targetEnvironment(simulator)
            NavigationSimulationBar()
            #endif
            Spacer(minLength: 0)
            mapButtons
        }
    }

    private var mapButtons: some View {
        VStack(spacing: 10) {
            NavigationMapButton(title: NavigationText.shrink, symbol: "chevron.down") {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { model.isMinimised = true }
            }
            .accessibilityIdentifier("navigation-shrink")
            if model.problem == nil, model.content.summary == nil {
                NavigationMapButton(title: NavigationText.wholeRoute, symbol: "map") { model.sheet = .allSteps }
            }
        }
    }

    @ViewBuilder private var followButton: some View {
        if model.camera == .free {
            Button {
                model.camera = .following
            } label: {
                Label {
                    Text(NavigationText.followMe)
                } icon: {
                    Image(systemName: "location.fill")
                }
                .font(.headline)
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
                .foregroundStyle(.white)
                .background(Color(red: 0.039, green: 0.42, blue: 0.878), in: .capsule)
                .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("navigation-follow")
        }
    }

    private var timetable: any GTFSService {
        #if DEBUG || targetEnvironment(simulator)
        simulator?.timetable ?? gtfsService
        #else
        gtfsService
        #endif
    }

    /// A new instruction is read out. A distance that only shrinks is not.
    private var announcement: String? {
        model.instruction.map { [$0.sentence, $0.place].compactMap(\.self).joined(separator: ". ") }
    }
}

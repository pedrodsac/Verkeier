import SwiftUI

// Modifiers from newer releases, applied where the running system has them and
// skipped on earlier ones (the deployment target is iOS 17).

extension View {
    /// `listSectionMargins(_:_:)` from iOS 26; earlier releases keep the default margins.
    @ViewBuilder
    func listSectionMarginsIfAvailable(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View {
        if #available(iOS 26.0, *) {
            listSectionMargins(edges, length)
        } else {
            self
        }
    }

    /// Keeps the tab bar from minimizing on scroll (iOS 26; earlier tab bars never minimize).
    @ViewBuilder
    func tabBarNeverMinimizes() -> some View {
        if #available(iOS 26.0, *) {
            tabBarMinimizeBehavior(.never)
        } else {
            self
        }
    }

    /// Pages one at a time however fast the swipe (iOS 18); earlier releases use plain view alignment.
    @ViewBuilder
    func viewAlignedScrollingByOne() -> some View {
        if #available(iOS 18.0, *) {
            scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        } else {
            scrollTargetBehavior(.viewAligned)
        }
    }

    /// Leaves `height` of room above a scroll view's content that it scrolls
    /// under with a soft edge (iOS 26); earlier releases leave the room plainly.
    @ViewBuilder
    func softTopScrollInset(_ height: CGFloat) -> some View {
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .top, spacing: 0) {
                Color.clear.frame(height: height)
            }
            .scrollEdgeEffectStyle(.soft, for: .vertical)
        } else {
            safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: height)
            }
        }
    }
}

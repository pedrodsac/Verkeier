import SwiftUI

/// How far the main sheet is pulled up.
enum SheetDetent: CaseIterable {
    /// Leaves most of the screen to the map and the expanded active route.
    case minimized
    case medium
    case expanded

    static let minimizedPresentationDetent = PresentationDetent.fraction(0.18)
    static let mediumPresentationDetent = PresentationDetent.fraction(0.50)
    static let expandedPresentationDetent = PresentationDetent.large
    /// The tallest detent while a route is active: it stops below the pinned route.
    static let activeRouteExpandedPresentationDetent = PresentationDetent.custom(ActiveRouteExpandedDetent.self)

    static let presentationDetents: Set<PresentationDetent> = [
        mediumPresentationDetent,
        expandedPresentationDetent,
    ]

    static func presentationDetents(reservingActiveRoute: Bool) -> Set<PresentationDetent> {
        guard reservingActiveRoute else { return presentationDetents }
        return [minimizedPresentationDetent, mediumPresentationDetent, activeRouteExpandedPresentationDetent]
    }

    var accessibilityLabel: String {
        switch self {
        case .minimized: "Minimized"
        case .medium: "Medium"
        case .expanded: "Expanded"
        }
    }

    var presentationDetent: PresentationDetent {
        presentationDetent(reservingActiveRoute: false)
    }

    func presentationDetent(reservingActiveRoute: Bool) -> PresentationDetent {
        switch self {
        case .minimized:
            reservingActiveRoute ? Self.minimizedPresentationDetent : Self.mediumPresentationDetent
        case .medium:
            Self.mediumPresentationDetent
        case .expanded:
            reservingActiveRoute ? Self.activeRouteExpandedPresentationDetent : Self.expandedPresentationDetent
        }
    }

    init(presentationDetent: PresentationDetent) {
        switch presentationDetent {
        case Self.expandedPresentationDetent, Self.activeRouteExpandedPresentationDetent:
            self = .expanded
        case Self.minimizedPresentationDetent:
            self = .minimized
        default:
            self = .medium
        }
    }
}

/// The full-height detent less the space the pinned active route takes, so
/// the route stays visible above the sheet.
struct ActiveRouteExpandedDetent: CustomPresentationDetent {
    static func height(in context: Context) -> CGFloat? {
        let reserved = ActiveRouteBannerMetrics.reservedHeight(for: context.dynamicTypeSize)
        return max(context.maxDetentValue * 0.5, context.maxDetentValue - reserved)
    }
}

/// Sizes shared by the pinned route and the sheet detent that makes room for it.
enum ActiveRouteBannerMetrics {
    static let topSpacing: CGFloat = 8
    /// Room between the pinned route and the top of the tallest sheet.
    static let bottomSpacing: CGFloat = 8
    /// The pinned route stops growing with text beyond this size.
    static let largestTypeSize = DynamicTypeSize.accessibility2

    /// The collapsed route's height for a text size.
    static func collapsedHeight(for size: DynamicTypeSize) -> CGFloat {
        let size = min(size, largestTypeSize)
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        // The step row, the journey bar, the grabber and the padding at the default size.
        return UIFontMetrics(forTextStyle: .subheadline).scaledValue(for: 110, compatibleWith: traits).rounded(.up)
    }

    /// The space above the sheet that the collapsed route needs.
    static func reservedHeight(for size: DynamicTypeSize) -> CGFloat {
        topSpacing + collapsedHeight(for: size) + bottomSpacing
    }
}

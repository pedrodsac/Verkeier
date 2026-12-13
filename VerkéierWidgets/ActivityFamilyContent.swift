import SwiftUI
import WidgetKit

/// Shows `small` where a Live Activity is drawn in the small family (Apple Watch
/// and CarPlay, iOS 18 and later), and `medium` everywhere else.
struct ActivityFamilyContent<Small: View, Medium: View>: View {
    @ViewBuilder var small: Small
    @ViewBuilder var medium: Medium

    var body: some View {
        if #available(iOS 18.0, *) {
            FamilyReader(small: small, medium: medium)
        } else {
            medium
        }
    }
}

@available(iOS 18.0, *)
private struct FamilyReader<Small: View, Medium: View>: View {
    @Environment(\.activityFamily) private var family
    let small: Small
    let medium: Medium

    var body: some View {
        if family == .small {
            small
        } else {
            medium
        }
    }
}

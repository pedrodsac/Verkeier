import SwiftUI
import WidgetKit

/// Picks the widget bundle for the running system. `WidgetBundleBuilder` takes
/// `if #available` without an `else`, so a widget whose configuration differs
/// between releases cannot be expressed inside one bundle.
@main
enum VerkéierWidgetsEntryPoint {
    static func main() {
        if #available(iOS 18.0, *) {
            VerkéierWidgets.main()
        } else {
            VerkéierLegacyWidgets.main()
        }
    }
}

/// iOS 18 and later: Live Activities also on Apple Watch and CarPlay, and controls.
@available(iOS 18.0, *)
struct VerkéierWidgets: WidgetBundle {
    var body: some Widget {
        DeparturesSummaryWidget()
        DepartureCountdownActivityWidget.Supplemental()
        NavigationActivityWidget.Supplemental()
        #if DEBUG
        NavigationTestActivityWidget.Supplemental()
        #endif
        TrackDepartureControl()
        StopDeparturesControl()
        NearbyStopsControl()
        PlanRouteControl()
        SearchControl()
        ServiceAlertsControl()
    }
}

/// iOS 17: no controls, and Live Activities only on iPhone.
struct VerkéierLegacyWidgets: WidgetBundle {
    var body: some Widget {
        DeparturesSummaryWidget()
        DepartureCountdownActivityWidget()
        NavigationActivityWidget()
        #if DEBUG
        NavigationTestActivityWidget()
        #endif
    }
}

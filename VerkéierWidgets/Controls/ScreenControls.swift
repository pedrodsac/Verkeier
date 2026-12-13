import AppIntents
import SwiftUI
import WidgetKit

// Controls that open a screen of the app, for Control Center, the Lock Screen
// and the Action button.
//
// The kinds are stored with every control a rider has added: never change them.

@available(iOS 18.0, *)
struct NearbyStopsControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NearbyStopsControl") {
            ControlWidgetButton(action: OpenTransitScreenIntent(target: .nearby)) {
                Label("Nearby Stops", systemImage: "location.fill")
            }
        }
        .displayName("Nearby Stops")
        .description("Shows the stops around you.")
    }
}

@available(iOS 18.0, *)
struct PlanRouteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "PlanRouteControl") {
            ControlWidgetButton(action: OpenTransitScreenIntent(target: .plan)) {
                Label("Plan Route", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
            }
        }
        .displayName("Plan Route")
        .description("Plans a trip by public transport.")
    }
}

@available(iOS 18.0, *)
struct SearchControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SearchControl") {
            ControlWidgetButton(action: OpenTransitScreenIntent(target: .search)) {
                Label("Search Stops", systemImage: "magnifyingglass")
            }
        }
        .displayName("Search Stops")
        .description("Searches for a stop or place.")
    }
}

@available(iOS 18.0, *)
struct ServiceAlertsControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "ServiceAlertsControl") {
            ControlWidgetButton(action: OpenTransitScreenIntent(target: .alerts)) {
                Label("Service Alerts", systemImage: "exclamationmark.triangle.fill")
            }
        }
        .displayName("Service Alerts")
        .description("Shows current disruptions.")
    }
}

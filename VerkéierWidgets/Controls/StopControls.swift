import AppIntents
import SwiftUI
import WidgetKit

// Controls for one favourite stop, which the rider chooses when adding one.
// Until then, and once the stop is no longer a favourite, it is the first favourite.
//
// They name the stop and never show a time: the system decides when a control
// is drawn again, so the time could be long past.

@available(iOS 18.0, *)
struct SelectControlStopIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Favourite Stop"
    static let description = IntentDescription("Choose the stop this control is for.")
    static let isDiscoverable = false

    @Parameter(title: "Stop")
    var stop: WidgetFavouriteStopEntity?

    var favourite: WidgetFavouriteStopEntity? {
        let favourites = WidgetFavouriteStopEntityQuery.favourites
        return favourites.first { $0.id == stop?.id } ?? favourites.first
    }
}

/// Starts a Live Activity for the stop's next departure, without opening the app.
@available(iOS 18.0, *)
struct TrackDepartureControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "TrackDepartureControl", intent: SelectControlStopIntent.self) { configuration in
            let stop = configuration.favourite
            ControlWidgetButton(action: TrackNextDepartureControlIntent(stopID: stop?.id ?? "")) {
                Label("Track Departure", systemImage: "timer")
                    .controlWidgetActionHint("Track the Next Departure")
            } actionLabel: { isRunning in
                if isRunning {
                    Text("Starting…")
                } else if let stop {
                    Text(stop.displayName)
                } else {
                    Text("No favourite stops")
                }
            }
            .tint(.blue)
            .disabled(stop == nil)
        }
        .displayName("Track Departure")
        .description("Follows the next departure from a favourite stop on the Lock Screen.")
        .promptsForUserConfiguration()
    }
}

/// Opens the stop's departures.
@available(iOS 18.0, *)
struct StopDeparturesControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "StopDeparturesControl", intent: SelectControlStopIntent.self) { configuration in
            let stop = configuration.favourite
            ControlWidgetButton(action: OpenFavouriteDeparturesControlIntent(target: stop ?? .none)) {
                Label {
                    if let stop {
                        Text(stop.displayName)
                    } else {
                        Text("No favourite stops")
                    }
                } icon: {
                    Image(systemName: stop?.isTramStop == true ? "tram.fill" : "bus.fill")
                }
                .controlWidgetActionHint("Open Departures")
            }
            .disabled(stop == nil)
        }
        .displayName("Departures")
        .description("Opens the departures from a favourite stop.")
        .promptsForUserConfiguration()
    }
}

@available(iOS 18.0, *)
private extension WidgetFavouriteStopEntity {
    /// Stands in for a stop while the rider has no favourites.
    static let none = WidgetFavouriteStopEntity(id: "", name: "", locality: nil)
}

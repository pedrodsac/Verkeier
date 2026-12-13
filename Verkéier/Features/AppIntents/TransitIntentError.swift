import AppIntents

/// What Siri and Shortcuts say when an intent cannot do what was asked.
nonisolated enum TransitIntentError: Error, Equatable, CustomLocalizedStringResourceConvertible {
    case stopNotFound
    case departuresUnavailable(stop: String)
    case nothingToTrack(stop: String)
    case liveTimesUnavailable(stop: String)
    case liveActivitiesOff
    case trackingFailed
    case alertsUnavailable
    case noCommutes

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .stopNotFound:
            "Verkéier doesn't know that stop any more. Search for it in the app and try again."
        case let .departuresUnavailable(stop):
            "Verkéier couldn't load departures from \(stop). Check your connection and try again."
        case let .nothingToTrack(stop):
            "There are no upcoming departures from \(stop) to track."
        case let .liveTimesUnavailable(stop):
            "Live times for \(stop) aren't available right now, so there is nothing to track."
        case .liveActivitiesOff:
            "Live Activities are turned off for Verkéier. Turn them on in Settings to track departures."
        case .trackingFailed:
            "Verkéier couldn't start tracking the departure."
        case .alertsUnavailable:
            "Verkéier couldn't load service alerts. Check your connection and try again."
        case .noCommutes:
            "You have no saved commutes. Plan a route in Verkéier and save it as a commute first."
        }
    }
}

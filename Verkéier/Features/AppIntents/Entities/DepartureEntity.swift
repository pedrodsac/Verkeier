import AppIntents
import Foundation

/// A departure an intent returns, for other Shortcuts actions to use. It only
/// exists while the shortcut runs.
struct DepartureEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Departure",
        numericFormat: "\(placeholder: .int) departures"
    )

    @Property(title: "Line")
    var line: String

    @Property(title: "Destination")
    var destination: String

    @Property(title: "Departure Time")
    var time: Date?

    @Property(title: "Delay in Minutes")
    var delayMinutes: Int?

    @Property(title: "Platform")
    var platform: String?

    @Property(title: "Is Cancelled")
    var isCancelled: Bool

    init() {
        line = ""
        destination = ""
        isCancelled = false
    }

    @MainActor
    init(_ departure: Departure) {
        self.init()
        line = departure.lineName
        destination = departure.displayDestination
        time = departure.realtimeDeparture ?? departure.scheduledDeparture
        delayMinutes = departure.delayMinutes
        platform = departure.platform
        isCancelled = departure.isCancelled
    }

    var displayRepresentation: DisplayRepresentation {
        let time = time?.formatted(date: .omitted, time: .shortened) ?? ""
        return DisplayRepresentation(title: "\(line) to \(destination)", subtitle: "\(time)")
    }
}

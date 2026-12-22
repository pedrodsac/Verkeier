import Foundation

/// Buttons, labels and settings of the navigation screens.
nonisolated extension NavigationText {
    // MARK: Buttons

    static let start = LocalizedStringResource(
        "Start",
        table: "Navigation",
        comment: "Button in the navigation bar: start guiding along this route"
    )
    static let end = LocalizedStringResource("End", table: "Navigation", comment: "Button: stop navigating")
    static let done: LocalizedStringResource = "Done"
    static let onBoard = LocalizedStringResource("I'm on board", table: "Navigation")
    static let gotOff = LocalizedStringResource("I got off", table: "Navigation")
    static let haveBike = LocalizedStringResource("I have a bike", table: "Navigation")
    static let returnedBike = LocalizedStringResource("I returned the bike", table: "Navigation")
    static let back = LocalizedStringResource("Back", table: "Navigation", comment: "Button: previous step")
    static let next = LocalizedStringResource("Next", table: "Navigation", comment: "Button: next step")
    static let followMe = LocalizedStringResource("Follow me", table: "Navigation", comment: "Button: centre the map")
    static let allSteps = LocalizedStringResource("All steps", table: "Navigation")
    static let wholeRoute = LocalizedStringResource("Show the whole route", table: "Navigation")
    static let shrink = LocalizedStringResource("Shrink navigation", table: "Navigation")
    static let returnToNavigation = LocalizedStringResource("Return to navigation", table: "Navigation")
    static func nextDepartures(_ line: String) -> LocalizedStringResource {
        .init("Next \(line)", table: "Navigation", comment: "Before later departure times of the same line")
    }
    static let otherRoutes = LocalizedStringResource("See other routes", table: "Navigation")

    // MARK: Trip

    static let arrival = LocalizedStringResource("Arrival", table: "Navigation", comment: "Label below a clock time")
    static let timeLeft = LocalizedStringResource("Time left", table: "Navigation", comment: "Label below a duration")
    static let arrivedAt = LocalizedStringResource("Arrived", table: "Navigation", comment: "Label below a clock time")
    static let total = LocalizedStringResource("Total", table: "Navigation", comment: "Label below a duration")
    static let walked = LocalizedStringResource("Walked", table: "Navigation", comment: "Label below a distance")
    static let bikeTurns = LocalizedStringResource(
        "Follow the line on the map. Turns are not announced on a bike.",
        table: "Navigation"
    )
    static func updated(_ time: String) -> LocalizedStringResource { .init("Updated \(time)", table: "Navigation") }

    // MARK: Ending

    static let endQuestion = LocalizedStringResource("End navigation?", table: "Navigation")
    static let endMessage = LocalizedStringResource(
        "Directions and Live Activity updates will stop.",
        table: "Navigation"
    )
    static let endNavigation = LocalizedStringResource("End navigation", table: "Navigation")
    static let keepGoing = LocalizedStringResource("Keep going", table: "Navigation")

    // MARK: Location

    static let turnOnLocation = LocalizedStringResource("Turn on Location", table: "Navigation")
    static let turnOnPrecise = LocalizedStringResource("Turn on Precise Location", table: "Navigation")
    static let locationReason = LocalizedStringResource(
        "Verkéier needs your exact position to tell you when to turn and when to get off. It is used only while a route is running and never leaves this iPhone.",
        table: "Navigation"
    )
    static let turnOn = LocalizedStringResource("Turn on", table: "Navigation")
    static let openSettings: LocalizedStringResource = "Open Settings"
    static let startWithoutLocation = LocalizedStringResource("Start without location", table: "Navigation")

    // MARK: Settings

    static let navigation = LocalizedStringResource("Navigation", table: "Navigation")
    static let alerts = LocalizedStringResource("Alerts", table: "Navigation", comment: "Header of navigation alerts")
    static let turns = LocalizedStringResource("Turns", table: "Navigation", comment: "Setting: alerts before turns")
    static let turnsDetail = LocalizedStringResource("Before each turn while walking", table: "Navigation")
    static let boarding = LocalizedStringResource("Boarding", table: "Navigation")
    static let boardingDetail = LocalizedStringResource("When your ride is about to leave", table: "Navigation")
    static let yourStop = LocalizedStringResource("Your stop", table: "Navigation")
    static let yourStopDetail = LocalizedStringResource("One stop before you get off", table: "Navigation")
    static let problems = LocalizedStringResource("Problems", table: "Navigation")
    static let problemsDetail = LocalizedStringResource(
        "Delays, cancellations and missed connections",
        table: "Navigation"
    )
    static let alertsFooter = LocalizedStringResource(
        "Alerts light up the Live Activity with a sound and vibration, also on Apple Watch.",
        table: "Navigation"
    )
    static let screen = LocalizedStringResource("Screen", table: "Navigation", comment: "Header of display settings")
    static let keepScreenOn = LocalizedStringResource("Keep the screen on", table: "Navigation")
    static let keepScreenOnDetail = LocalizedStringResource(
        "While the navigation screen is open",
        table: "Navigation"
    )
    static let turnMap = LocalizedStringResource("Turn the map with you", table: "Navigation")
    static let turnMapDetail = LocalizedStringResource("Off keeps north at the top", table: "Navigation")
}

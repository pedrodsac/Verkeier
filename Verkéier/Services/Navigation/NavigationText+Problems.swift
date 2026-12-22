import Foundation

/// Sentences for a broken route and for the list of steps.
nonisolated extension NavigationText {
    // MARK: What happened

    static func willMiss(_ line: String, mode: TransportMode) -> LocalizedStringResource {
        mode == .bus
            ? .init("You'll miss bus \(line)", table: "Navigation")
            : .init("You'll miss \(line)", table: "Navigation")
    }
    static func reachedTooLate(_ stop: String, reached: String, leaves: String) -> LocalizedStringResource {
        .init("You reach \(stop) at \(reached). It leaves at \(leaves).", table: "Navigation")
    }
    static func cancelled(_ line: String, mode: TransportMode, at time: String) -> LocalizedStringResource {
        mode == .bus
            ? .init("Bus \(line) at \(time) is cancelled", table: "Navigation")
            : .init("\(line) at \(time) is cancelled", table: "Navigation")
    }
    static func hasLeft(_ line: String, mode: TransportMode) -> LocalizedStringResource {
        mode == .bus
            ? .init("Bus \(line) has left", table: "Navigation")
            : .init("\(line) has left", table: "Navigation")
    }
    static func left(_ stop: String, at time: String) -> LocalizedStringResource {
        .init("It left \(stop) at \(time).", table: "Navigation")
    }
    static func passed(_ stop: String) -> LocalizedStringResource { .init("You passed \(stop)", table: "Navigation") }
    static func getOffNext(_ stop: String) -> LocalizedStringResource {
        .init("Get off at the next stop, \(stop).", table: "Navigation")
    }
    static let leftEarly = LocalizedStringResource("You got off too early", table: "Navigation")
    static func yourStop(_ stop: String) -> LocalizedStringResource {
        .init("Your stop is \(stop).", table: "Navigation")
    }
    static func isNotOn(_ line: String, mode: TransportMode) -> LocalizedStringResource {
        mode == .bus
            ? .init("You're not on bus \(line)", table: "Navigation")
            : .init("You're not on \(line)", table: "Navigation")
    }
    static let getOff = LocalizedStringResource(
        "Get off",
        table: "Navigation",
        comment: "Large, like a number: the rider sits in another vehicle"
    )
    static let getOffNext = LocalizedStringResource("Get off at the next stop.", table: "Navigation")
    static func isNot(_ line: String, mode: TransportMode) -> LocalizedStringResource {
        mode == .bus
            ? .init("This isn't bus \(line)", table: "Navigation") : .init("This isn't \(line)", table: "Navigation")
    }
    static func isFull(_ station: String) -> LocalizedStringResource {
        .init("\(station) is full", table: "Navigation")
    }
    static let noDocksLeft = LocalizedStringResource("No free docks are left there.", table: "Navigation")

    // MARK: Another way

    static let searchingRoute = LocalizedStringResource("Looking for another route…", table: "Navigation")
    static let noRoute = LocalizedStringResource("No other route found", table: "Navigation")
    static let searchingStation = LocalizedStringResource("Looking for another station…", table: "Navigation")
    static let noStation = LocalizedStringResource("No other station found", table: "Navigation")

    static let sameArrival = LocalizedStringResource("Same arrival", table: "Navigation")
    static func minutesLater(_ minutes: Int) -> LocalizedStringResource {
        .init("\(minutes) min later", table: "Navigation")
    }
    static func minutesEarlier(_ minutes: Int) -> LocalizedStringResource {
        .init("\(minutes) min earlier", table: "Navigation")
    }

    static func take(_ line: String, mode: TransportMode) -> LocalizedStringResource {
        mode == .bus
            ? .init("Take bus \(line)", table: "Navigation") : .init("Take \(line)", table: "Navigation")
    }
    /// The same line again, only later.
    static func take(at time: String) -> LocalizedStringResource { .init("Take the \(time)", table: "Navigation") }
    static let takeBike = LocalizedStringResource("Take a bike", table: "Navigation")
    static let walkInstead = LocalizedStringResource("Walk instead", table: "Navigation")
    static func go(to station: String) -> LocalizedStringResource { .init("Go to \(station)", table: "Navigation") }

    static func getsYouThere(_ line: String, mode: TransportMode, at arrival: String) -> LocalizedStringResource {
        mode == .bus
            ? .init("Bus \(line) gets you there at \(arrival)", table: "Navigation")
            : .init("\(line) gets you there at \(arrival)", table: "Navigation")
    }
    static func getsYouThere(at arrival: String) -> LocalizedStringResource {
        .init("You get there at \(arrival)", table: "Navigation")
    }
    static func hasDocks(_ station: String, _ count: Int) -> LocalizedStringResource {
        .init("Free docks at \(station): \(count)", table: "Navigation")
    }

    static let keepRoute = LocalizedStringResource("Keep my route", table: "Navigation")
    static let keep = LocalizedStringResource("Keep", table: "Navigation", comment: "Button: keep the current route")
    static func keep(_ station: String) -> LocalizedStringResource { .init("Keep \(station)", table: "Navigation") }
    static func notOn(_ mode: TransportMode) -> LocalizedStringResource {
        switch mode {
        case .bus: .init("I'm not on this bus", table: "Navigation")
        case .tram: .init("I'm not on this tram", table: "Navigation")
        case .train: .init("I'm not on this train", table: "Navigation")
        case .funicular, .bicycle, .walking, .unknown: .init("I'm not on board", table: "Navigation")
        }
    }

    /// The app is wrong about it.
    static func isOn(_ line: String, mode: TransportMode) -> LocalizedStringResource {
        mode == .bus
            ? .init("I'm on bus \(line)", table: "Navigation") : .init("I'm on \(line)", table: "Navigation")
    }

    // MARK: All steps

    static func inDistance(_ distance: String) -> LocalizedStringResource {
        .init("In \(distance)", table: "Navigation")
    }
    static func afterDistance(_ distance: String) -> LocalizedStringResource {
        .init("After \(distance)", table: "Navigation")
    }
}

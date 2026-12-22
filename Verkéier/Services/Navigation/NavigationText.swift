import Foundation

/// Every sentence of navigation. Each one is whole in the `Navigation` String
/// Catalog, because German and Luxembourgish order their words differently.
nonisolated enum NavigationText {
    // MARK: Turns

    static func turn(_ kind: WalkTurn.Kind) -> LocalizedStringResource {
        switch kind {
        case .left: .init("Turn left", table: "Navigation")
        case .right: .init("Turn right", table: "Navigation")
        case .slightLeft: .init("Keep left", table: "Navigation")
        case .slightRight: .init("Keep right", table: "Navigation")
        case .sharpLeft: .init("Turn sharp left", table: "Navigation")
        case .sharpRight: .init("Turn sharp right", table: "Navigation")
        case .turnAround: .init("Turn around", table: "Navigation")
        case .crossing: .init("Use the crossing", table: "Navigation")
        case .stairs: .init("Take the stairs", table: "Navigation")
        case .lift: .init("Take the lift", table: "Navigation")
        case .escalator: .init("Take the escalator", table: "Navigation")
        }
    }

    static func turn(_ kind: WalkTurn.Kind, onto street: String) -> LocalizedStringResource {
        switch kind {
        case .left: .init("Turn left onto \(street)", table: "Navigation")
        case .right: .init("Turn right onto \(street)", table: "Navigation")
        case .slightLeft: .init("Keep left onto \(street)", table: "Navigation")
        case .slightRight: .init("Keep right onto \(street)", table: "Navigation")
        case .sharpLeft: .init("Turn sharp left onto \(street)", table: "Navigation")
        case .sharpRight: .init("Turn sharp right onto \(street)", table: "Navigation")
        case .turnAround, .crossing, .stairs, .lift, .escalator: turn(kind)
        }
    }

    /// Two turns that follow at once. Nil for pairs that do not read well together.
    static func turns(
        _ first: WalkTurn.Kind,
        _ second: WalkTurn.Kind,
        onto street: String?
    ) -> LocalizedStringResource? {
        switch (first.side, second.side, street) {
        case (.left, .left, nil): .init("Turn left, then left again", table: "Navigation")
        case (.left, .right, nil): .init("Turn left, then right", table: "Navigation")
        case (.right, .left, nil): .init("Turn right, then left", table: "Navigation")
        case (.right, .right, nil): .init("Turn right, then right again", table: "Navigation")
        case (.crossing, .left, nil): .init("Use the crossing, then turn left", table: "Navigation")
        case (.crossing, .right, nil): .init("Use the crossing, then turn right", table: "Navigation")
        case (.left, .crossing, _): .init("Turn left, then use the crossing", table: "Navigation")
        case (.right, .crossing, _): .init("Turn right, then use the crossing", table: "Navigation")
        case let (.left, .left, street?): .init("Turn left, then left again onto \(street)", table: "Navigation")
        case let (.left, .right, street?): .init("Turn left, then right onto \(street)", table: "Navigation")
        case let (.right, .left, street?): .init("Turn right, then left onto \(street)", table: "Navigation")
        case let (.right, .right, street?): .init("Turn right, then right again onto \(street)", table: "Navigation")
        case let (.crossing, .left, street?):
            .init("Use the crossing, then turn left onto \(street)", table: "Navigation")
        case let (.crossing, .right, street?):
            .init("Use the crossing, then turn right onto \(street)", table: "Navigation")
        default: nil
        }
    }

    static func onto(_ street: String) -> LocalizedStringResource { .init("Onto \(street)", table: "Navigation") }
    static func towards(_ place: String) -> LocalizedStringResource { .init("Towards \(place)", table: "Navigation") }
    static let continueStraight = LocalizedStringResource("Continue straight on", table: "Navigation")
    static func continueOn(_ street: String) -> LocalizedStringResource {
        .init("Continue on \(street)", table: "Navigation")
    }
    static func walkingAway(from place: String) -> LocalizedStringResource {
        .init("You are walking away from \(place)", table: "Navigation")
    }

    // MARK: After the turn

    static func thenStraight(_ distance: String) -> LocalizedStringResource {
        .init("Then straight on for \(distance)", table: "Navigation")
    }
    static let thenCrossing = LocalizedStringResource("Then use the crossing", table: "Navigation")
    static let thenStairs = LocalizedStringResource("Then take the stairs", table: "Navigation")
    static let thenLift = LocalizedStringResource("Then take the lift", table: "Navigation")
    static func thenAhead(_ place: String) -> LocalizedStringResource {
        .init("Then \(place) is ahead", table: "Navigation")
    }
    static func thenDestination(_ side: WalkGuidance.Side?) -> LocalizedStringResource {
        switch side {
        case .left: .init("Then your destination is on the left", table: "Navigation")
        case .right: .init("Then your destination is on the right", table: "Navigation")
        case nil: .init("Then your destination is ahead", table: "Navigation")
        }
    }
    static let newPath = LocalizedStringResource("New path", table: "Navigation")
    static func newPath(stillMaking line: String) -> LocalizedStringResource {
        .init("New path. You still make \(line).", table: "Navigation")
    }

    // MARK: Goals of a walk

    static func ahead(_ place: String) -> LocalizedStringResource { .init("\(place) is ahead", table: "Navigation") }
    static func destination(_ side: WalkGuidance.Side?) -> LocalizedStringResource {
        switch side {
        case .left: .init("Your destination is on the left", table: "Navigation")
        case .right: .init("Your destination is on the right", table: "Navigation")
        case nil: .init("Your destination is ahead", table: "Navigation")
        }
    }
    static func walk(to place: String) -> LocalizedStringResource { .init("Walk to \(place)", table: "Navigation") }
    static func walk(to place: String, for line: String) -> LocalizedStringResource {
        .init("Walk to \(place) for \(line)", table: "Navigation")
    }
    static let yourDestination = LocalizedStringResource("your destination", table: "Navigation")
    static let almostThere = LocalizedStringResource("Almost there", table: "Navigation")
    static let arrived = LocalizedStringResource("You're here", table: "Navigation")

    // MARK: Boarding

    static func board(towards direction: String) -> LocalizedStringResource {
        .init("Board towards \(direction)", table: "Navigation")
    }
    static func board(line: String) -> LocalizedStringResource { .init("Board \(line)", table: "Navigation") }
    static func board(at stop: String) -> LocalizedStringResource { .init("Board at \(stop)", table: "Navigation") }
    static let boardNow = LocalizedStringResource("Board now", table: "Navigation")
    static func funicular(to stop: String) -> LocalizedStringResource {
        .init("Take the funicular to \(stop)", table: "Navigation")
    }
    static func platform(_ platform: String) -> LocalizedStringResource { "Platform \(platform)" }
    static func platform(_ platform: String, at stop: String) -> LocalizedStringResource {
        .init("\(stop), Platform \(platform)", table: "Navigation")
    }
    static func platformTowards(_ platform: String, _ direction: String) -> LocalizedStringResource {
        .init("Platform \(platform), towards \(direction)", table: "Navigation")
    }
    static func platformDistance(_ platform: String, _ distance: String) -> LocalizedStringResource {
        .init("Platform \(platform), \(distance)", table: "Navigation")
    }
    static func platformChanged(line: String, mode: TransportMode, platform: String) -> LocalizedStringResource {
        mode == .bus
            ? .init("Bus \(line) now leaves from Platform \(platform)", table: "Navigation")
            : .init("\(line) now leaves from Platform \(platform)", table: "Navigation")
    }
    static func formerPlatform(_ platform: String, time: String) -> LocalizedStringResource {
        .init("\(time), was Platform \(platform)", table: "Navigation")
    }
    static func minutesAhead(_ minutes: Int) -> LocalizedStringResource {
        .init("in \(minutes) min", table: "Navigation")
    }
    /// "in 2 h 5 min"
    static func leaves(in duration: String) -> LocalizedStringResource {
        .init("in \(duration)", table: "Navigation")
    }
    static func minutesLate(_ minutes: Int) -> LocalizedStringResource {
        .init("\(minutes) min late", table: "Navigation")
    }
    static func minutesToSpare(_ minutes: Int) -> LocalizedStringResource {
        .init("\(minutes) min to spare", table: "Navigation")
    }
    /// "2 h 5 min to spare"
    static func toSpare(_ duration: String) -> LocalizedStringResource {
        .init("\(duration) to spare", table: "Navigation")
    }
    static let noTimeToSpare = LocalizedStringResource("No time to spare", table: "Navigation")
    static let leavesTooEarly = LocalizedStringResource("Leaves before you get there", table: "Navigation")
    static func minutes(_ minutes: Int) -> LocalizedStringResource { "\(minutes) min" }
    static let cancelled: LocalizedStringResource = "Cancelled"

    // MARK: Riding

    static func stops(_ count: Int) -> LocalizedStringResource { "\(count) stops" }
    static func getOff(at stop: String) -> LocalizedStringResource {
        .init("Get off at \(stop)", table: "Navigation")
    }
    static func arrives(_ time: String) -> LocalizedStringResource { .init("Arrives \(time)", table: "Navigation") }
    static let nextStop = LocalizedStringResource("Next stop", table: "Navigation")
    static let stayOn = LocalizedStringResource("Stay on", table: "Navigation")
    static func continues(_ line: String, as next: String, mode: TransportMode) -> LocalizedStringResource {
        mode == .bus
            ? .init("This bus \(line) continues as line \(next)", table: "Navigation")
            : .init("This \(line) continues as line \(next)", table: "Navigation")
    }

    // MARK: Bikes

    static func takeBike(at station: String) -> LocalizedStringResource {
        .init("Take a bike at \(station)", table: "Navigation")
    }
    static func rideBike(to station: String) -> LocalizedStringResource {
        .init("Ride to \(station)", table: "Navigation")
    }
    static func returnBike(at station: String) -> LocalizedStringResource {
        .init("Return the bike at \(station)", table: "Navigation")
    }
    static func bikes(_ count: Int) -> LocalizedStringResource { .init("\(count) bikes", table: "Navigation") }
    static func bikesAvailable(_ count: Int?) -> LocalizedStringResource {
        guard let count else { return .init("Number of bikes unknown", table: "Navigation") }
        return .init("\(count) bikes available", table: "Navigation")
    }
    static func docksFree(_ count: Int?) -> LocalizedStringResource {
        guard let count else { return .init("Number of free docks unknown", table: "Navigation") }
        return .init("\(count) free docks", table: "Navigation")
    }

    // MARK: Limits

    static let weakLocation = LocalizedStringResource("Weak location signal", table: "Navigation")
    static let weakLocationStreet = LocalizedStringResource(
        "Weak location signal. Check the street name.",
        table: "Navigation"
    )
    static let offline = LocalizedStringResource(
        "No connection. Times are from the timetable.",
        table: "Navigation"
    )
    static let noLocation = LocalizedStringResource(
        "Location is off. Tap Next when you finish a step.",
        table: "Navigation"
    )
    static let openToContinue = LocalizedStringResource("Open Verkéier to continue", table: "Navigation")

    // MARK: Short forms, beside the camera

    static let shortNow = LocalizedStringResource(
        "short.now",
        defaultValue: "Now",
        table: "Navigation",
        comment: "Beside the camera. Short for: board now"
    )
    static let shortNext = LocalizedStringResource(
        "short.next",
        defaultValue: "Next",
        table: "Navigation",
        comment: "Beside the camera. Short for: get off at the next stop"
    )
    static let shortStay = LocalizedStringResource(
        "short.stay",
        defaultValue: "Stay",
        table: "Navigation",
        comment: "Beside the camera. Short for: stay on the bus"
    )
    static let shortHere = LocalizedStringResource(
        "short.here",
        defaultValue: "Here",
        table: "Navigation",
        comment: "Beside the camera. Short for: you have arrived"
    )
    static let shortLeft = LocalizedStringResource(
        "short.left",
        defaultValue: "Left",
        table: "Navigation",
        comment: "Beside the camera. Short for: turn left"
    )
    static let shortRight = LocalizedStringResource(
        "short.right",
        defaultValue: "Right",
        table: "Navigation",
        comment: "Beside the camera. Short for: turn right"
    )
    static let shortMissed = LocalizedStringResource(
        "short.missed",
        defaultValue: "Missed",
        table: "Navigation",
        comment: "Beside the camera. Short for: you will miss your ride"
    )
    static let shortFull = LocalizedStringResource(
        "short.full",
        defaultValue: "Full",
        table: "Navigation",
        comment: "Beside the camera. Short for: the bike station is full"
    )
}

nonisolated extension WalkTurn.Kind {
    fileprivate enum Side { case left, right, crossing, none }

    fileprivate var side: Side {
        if isLeft { return .left }
        if isRight { return .right }
        return self == .crossing ? .crossing : .none
    }
}

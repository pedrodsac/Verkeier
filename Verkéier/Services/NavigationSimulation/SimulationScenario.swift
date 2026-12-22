#if DEBUG || targetEnvironment(simulator)
import Foundation

/// One situation to watch: a trip, what happens on it, and what the rider has to
/// see, in order. ``NavigationSimulationTests`` checks the last part.
nonisolated struct SimulationScenario: Identifiable, Sendable {
    enum Group: String, CaseIterable, Sendable {
        case trip = "Whole trip"
        case walking = "Walking"
        case boarding = "Boarding"
        case riding = "Riding"
        case changing = "Changing"
        case bikes = "Bike and funicular"
        case app = "Location and app"
        case open = "Not handled yet"
    }

    let id: String
    let group: Group
    let title: String
    let summary: String
    let trip: SimulatedTrip
    var events: [SimulationEvent] = []
    let expects: [SimulationMoment]

    /// Skips ahead to this moment when it is started, to see it at once.
    var opensAt: SimulationMoment?
    var usesLocation = true
    /// Takes a new route when one is offered. Off where the script decides.
    var takesOffers = true
}

/// Something that happens during a scenario. Events happen one after another.
nonisolated struct SimulationEvent: Sendable {
    enum Trigger: Hashable, Sendable {
        /// Seconds after a phase began.
        case phase(NavigationState.Phase, after: TimeInterval)
        /// Metres walked since the walk began.
        case walked(Double)
        /// Seconds before the ride to board really leaves.
        case departure(in: TimeInterval)
        /// Seconds before the ride, walk or bike ride under way ends.
        case end(in: TimeInterval)
        /// Stops left on board, once the vehicle has left the one before.
        case stopsLeft(Int)
        /// Seconds after a problem came up.
        case problem(after: TimeInterval)
        /// Seconds after the event before this one.
        case next(after: TimeInterval)
    }

    let trigger: Trigger
    let actions: [SimulationAction]
    /// Shown in the bar until something else happens.
    let remark: String

    init(_ trigger: Trigger, _ remark: String, _ actions: SimulationAction...) {
        self.trigger = trigger
        self.actions = actions
        self.remark = remark
    }
}

nonisolated enum SimulationAction: Sendable {
    // The rider
    /// Walks back for some seconds.
    case turnAround(TimeInterval)
    /// Goes straight on at the next turn, until there is a new path.
    case missTurn
    case walk(speed: Double)
    /// Lets the next ride go without getting on.
    case missRide
    /// Stays on past the stop for this many stops.
    case stayOn(stops: Int)
    /// Gets off this many stops too early, then walks along the line.
    case getOffEarly(stops: Int)
    /// Gets on another line at the same stop, for one stop.
    case boardWrong(SimulatedLine)

    // The world
    /// A vehicle runs late, and live data says so.
    case delay(SimulatedLine, TimeInterval)
    /// A vehicle runs late, but live data does not know.
    case hiddenDelay(SimulatedLine, TimeInterval)
    case platform(SimulatedLine, String)
    case cancel(SimulatedLine)
    case signal(SimulatedLocation.Signal)
    case offline(Bool)
    case fillStation(BikeShareStation)
    case noWaysOut

    // The rider's taps
    case tap(SimulationTap)

    // The app
    case show(SimulationScreen)
    /// Closes the app for some seconds.
    case closeApp(TimeInterval)
    /// Nothing more to see.
    case finish
}

/// Every tap navigation knows. The switch below stops compiling when one is added.
nonisolated enum SimulationTap: String, CaseIterable, Sendable {
    case boarded, gotOff, notOnBoard, tookBike, returnedBike, next, back, take, keep

    init(_ action: NavigationAction) {
        self =
            switch action {
            case .boarded: .boarded
            case .gotOff: .gotOff
            case .notOnBoard: .notOnBoard
            case .tookBike: .tookBike
            case .returnedBike: .returnedBike
            case .next: .next
            case .back: .back
            case .takeAlternative: .take
            case .keepRoute: .keep
            }
    }

    /// Nil when there is nothing to tap.
    func action(in state: NavigationState) -> NavigationAction? {
        switch self {
        case .boarded: .boarded
        case .gotOff: .gotOff
        case .notOnBoard: .notOnBoard
        case .tookBike: .tookBike
        case .returnedBike: .returnedBike
        case .next: .next
        case .back: .back
        case .take: state.problem?.alternative.map { .takeAlternative(id: $0.id) }
        case .keep: state.problem.map { .keepRoute(problemID: $0.id) }
        }
    }
}

nonisolated enum SimulationScreen: String, CaseIterable, Sendable {
    case navigation, bar, allSteps, endQuestion
}
#endif

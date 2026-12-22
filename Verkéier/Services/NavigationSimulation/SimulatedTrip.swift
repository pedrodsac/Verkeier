#if DEBUG || targetEnvironment(simulator)
import Foundation

/// A walk or bike ride the planner would have suggested, with its turns.
nonisolated struct SimulatedWalk: Sendable {
    struct Turn: Sendable {
        let kind: WalkTurn.Kind
        let distance: Double
        let street: String?

        init(_ kind: WalkTurn.Kind, _ distance: Double, _ street: String? = nil) {
            self.kind = kind
            self.distance = distance
            self.street = street
        }
    }

    let origin: LocationPoint
    let destination: LocationPoint
    let path: PathGeometry
    var turns: [Turn] = []
    /// The turns are made up, so the street map is not asked for better ones.
    var isScripted = false

    init(
        from origin: LocationPoint,
        to destination: LocationPoint,
        shape: String,
        turns: [Turn] = [],
        isScripted: Bool = false
    ) {
        let line = (try? ValhallaWalkingRouter.decodePolyline6(shape)) ?? []
        self.init(from: origin, to: destination, line: line, turns: turns)
        self.isScripted = isScripted
    }

    init(from origin: LocationPoint, to destination: LocationPoint, line: [RouteMapCoordinate], turns: [Turn] = []) {
        self.origin = origin
        self.destination = destination
        self.turns = turns
        path = PathGeometry(line.count >= 2 ? line : [RouteMapCoordinate(origin), RouteMapCoordinate(destination)])
    }

    /// The rest of the walk from a place on it or near it.
    func path(from start: LocationPoint) -> PathGeometry { rest(from: RouteMapCoordinate(start)).path }

    /// The rest of the walk as the street map would describe it.
    func guidance(from start: LocationPoint, by transport: GuidedTransport) -> WalkGuidance {
        let (path, skipped) = rest(from: RouteMapCoordinate(start))
        let ahead = turns.filter { $0.distance > skipped + 1 }
        return .init(
            path: path,
            duration: path.length / (transport == .walking ? SimulatedTripBuilder.walkingSpeed : 3.8),
            turns: ahead.enumerated().map { index, turn in
                .init(id: index, kind: turn.kind, distance: turn.distance - skipped, street: turn.street)
            },
            firstStreet: turns.last { $0.distance <= skipped + 1 }?.street,
            destinationSide: nil
        )
    }

    /// `skipped` is how much shorter the rest is. Negative when the way back to
    /// the path is longer than what was walked.
    private func rest(from position: RouteMapCoordinate) -> (path: PathGeometry, skipped: Double) {
        guard let match = path.match(position) else { return (path, 0) }
        let line = path.slice(from: match.along, to: path.length)
        guard let first = line.first else {
            return (PathGeometry([position, RouteMapCoordinate(destination)]), path.length)
        }
        let gap = PathGeometry.meters(from: position, to: first)
        return gap < 3 ? (PathGeometry(line), match.along) : (PathGeometry([position] + line), match.along - gap)
    }
}

/// A made-up trip, and the ways out when something goes wrong.
nonisolated struct SimulatedTrip: Sendable {
    enum Part: Sendable {
        case walk(SimulatedWalk)
        /// `wait` is the least time at the stop before the planned departure.
        case ride(SimulatedLine, from: Int, to: Int, wait: TimeInterval = 60)
        /// The same vehicle goes on under another number.
        case continues(SimulatedLine, to: Int)
        case bike(from: BikeShareStation, to: BikeShareStation, path: SimulatedWalk)
        case funicular(SimulatedWalk)
    }

    let id: String
    var parts: [Part]
    /// Other routes to the same place. The simulated planner offers the ones
    /// that begin where the rider is.
    var waysOut: [[Part]] = []
    /// Lines the trip itself does not use, with their first departure in seconds
    /// after the start of the trip.
    var otherLines: [(line: SimulatedLine, leaves: TimeInterval)] = []
    var otherStations: [BikeShareStation] = []
    /// Platforms by line, at the stop where the rider boards.
    var platforms: [String: String] = [:]

    private var everyPart: [Part] { parts + waysOut.flatMap(\.self) }

    /// Every line once, however many routes use it.
    var lines: [SimulatedLine] {
        let lines =
            everyPart.compactMap { part -> SimulatedLine? in
                switch part {
                case let .ride(line, _, _, _), let .continues(line, _): line
                case .walk, .bike, .funicular: nil
                }
            } + otherLines.map(\.line)
        var seen: Set<String> = []
        return lines.filter { seen.insert($0.id).inserted }
    }

    var walks: [SimulatedWalk] {
        everyPart.compactMap { part in
            switch part {
            case let .walk(walk), let .bike(_, _, walk): walk
            case .ride, .continues, .funicular: nil
            }
        }
    }

    var stations: [BikeShareStation] {
        parts.flatMap { part in
            if case let .bike(pickup, dropoff, _) = part { [pickup, dropoff] } else { [BikeShareStation]() }
        } + otherStations
    }
}
#endif

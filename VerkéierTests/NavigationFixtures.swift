import Foundation
@testable import Verkeier

/// A small made-up city in metres, with one trip through it: a walk, tram T1,
/// a change, bus 211, and a last walk.
enum NavigationFixtures {
    static let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    static func at(_ seconds: TimeInterval) -> Date { anchor.addingTimeInterval(seconds) }

    static func point(_ east: Double, _ north: Double) -> RouteMapCoordinate {
        .init(latitude: 49.61 + north / 111_195, longitude: 6.13 + east / (111_320 * cos(49.61 * .pi / 180)))
    }

    static func place(_ name: String, _ east: Double, _ north: Double) -> LocationPoint {
        let point = point(east, north)
        return .init(name: name, latitude: point.latitude, longitude: point.longitude)
    }

    // MARK: Legs

    static func walk(
        _ id: String,
        _ points: [(Double, Double)],
        from origin: String,
        to destination: String,
        departs: TimeInterval,
        arrives: TimeInterval
    ) -> RoutePlan.Leg {
        .init(
            id: id,
            mode: .walking,
            transportKind: .walking,
            origin: place(origin, points[0].0, points[0].1),
            destination: place(destination, points[points.count - 1].0, points[points.count - 1].1),
            departureTime: at(departs),
            arrivalTime: at(arrives),
            distanceMeters: PathGeometry(points.map { point($0.0, $0.1) }).length,
            mapCoordinates: points.map { point($0.0, $0.1) }
        )
    }

    static func ride(
        _ id: String,
        line: String,
        mode: TransportMode,
        headsign: String,
        stops: [(String, Double, Double)],
        departs: TimeInterval,
        arrives: TimeInterval,
        platform: String? = "1",
        firstSequence: Int = 1,
        isDrawn: Bool = false
    ) -> RoutePlan.Leg {
        var leg = RoutePlan.Leg(
            id: id,
            mode: mode,
            transportKind: .transit,
            routeName: line,
            headsign: headsign,
            tripId: "trip-\(id)",
            stopCount: stops.count - 1,
            origin: place(stops[0].0, stops[0].1, stops[0].2),
            destination: place(stops[stops.count - 1].0, stops[stops.count - 1].1, stops[stops.count - 1].2),
            departureTime: at(departs),
            arrivalTime: at(arrives),
            scheduledDepartureTime: at(departs),
            scheduledArrivalTime: at(arrives),
            mapCoordinates: isDrawn ? drawn(stops) : stops.map { point($0.1, $0.2) },
            platform: platform,
            mapStops: stops.enumerated().map { index, stop in
                .init(id: "visit-\(index)", stopID: stop.0, name: stop.0, coordinate: point(stop.1, stop.2))
            },
            routeShortName: line
        )
        leg.tripInstance = .init(feedGeneration: 1, tripID: "trip-\(id)", serviceDate: "20270115")
        leg.boardingStopSequence = firstSequence
        leg.alightingStopSequence = firstSequence + stops.count - 1
        return leg
    }

    /// A line with a shape in the timetable has more points than stops.
    private static func drawn(_ stops: [(String, Double, Double)]) -> [RouteMapCoordinate] {
        zip(stops, stops.dropFirst()).flatMap { start, end in
            [point(start.1, start.2), point((start.1 + end.1) / 2, (start.2 + end.2) / 2)]
        } + stops.suffix(1).map { point($0.1, $0.2) }
    }

    static let firstWalk = walk(
        "walk-1", [(0, 0), (0, 100), (-200, 100)],
        from: "Rue Renert", to: "Place de Metz", departs: 0, arrives: 300
    )
    static let tramStops: [(String, Double, Double)] = [
        ("Luxembourg, Place de Metz", -200, 100), ("Luxembourg, Hamilius", -800, 100),
        ("Luxembourg, Coque", -1_500, 100), ("Luxembourg, Luxexpo", -2_300, 100),
    ]
    static let tram = ride(
        "tram", line: "T1", mode: .tram, headsign: "Luxembourg, Findel",
        stops: tramStops, departs: 480, arrives: 900
    )
    /// The same tram, on a line that follows its rails.
    static let drawnTram = ride(
        "tram", line: "T1", mode: .tram, headsign: "Luxembourg, Findel",
        stops: tramStops, departs: 480, arrives: 900, isDrawn: true
    )
    static let change = walk(
        "walk-2", [(-2_300, 100), (-2_300, -20)],
        from: "Luxexpo", to: "Luxexpo, Gare routière", departs: 900, arrives: 1_020
    )
    static let bus = ride(
        "bus", line: "211", mode: .bus, headsign: "Echternach, Gare",
        stops: [
            ("Luxexpo, Gare routière", -2_300, -20), ("Kirchberg", -2_300, -800), ("Senningen", -2_300, -1_600),
            ("Op der Gare", -2_300, -2_400),
        ],
        departs: 1_200, arrives: 1_800, platform: "4"
    )
    static let lastWalk = walk(
        "walk-3", [(-2_300, -2_400), (-2_200, -2_400), (-2_200, -2_320)],
        from: "Op der Gare", to: "Rue de Luxembourg", departs: 1_800, arrives: 1_980
    )

    static func option(_ legs: [RoutePlan.Leg], id: String = "route") -> RouteOption {
        .init(
            id: id,
            plan: .init(
                id: id,
                origin: legs[0].origin,
                destination: legs[legs.count - 1].destination,
                expectedTravelTime: nil,
                distanceMeters: nil,
                legs: legs,
                dataSource: .local
            ),
            mapOverlay: nil
        )
    }

    static let route = option([firstWalk, tram, change, bus, lastWalk])

    /// The same route with a leg replaced, as a live refresh returns it.
    static func route(replacing leg: RoutePlan.Leg) -> RouteOption {
        option(route.plan.legs.map { $0.id == leg.id ? leg : $0 })
    }

    static func delayed(
        _ leg: RoutePlan.Leg,
        by delay: TimeInterval,
        platform: String?? = nil,
        status: RouteLegLiveStatus = .live
    ) -> RoutePlan.Leg {
        let departure = leg.scheduledDepartureTime?.addingTimeInterval(delay)
        let arrival = leg.scheduledArrivalTime?.addingTimeInterval(delay)
        return leg.replacingTimes(
            departure: departure,
            arrival: arrival,
            realtimeDeparture: .some(departure),
            realtimeArrival: .some(arrival),
            platform: platform,
            liveStatus: status
        )
    }

    // MARK: Paths

    /// A path with a turn at every corner.
    static func guidance(_ points: [RouteMapCoordinate], street: String? = nil) -> WalkGuidance {
        let path = PathGeometry(points)
        var turns: [WalkTurn] = []
        for index in points.indices.dropFirst().dropLast() {
            let before = path.bearing(at: path.distances[index] - 2, over: 1) ?? 0
            let after = path.bearing(at: path.distances[index] + 1, over: 1) ?? 0
            let angle = (after - before + 540).truncatingRemainder(dividingBy: 360) - 180
            guard abs(angle) > 30 else { continue }
            turns.append(
                .init(
                    id: turns.count,
                    kind: angle < 0 ? .left : .right,
                    distance: path.distances[index],
                    street: street
                )
            )
        }
        return .init(
            path: path,
            duration: path.length / 1.2,
            turns: turns,
            firstStreet: street,
            destinationSide: .right
        )
    }
}

/// Plays a trip second by second against the engine.
struct NavigationPlayer {
    private(set) var state: NavigationState
    private(set) var now: Date
    private(set) var alerts: [NavigationAlert] = []
    private(set) var searches: [NavigationSearch] = []
    private(set) var loads = 0
    private(set) var lastLoad: LocationPoint?
    private(set) var isFinished = false
    /// Every phase the trip went through, as "1 waiting".
    private(set) var phases: [String] = []
    var accuracy = 8.0
    /// Answers path requests. Nil leaves them open.
    var paths: ((LocationPoint, LocationPoint) -> WalkGuidance?)?
    var answersPaths = true

    init(_ option: RouteOption = NavigationFixtures.route, at start: TimeInterval = 0) {
        now = NavigationFixtures.at(start)
        let result = NavigationEngine.start(option, at: now)!
        state = result.state
        phases = []
        perform(result.effects)
        note()
    }

    init(resuming saved: NavigationState, at time: TimeInterval) throws {
        now = NavigationFixtures.at(time)
        struct Expired: Error {}
        guard let result = NavigationEngine.resume(saved, at: now) else { throw Expired() }
        state = result.state
        perform(result.effects)
        note()
    }

    mutating func send(_ event: NavigationEvent) {
        let result = NavigationEngine.reduce(state, event, at: now)
        state = result.state
        note()
        perform(result.effects)
    }

    private mutating func note() {
        let phase = "\(state.stepIndex) \(state.phase.rawValue)"
        if phases.last != phase { phases.append(phase) }
    }

    private mutating func perform(_ effects: [NavigationEffect]) {
        for effect in effects {
            switch effect {
            case let .loadPath(origin, destination, _, number):
                loads += 1
                lastLoad = origin
                guard answersPaths else { continue }
                let guidance = paths.map { $0(origin, destination) } ?? planned(from: origin, to: destination)
                send(.path(guidance, number: number))
            case let .search(search): searches.append(search)
            case let .alert(alert): alerts.append(alert)
            case .finish: isFinished = true
            }
        }
    }

    /// The planned walk to a place, joined from wherever the rider is.
    private func planned(from origin: LocationPoint, to destination: LocationPoint) -> WalkGuidance? {
        let goal = RouteMapCoordinate(destination)
        let start = RouteMapCoordinate(origin)
        for case let .walk(walk) in state.trip.steps where RouteMapCoordinate(walk.destination) == goal {
            let line = PathGeometry(walk.plannedPath)
            guard let match = line.match(start) else { continue }
            let rest = line.slice(from: match.along, to: line.length)
            return NavigationFixtures.guidance(match.offset < 3 ? rest : [start] + rest)
        }
        return NavigationFixtures.guidance([start, goal])
    }

    // MARK: Moving

    /// Moves in a straight line, one position each second.
    mutating func move(
        from start: (Double, Double),
        to end: (Double, Double),
        speed: Double,
        reportsSpeed: Bool = true
    ) {
        let length = ((end.0 - start.0) * (end.0 - start.0) + (end.1 - start.1) * (end.1 - start.1)).squareRoot()
        let course = (atan2(end.0 - start.0, end.1 - start.1) * 180 / .pi + 360)
            .truncatingRemainder(dividingBy: 360)
        var travelled = 0.0
        while travelled < length {
            travelled = min(length, travelled + speed)
            let share = travelled / length
            fix(
                (start.0 + (end.0 - start.0) * share, start.1 + (end.1 - start.1) * share),
                speed: reportsSpeed ? speed : nil,
                course: reportsSpeed ? course : nil
            )
        }
    }

    mutating func fix(_ position: (Double, Double), speed: Double? = 0, course: Double? = nil) {
        now += 1
        let point = NavigationFixtures.point(position.0, position.1)
        send(
            .location(
                .init(
                    latitude: point.latitude,
                    longitude: point.longitude,
                    accuracy: accuracy,
                    speed: speed,
                    course: course,
                    time: now
                )
            )
        )
        send(.tick)
    }

    /// Stands still until a time.
    mutating func stand(at position: (Double, Double), until time: TimeInterval) {
        while now < NavigationFixtures.at(time) { fix(position) }
    }

    /// Lets time pass without any position.
    mutating func wait(until time: TimeInterval) {
        while now < NavigationFixtures.at(time) {
            now += 1
            send(.tick)
        }
    }

    /// The walk to the first stop.
    mutating func walkToTram() {
        move(from: (0, 0), to: (0, 100), speed: 1.4)
        move(from: (0, 100), to: (-180, 100), speed: 1.4)
    }

    /// On board of T1, a little after the first stop.
    mutating func boardTram() {
        walkToTram()
        stand(at: (-200, 100), until: 480)
        move(from: (-200, 100), to: (-500, 100), speed: 12)
    }
}

#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Turns made-up trips into routes like the planner's, with times.
///
/// Every line runs every ten minutes. The planned trip decides when run 0
/// leaves, so a later run is found the way a real planner finds it.
nonisolated struct SimulatedTripBuilder: Sendable {
    static let headway: TimeInterval = 10 * 60
    static let walkingSpeed = 1.15
    static let serviceDate = "20261222"

    let trip: SimulatedTrip
    let start: Date
    /// When run 0 of each line leaves its first stop.
    private(set) var timetable: [String: Date] = [:]
    private(set) var option: RouteOption

    init(trip: SimulatedTrip, start: Date) {
        self.trip = trip
        self.start = start
        for other in trip.otherLines {
            timetable[other.line.id] = Self.nextMinute(start.addingTimeInterval(other.leaves))
        }
        option = Self.empty
        var clock = start
        var legs: [RoutePlan.Leg] = []
        for (index, part) in trip.parts.enumerated() {
            if case let .ride(line, from, _, wait) = part {
                let departure = Self.nextMinute(clock.addingTimeInterval(wait))
                timetable[line.id] = departure.addingTimeInterval(-line.stops[from].after)
            } else if case let .continues(line, _) = part {
                timetable[line.id] = clock
            }
            if let leg = leg(for: part, id: "\(index)", clock: &clock, after: legs.last, from: nil, notBefore: 0) {
                legs.append(leg)
            }
        }
        option = Self.option(legs, id: trip.id)
    }

    private static let empty = option([], id: "")

    private static func nextMinute(_ date: Date) -> Date {
        .init(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60)
    }

    func line(_ id: String) -> SimulatedLine? {
        trip.lines.first { $0.id == id }
    }

    /// When a run leaves its first stop, without any delay.
    func departure(of run: SimulatedRun) -> Date? {
        timetable[run.lineID]?.addingTimeInterval(Double(run.number) * Self.headway)
    }

    // MARK: Ways out

    /// Routes from a place at a time, each also with the run after the first.
    func waysOut(from origin: LocationPoint, at departure: Date) -> [RouteOption] {
        var options: [RouteOption] = []
        for (index, parts) in trip.waysOut.enumerated() {
            guard let first = parts.first, isNear(origin, startOf: first) else { continue }
            for later in 0..<3 {
                var clock = departure
                var legs: [RoutePlan.Leg] = []
                for (part, value) in parts.enumerated() {
                    let leg = leg(
                        for: value,
                        id: "way\(index)-\(later)-\(part)",
                        clock: &clock,
                        after: legs.last,
                        from: part == 0 ? origin : nil,
                        // Only the first ride of a route is worth waiting for.
                        notBefore: legs.contains { $0.transportKind == .transit } ? 0 : later
                    )
                    if let leg { legs.append(leg) }
                }
                guard !legs.isEmpty else { continue }
                options.append(
                    Self.option(legs, id: "\(trip.id)-way\(index)-\(later)-\(Int(departure.timeIntervalSince(start)))")
                )
                if !legs.contains(where: { $0.transportKind == .transit }) { break }
            }
        }
        return options
    }

    private func isNear(_ origin: LocationPoint, startOf part: SimulatedTrip.Part) -> Bool {
        let position = RouteMapCoordinate(origin)
        switch part {
        case let .walk(walk):
            // Far enough for a rider who has left the path.
            return walk.path.match(position).map { $0.offset < 150 } ?? false
        case let .ride(line, from, _, _):
            return PathGeometry.meters(from: position, to: line.stops[from].coordinate) < 60
        case .continues, .bike, .funicular: return false
        }
    }

    // MARK: Legs

    private func leg(
        for part: SimulatedTrip.Part,
        id: String,
        clock: inout Date,
        after previous: RoutePlan.Leg?,
        from origin: LocationPoint?,
        notBefore later: Int
    ) -> RoutePlan.Leg? {
        switch part {
        case let .walk(walk):
            let path = origin.map(walk.path(from:)) ?? walk.path
            // Already there.
            if origin != nil, path.length < 30 { return nil }
            defer { clock += path.length / Self.walkingSpeed }
            return .init(
                id: "walk-\(id)",
                mode: .walking,
                transportKind: .walking,
                origin: origin ?? walk.origin,
                destination: walk.destination,
                departureTime: clock,
                arrivalTime: clock.addingTimeInterval(path.length / Self.walkingSpeed),
                distanceMeters: path.length,
                mapCoordinates: path.coordinates
            )
        case let .funicular(ride):
            // One minute to board, one to ride. It has no timetable.
            defer { clock += 120 }
            return .init(
                id: "funicular-\(id)",
                mode: .funicular,
                transportKind: .transit,
                routeName: "Funicular",
                origin: ride.origin,
                destination: ride.destination,
                departureTime: clock,
                arrivalTime: clock.addingTimeInterval(120),
                mapCoordinates: ride.path.coordinates
            )
        case let .bike(pickup, dropoff, ride):
            let duration = ride.path.length / 3.8
            defer { clock += duration }
            return .init(
                id: "bike-\(id)",
                mode: .bicycle,
                transportKind: .bikeShare,
                routeName: "vel’OH!",
                origin: pickup.location,
                destination: dropoff.location,
                departureTime: clock,
                arrivalTime: clock.addingTimeInterval(duration),
                distanceMeters: ride.path.length,
                mapCoordinates: ride.path.coordinates,
                bikeShareDetails: .init(pickupStation: pickup, returnStation: dropoff, isAvailabilityWarning: false)
            )
        case let .ride(line, from, to, _):
            guard let first = timetable[line.id]?.addingTimeInterval(line.stops[from].after) else { return nil }
            let number = max(0, Int((clock.timeIntervalSince(first) / Self.headway).rounded(.up))) + later
            return ride(line, number: number, from: from, to: to, clock: &clock)
        case let .continues(line, to):
            let number = previous.flatMap { SimulatedRun(tripID: $0.tripId)?.number } ?? 0
            var leg = ride(line, number: number, from: 0, to: to, clock: &clock)
            leg?.continuesInSeatFromTripID = previous?.tripId
            return leg
        }
    }

    private func ride(_ line: SimulatedLine, number: Int, from: Int, to: Int, clock: inout Date) -> RoutePlan.Leg? {
        let run = SimulatedRun(line, number: number)
        guard let start = departure(of: run) else { return nil }
        let departure = start.addingTimeInterval(line.stops[from].after)
        let arrival = start.addingTimeInterval(line.stops[to].after)
        var leg = RoutePlan.Leg(
            id: run.tripID,
            mode: line.mode,
            transportKind: .transit,
            routeName: line.name,
            headsign: line.headsign,
            routeId: line.id,
            tripId: run.tripID,
            originStopId: line.stops[from].name,
            destinationStopId: line.stops[to].name,
            stopCount: to - from,
            origin: line.stops[from].point,
            destination: line.stops[to].point,
            departureTime: departure,
            arrivalTime: arrival,
            mapCoordinates: line.path.slice(from: line.along[from], to: line.along[to]),
            platform: trip.platforms[line.id],
            mapStops: line.stops[from...to].map {
                .init(id: "\(run.tripID)-\($0.name)", stopID: nil, name: $0.name, coordinate: $0.coordinate)
            },
            routeShortName: line.name
        )
        leg.tripInstance = .init(feedGeneration: 1, tripID: run.tripID, serviceDate: Self.serviceDate)
        leg.boardingStopSequence = from
        leg.alightingStopSequence = to
        clock = arrival
        return leg
    }

    private static func option(_ legs: [RoutePlan.Leg], id: String) -> RouteOption {
        let nowhere = LocationPoint(latitude: 0, longitude: 0)
        return .init(
            id: "simulated-\(id)",
            plan: .init(
                id: "simulated-\(id)",
                origin: legs.first?.origin ?? nowhere,
                destination: legs.last?.destination ?? nowhere,
                expectedTravelTime: nil,
                distanceMeters: nil,
                legs: legs,
                dataSource: .mock
            ),
            mapOverlay: nil
        )
    }
}
#endif

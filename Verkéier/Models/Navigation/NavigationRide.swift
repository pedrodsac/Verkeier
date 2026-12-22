import Foundation

/// A stop of the ride being followed.
nonisolated struct NavigationRideStop: Codable, Hashable, Sendable {
    let name: String
    let coordinate: RouteMapCoordinate
    /// Metres from where the rider boards.
    let along: Double
    /// Which leg of a joined ride reaches this stop.
    let legIndex: Int
    /// Live time when known, timetable time otherwise.
    var time: Date?
}

/// One vehicle the rider sits in, from boarding to getting off. A bus that
/// changes its number on the way is still one ride with several legs.
nonisolated struct NavigationRide: Codable, Hashable, Sendable {
    /// Each leg continues in the same vehicle. Never empty.
    private(set) var legs: [RoutePlan.Leg]
    let path: PathGeometry
    /// From the boarding stop to the stop where the rider gets off.
    private(set) var stops: [NavigationRideStop]
    /// Where the vehicle goes after that, once the run's details are loaded.
    private(set) var onwardStops: [NavigationRideStop] = []
    private(set) var onwardPath: PathGeometry?
    /// Stops after the planned one, once the rider stayed on. Legs do not know them.
    private var extraStops: Int?
    /// When the vehicle's stop times were last read.
    private(set) var detailsDate: Date?

    init?(legs: [RoutePlan.Leg]) {
        guard !legs.isEmpty else { return nil }
        self.legs = legs
        var coordinates: [RouteMapCoordinate] = []
        for leg in legs {
            let line =
                leg.mapCoordinates.count >= 2
                ? leg.mapCoordinates
                : leg.mapStops?.map(\.coordinate) ?? [
                    RouteMapCoordinate(leg.origin), RouteMapCoordinate(leg.destination),
                ]
            coordinates += line.filter { $0 != coordinates.last }
        }
        path = PathGeometry(coordinates)
        stops = Self.stops(of: legs, on: path)
    }

    private static func stops(of legs: [RoutePlan.Leg], on path: PathGeometry) -> [NavigationRideStop] {
        var stops: [NavigationRideStop] = []
        var along = 0.0
        for (legIndex, leg) in legs.enumerated() {
            let visits =
                leg.mapStops.flatMap { $0.count >= 2 ? $0.map { ($0.name, $0.coordinate) } : nil }
                ?? [
                    (leg.origin.name ?? "", RouteMapCoordinate(leg.origin)),
                    (leg.destination.name ?? "", RouteMapCoordinate(leg.destination)),
                ]
            for (index, visit) in visits.enumerated() {
                // The stop where the number changes ends one leg and starts the next.
                if legIndex > 0, index == 0 { continue }
                let isLast = legIndex == legs.count - 1 && index == visits.count - 1
                let isFirst = stops.isEmpty
                let match = path.match(visit.1, after: .init(along: along, backtrack: 0, jumpPenalty: 0.05))
                along = isFirst ? 0 : isLast ? path.length : max(along, match?.along ?? along)
                let time: Date? = isFirst ? leg.departureTime : index == visits.count - 1 ? leg.arrivalTime : nil
                stops.append(
                    .init(
                        name: visit.0.stationDisplayName(hidingLocality: leg.mode == .tram),
                        coordinate: visit.1,
                        along: along,
                        legIndex: legIndex,
                        time: time
                    )
                )
            }
        }
        return stops
    }
}

// MARK: - Reading

nonisolated extension NavigationRide {
    var firstLeg: RoutePlan.Leg { legs[0] }
    var lastLeg: RoutePlan.Leg { legs[legs.count - 1] }
    var mode: TransportMode { firstLeg.mode }

    /// The line on the vehicle when the rider boards.
    var lineName: String { firstLeg.navigationLineName }

    var boardingStop: NavigationRideStop { stops[0] }
    var alightingStop: NavigationRideStop { stops[stops.count - 1] }
    var departure: Date? { firstLeg.departureTime }
    var arrival: Date? { extraStops == nil ? lastLeg.arrivalTime : alightingStop.time ?? lastLeg.arrivalTime }
    var isCancelled: Bool { legs.contains { $0.liveStatus == .cancelled } }

    /// The line follows streets or rails. Without a shape in the timetable it goes
    /// straight from stop to stop, and the vehicle can be far away from it.
    var hasDrawnLine: Bool { path.coordinates.count > stops.count }

    /// The station funicular runs all day without a timetable.
    var isUnscheduled: Bool { firstLeg.mode == .funicular && firstLeg.tripInstance == nil }

    /// A delay or an on-time report came from live data, not the timetable.
    var hasLiveDeparture: Bool { firstLeg.realtimeDepartureTime != nil }

    /// Live data says the vehicle has already left the boarding stop.
    var hasReportedDeparture: Bool { firstLeg.departureTimingSource == .observed }

    var delayMinutes: Int {
        guard let live = firstLeg.realtimeDepartureTime, let planned = firstLeg.scheduledDepartureTime else { return 0 }
        return Int((live.timeIntervalSince(planned) / 60).rounded())
    }

    /// How many stops are left, counting the one where the rider gets off.
    func stopsLeft(afterPassing index: Int) -> Int { max(0, stops.count - 1 - index) }

    /// The stop where the number changes next, if it is still ahead.
    func numberChange(after index: Int) -> (stopIndex: Int, leg: RoutePlan.Leg)? {
        for stopIndex in stops.indices where stopIndex > index && stopIndex < stops.count - 1 {
            let leg = stops[stopIndex].legIndex
            if stops[stopIndex + 1].legIndex > leg { return (stopIndex, legs[leg + 1]) }
        }
        return nil
    }

    /// The leg the vehicle runs as after passing a stop.
    func leg(afterPassing index: Int) -> RoutePlan.Leg {
        legs[stops[min(index + 1, stops.count - 1)].legIndex]
    }

    /// The last stop whose time has passed, for rides without a usable position.
    /// Never the last stop: only the rider or a position can say they got off.
    func stopPassed(at now: Date, margin: TimeInterval) -> Int {
        guard stops.count > 2, let start = departure, let end = arrival, end > start else { return 0 }
        var passed = 0
        for index in 0..<(stops.count - 1) {
            let share = path.length > 0 ? stops[index].along / path.length : 0
            let time = stops[index].time ?? start.addingTimeInterval(end.timeIntervalSince(start) * share)
            if now >= time.addingTimeInterval(margin) { passed = index }
        }
        return passed
    }
}

// MARK: - Updating

nonisolated extension NavigationRide {
    /// Takes the live times of a refreshed route. Legs keep their place.
    mutating func update(with refreshed: [String: RoutePlan.Leg], passedStop: Int = 0, at now: Date) {
        legs = legs.map { refreshed[$0.id] ?? $0 }
        alignStops(after: passedStop, at: now)
    }

    /// Adds the times of every stop, and where the vehicle goes after the rider's.
    mutating func update(with details: NavigationRideDetails, passedStop: Int = 0, at now: Date) {
        guard details.stopTimes.count == stops.count else { return }
        for index in stops.indices { stops[index].time = details.stopTimes[index] ?? stops[index].time }
        onwardStops = details.onwardStops
        onwardPath = details.onwardPath
        detailsDate = now
        alignStops(after: passedStop, at: now)
    }

    /// The legs and the stops get their times from different requests. Stops move
    /// along with the end of their leg, so one list never shows two delays.
    private mutating func alignStops(after passed: Int, at now: Date) {
        guard stops.count >= 2 else { return }
        stops[0].time = departure
        for (legIndex, leg) in legs.enumerated() {
            let last = stops.lastIndex { $0.legIndex == legIndex } ?? 0
            let end = legIndex == legs.count - 1 ? last - (extraStops ?? 0) : last
            guard end > passed, let arrival = leg.arrivalTime else { continue }
            let shift = stops[end].time.map { arrival.timeIntervalSince($0) } ?? 0
            for index in 1..<max(1, end) where stops[index].legIndex == legIndex {
                guard let time = stops[index].time else { continue }
                // A stop that was passed keeps its time, unless that is still to come.
                if index <= passed, shift >= 0 || time <= now { continue }
                let earliest = stops[index - 1].time ?? .distantPast
                stops[index].time = min(arrival, max(earliest, time.addingTimeInterval(shift)))
            }
            stops[end].time = arrival
        }
    }

    /// Moves the end of the ride to a later stop, after the rider stayed on.
    func extended(toOnwardStop index: Int) -> NavigationRide {
        guard onwardStops.indices.contains(index) else { return self }
        var ride = self
        ride.stops += onwardStops[...index].map { stop in
            .init(
                name: stop.name,
                coordinate: stop.coordinate,
                along: path.length + stop.along,
                legIndex: legs.count - 1,
                time: stop.time
            )
        }
        ride.extraStops = index + 1
        ride.onwardStops = []
        ride.onwardPath = nil
        return NavigationRide(ride, path: PathGeometry(path.coordinates + (onwardPath?.coordinates ?? [])))
    }

    private init(_ ride: NavigationRide, path: PathGeometry) {
        legs = ride.legs
        stops = ride.stops
        extraStops = ride.extraStops
        self.path = path
    }
}

/// What the run's live details add to a ride.
nonisolated struct NavigationRideDetails: Hashable, Sendable {
    /// One per stop of the ride, in order.
    let stopTimes: [Date?]
    /// Later stops of the same vehicle, measured from the rider's last stop.
    let onwardStops: [NavigationRideStop]
    let onwardPath: PathGeometry?
}

nonisolated extension RoutePlan.Leg {
    /// What the rider reads on the vehicle, such as "T1", "211" or "RB".
    var navigationLineName: String {
        let name = routeShortName ?? routeName ?? ""
        return name.isEmpty ? mode.displayName : name
    }

    /// The direction as it reads inside a sentence.
    var navigationDirection: String? {
        guard let name = headsign?.stationDisplayName(hidingLocality: mode == .tram), !name.isEmpty else { return nil }
        return name
    }
}

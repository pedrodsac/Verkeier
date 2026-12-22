#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Everything around the rider that a script can change: how late vehicles are,
/// what live data says about them, platforms, bikes and the connection.
@MainActor
final class SimulatedWorld {
    struct Run {
        /// How late the vehicle really is.
        var delay: TimeInterval = 0
        /// How late live data says it is.
        var reported: TimeInterval = 0
        var isCancelled = false
        var platform: String?
    }

    let builder: SimulatedTripBuilder
    var stations: [BikeShareStation]
    var isOffline = false
    var hasWaysOut = true
    /// Real seconds until a search answers, so its message can be read.
    var searchTime: Duration = .zero

    private var runs: [SimulatedRun: Run] = [:]

    init(builder: SimulatedTripBuilder) {
        self.builder = builder
        stations = builder.trip.stations
    }

    /// A bus that changes its number stays the same bus.
    private func vehicle(of run: SimulatedRun) -> SimulatedRun {
        var previous: SimulatedLine?
        for part in builder.trip.parts {
            if case let .continues(line, _) = part, line.id == run.lineID, let previous {
                return SimulatedRun(previous, number: run.number)
            }
            if case let .ride(line, _, _, _) = part { previous = line }
        }
        return run
    }

    subscript(run: SimulatedRun) -> Run {
        get { runs[vehicle(of: run)] ?? .init() }
        set { runs[vehicle(of: run)] = newValue }
    }

    // MARK: Boarding

    /// The lines a vehicle continues as after its last stop.
    func continuations(of lineID: String) -> [SimulatedLine] {
        var lines: [SimulatedLine] = []
        var isOnVehicle = false
        for part in builder.trip.parts {
            switch part {
            case let .ride(line, _, _, _): isOnVehicle = line.id == lineID
            case let .continues(line, _) where isOnVehicle: lines.append(line)
            case .walk, .bike, .funicular, .continues: isOnVehicle = false
            }
        }
        return lines
    }

    func departure(of run: SimulatedRun, from stop: Int) -> Date? {
        guard let line = builder.line(run.lineID), let start = builder.departure(of: run) else { return nil }
        return start.addingTimeInterval(line.stops[stop].after + self[run].delay)
    }

    // MARK: Answers

    /// Live times for a route. Nil without a connection.
    func refreshed(_ option: RouteOption) -> RouteOption? {
        guard !isOffline else { return nil }
        return option.replacingLegs(option.plan.legs.map(refreshed))
    }

    private func refreshed(_ leg: RoutePlan.Leg) -> RoutePlan.Leg {
        guard let run = SimulatedRun(tripID: leg.tripId) else { return leg }
        let live = self[run]
        let departure = leg.scheduledDepartureTime?.addingTimeInterval(live.reported)
        let arrival = leg.scheduledArrivalTime?.addingTimeInterval(live.reported)
        return leg.replacingTimes(
            departure: departure,
            arrival: arrival,
            realtimeDeparture: .some(departure),
            realtimeArrival: .some(arrival),
            platform: live.platform.map { .some($0) },
            delayMinutes: .some(Int((live.reported / 60).rounded())),
            liveStatus: live.isCancelled ? .cancelled : live.reported >= 60 ? .delayed : .live
        )
    }

    func details(for selection: TripDetailSelection) -> TripDetailSnapshot? {
        guard !isOffline, var snapshot = snapshot(of: selection.instance) else { return nil }
        snapshot.continuations = selection.continuingRides.compactMap { ride in
            self.snapshot(of: ride.instance).map { .init(selection: ride, snapshot: $0) }
        }
        return snapshot
    }

    private func snapshot(of instance: TripRunIdentity) -> TripDetailSnapshot? {
        guard let run = SimulatedRun(tripID: instance.tripID), let line = builder.line(run.lineID),
            let start = builder.departure(of: run)
        else { return nil }
        let live = self[run]
        let stops = line.stops.enumerated().map { index, stop in
            let time = start.addingTimeInterval(stop.after)
            let timing = TripStopTiming(
                scheduled: time,
                realtime: time.addingTimeInterval(live.reported),
                isHistoricalReport: false,
                observedAt: nil,
                isCancelled: live.isCancelled
            )
            return TripStopEntry(
                sequence: index,
                stop: .init(
                    id: stop.name,
                    name: stop.name,
                    location: stop.point,
                    modes: [line.mode],
                    dataSource: .mock
                ),
                arrival: timing,
                departure: timing,
                platform: nil
            )
        }
        return .init(
            instance: instance,
            stops: stops,
            mapOverlay: .init(
                segments: [.init(id: "full-run", mode: line.mode, coordinates: line.path.coordinates)],
                stopMarkers: []
            ),
            isApproximateRoute: false,
            liveDataAvailable: true,
            isCancelled: live.isCancelled,
            fetchedAt: start
        )
    }

    func waysOut(from origin: LocationPoint, at departure: Date) -> [RouteOption] {
        guard hasWaysOut else { return [] }
        return builder.waysOut(from: origin, at: departure).map { refreshed($0) ?? $0 }
    }

    /// The next runs of a line at a stop, from the timetable.
    func laterDepartures(at stopName: String, after date: Date, limit: Int) -> [OfflineScheduleDeparture] {
        builder.trip.lines.flatMap { line -> [OfflineScheduleDeparture] in
            guard let stop = line.stops.first(where: { $0.name == stopName }) else { return [] }
            return (0..<20).compactMap { number in
                let run = SimulatedRun(line, number: number)
                guard let time = builder.departure(of: run)?.addingTimeInterval(stop.after), time >= date else {
                    return nil
                }
                return .init(
                    id: run.tripID,
                    lineName: line.name,
                    destination: line.headsign,
                    departureDate: time,
                    platform: nil,
                    mode: line.mode
                )
            }
        }
        .sorted { $0.departureDate < $1.departureDate }
        .prefix(limit).map(\.self)
    }

    /// Without a street map: along a walk of the trip, or straight ahead.
    func plannedPath(
        from origin: LocationPoint,
        to destination: LocationPoint,
        by transport: GuidedTransport
    ) -> (guidance: WalkGuidance, isScripted: Bool) {
        let goal = RouteMapCoordinate(destination)
        let start = RouteMapCoordinate(origin)
        let walks = builder.trip.walks.compactMap { walk -> (walk: SimulatedWalk, offset: Double)? in
            guard PathGeometry.meters(from: RouteMapCoordinate(walk.destination), to: goal) < 5,
                let match = walk.path.match(start), match.offset < 400
            else { return nil }
            return (walk, match.offset)
        }
        guard let walk = walks.min(by: { $0.offset < $1.offset })?.walk else {
            let line = SimulatedWalk(from: origin, to: destination, line: [])
            return (line.guidance(from: origin, by: transport), false)
        }
        return (walk.guidance(from: origin, by: transport), walk.isScripted)
    }
}
#endif

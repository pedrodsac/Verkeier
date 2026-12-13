import Foundation

/// A route the rider started. It stays pinned above the main sheet, keeps its
/// transit legs current with live data, and ends after the final arrival.
nonisolated struct ActiveRoute: Codable, Hashable, Sendable {
    /// How long a route stays pinned after its final arrival.
    static let gracePeriod: TimeInterval = 10 * 60
    /// The longest a route without an arrival time stays pinned.
    static let fallbackDuration: TimeInterval = 3 * 60 * 60

    var option: RouteOption
    let originTitle: String
    let destinationTitle: String
    let startedAt: Date
    /// When live data last updated the route; `nil` until the first refresh.
    var lastRefreshedAt: Date?

    var id: String { option.id }

    /// The effective arrival at the destination.
    var finalArrival: Date? { option.arrivalTime }

    /// When the route stops being active on its own.
    var endsAt: Date {
        (finalArrival ?? startedAt.addingTimeInterval(Self.fallbackDuration))
            .addingTimeInterval(Self.gracePeriod)
    }

    func hasEnded(at now: Date) -> Bool {
        now >= endsAt
    }

    /// The transit legs that have not arrived yet at `now`.
    func upcomingTransitLegs(at now: Date) -> [RoutePlan.Leg] {
        option.transitLegs.filter { ($0.arrivalTime ?? .distantFuture) > now }
    }

    /// Any upcoming ride is cancelled or its connection is already missed.
    func hasDisruption(at now: Date) -> Bool {
        upcomingTransitLegs(at: now).contains {
            $0.liveStatus == .cancelled || $0.transferWarning == ActiveRouteRealtimeMapper.connectionMissWarning
        }
    }

    /// What the rider should do next at `now`.
    func currentStep(at now: Date) -> ActiveRouteStep {
        let legs = option.plan.legs
        for (index, leg) in legs.enumerated() {
            if leg.transportKind == .transit {
                if let departure = leg.departureTime, now < departure {
                    return .board(leg, index: index, legCount: legs.count, isDisrupted: hasDisruption(at: now))
                }
                if now < (leg.arrivalTime ?? .distantFuture) {
                    return .ride(leg, index: index, legCount: legs.count, isDisrupted: hasDisruption(at: now))
                }
            } else if now < (leg.arrivalTime ?? .distantFuture) {
                let nextTransit = legs[(index + 1)...].first { $0.transportKind == .transit }
                return .walk(
                    leg,
                    index: index,
                    legCount: legs.count,
                    nextTransit: nextTransit,
                    hasStarted: now >= (leg.departureTime ?? .distantPast),
                    isDisrupted: hasDisruption(at: now)
                )
            }
        }
        var arrival = ActiveRouteStep(
            kind: .arrive,
            legIndex: max(0, legs.count - 1),
            legCount: legs.count,
            title: "Arrived at \(destinationTitle)",
            detail: nil,
            lineName: nil,
            mode: nil,
            stopName: destinationTitle,
            time: finalArrival,
            scheduledTime: option.plan.legs.last?.scheduledArrivalTime,
            delayMinutes: nil,
            isCancelled: false,
            isDisrupted: false
        )
        arrival.instruction = "You have arrived"
        return arrival
    }
}

/// The next instruction of an ``ActiveRoute``, with the time it counts down to.
nonisolated struct ActiveRouteStep: Hashable, Sendable {
    enum Kind: String, Codable, Hashable, Sendable {
        case walk
        case board
        case ride
        case arrive
    }

    let kind: Kind
    /// Position of the step's leg in the plan.
    let legIndex: Int
    let legCount: Int
    /// The instruction, such as "Board 16 at Hamilius".
    let title: String
    /// A supporting line, such as the direction and platform.
    let detail: String?
    let lineName: String?
    let mode: TransportMode?
    let stopName: String
    /// The effective time the step counts down to.
    let time: Date?
    /// The timetabled time for the same event.
    let scheduledTime: Date?
    /// Minutes late at the counted event, when live data reports a delay.
    let delayMinutes: Int?
    let isCancelled: Bool
    /// An upcoming ride is cancelled or a connection is already missed.
    let isDisrupted: Bool
    /// The short line above the place, such as "Toward Luxexpo · Platform 2"
    /// or "Get off at".
    var instruction = ""
    /// Live data predicts the counted time, so it can be shown as on time or late.
    var hasLiveTime = false
    /// For a walk that has not started: when to set off.
    var leaveBy: Date?
    /// The walk step is a ride on a shared bike.
    var isBikeShare = false

    static func board(_ leg: RoutePlan.Leg, index: Int, legCount: Int, isDisrupted: Bool) -> Self {
        let line = lineLabel(for: leg)
        let stop = placeName(leg.origin, hidingLocality: leg.mode == .tram, or: "the stop")
        var details: [String] = []
        if let headsign = headsignName(leg) { details.append("Toward \(headsign)") }
        if let platform = leg.platform, !platform.isEmpty { details.append("Platform \(platform)") }
        var step = Self(
            kind: .board,
            legIndex: index,
            legCount: legCount,
            title: "Board \(line) at \(stop)",
            detail: details.isEmpty ? nil : details.joined(separator: " · "),
            lineName: line,
            mode: leg.mode,
            stopName: stop,
            time: leg.departureTime,
            scheduledTime: leg.scheduledDepartureTime,
            delayMinutes: leg.liveStatus == .cancelled ? nil : leg.delayMinutes,
            isCancelled: leg.liveStatus == .cancelled,
            isDisrupted: isDisrupted
        )
        step.instruction = step.detail ?? "Board at"
        step.hasLiveTime = leg.hasLiveDeparture
        return step
    }

    static func ride(_ leg: RoutePlan.Leg, index: Int, legCount: Int, isDisrupted: Bool) -> Self {
        let line = lineLabel(for: leg)
        let headsign = headsignName(leg).map { " toward \($0)" } ?? ""
        let stop = placeName(leg.destination, hidingLocality: leg.mode == .tram, or: "your stop")
        var step = Self(
            kind: .ride,
            legIndex: index,
            legCount: legCount,
            title: "Get off at \(stop)",
            detail: "\(line)\(headsign)",
            lineName: line,
            mode: leg.mode,
            stopName: stop,
            time: leg.arrivalTime,
            scheduledTime: leg.scheduledArrivalTime,
            delayMinutes: Self.delayMinutes(effective: leg.realtimeArrivalTime, scheduled: leg.scheduledArrivalTime),
            isCancelled: leg.liveStatus == .cancelled,
            isDisrupted: isDisrupted
        )
        step.instruction = stopCount(of: leg).map { "Get off at · \($0) \($0 == 1 ? "stop" : "stops")" } ?? "Get off at"
        step.hasLiveTime = leg.realtimeArrivalTime != nil || leg.hasLiveDeparture
        return step
    }

    static func walk(
        _ leg: RoutePlan.Leg,
        index: Int,
        legCount: Int,
        nextTransit: RoutePlan.Leg?,
        hasStarted: Bool,
        isDisrupted: Bool
    ) -> Self {
        let verb = leg.transportKind == .bikeShare ? "Ride to" : "Walk to"
        let place = placeName(
            leg.destination,
            hidingLocality: nextTransit?.mode == .tram,
            or: nextTransit == nil ? "your destination" : "the stop"
        )
        let detail: String?
        let time: Date?
        let scheduled: Date?
        if let nextTransit {
            let line = lineLabel(for: nextTransit)
            if !hasStarted, let departure = leg.departureTime {
                detail = "Leave by \(departure.formatted(date: .omitted, time: .shortened)) for \(line)"
            } else {
                detail =
                    "\(line) departs \(nextTransit.departureTime?.formatted(date: .omitted, time: .shortened) ?? "soon")"
            }
            time = nextTransit.departureTime
            scheduled = nextTransit.scheduledDepartureTime
        } else {
            detail = leg.arrivalTime.map { "Arrive \($0.formatted(date: .omitted, time: .shortened))" }
            time = leg.arrivalTime
            scheduled = leg.scheduledArrivalTime
        }
        var step = Self(
            kind: .walk,
            legIndex: index,
            legCount: legCount,
            title: "\(verb) \(place)",
            detail: detail,
            lineName: nextTransit.map(lineLabel(for:)),
            mode: nextTransit?.mode,
            stopName: place,
            time: time,
            scheduledTime: scheduled,
            delayMinutes: nextTransit?.liveStatus == .cancelled ? nil : nextTransit?.delayMinutes,
            isCancelled: nextTransit?.liveStatus == .cancelled,
            isDisrupted: isDisrupted
        )
        step.instruction = verb
        step.isBikeShare = leg.transportKind == .bikeShare
        step.hasLiveTime = nextTransit.map(\.hasLiveDeparture) ?? false
        step.leaveBy = hasStarted ? nil : leg.departureTime
        return step
    }

    /// How many stops the ride travels, when the plan knows its stop sequences.
    private static func stopCount(of leg: RoutePlan.Leg) -> Int? {
        if let count = leg.stopCount, count > 0 { return count }
        guard let board = leg.boardingStopSequence, let alight = leg.alightingStopSequence, alight > board else {
            return nil
        }
        return alight - board
    }

    /// The line's public name, or the mode when the line has none.
    static func lineLabel(for leg: RoutePlan.Leg) -> String {
        if let name = leg.routeShortName ?? leg.routeName, !name.isEmpty { return name }
        switch leg.mode {
        case .train: return "Train"
        case .tram: return "Tram"
        case .bus: return "Bus"
        case .funicular: return "Funicular"
        default: return "Transit"
        }
    }

    /// The stop's name as the route timeline shows it: tram stops drop their locality.
    private static func placeName(_ point: LocationPoint, hidingLocality: Bool, or fallback: String) -> String {
        guard let name = point.name, !name.isEmpty else { return fallback }
        return name.stationDisplayName(hidingLocality: hidingLocality)
    }

    private static func headsignName(_ leg: RoutePlan.Leg) -> String? {
        guard let headsign = leg.headsign, !headsign.isEmpty else { return nil }
        return headsign.stationDisplayName(hidingLocality: leg.mode == .tram)
    }

    private static func delayMinutes(effective: Date?, scheduled: Date?) -> Int? {
        guard let effective, let scheduled else { return nil }
        return Int((effective.timeIntervalSince(scheduled) / 60).rounded())
    }
}

extension RoutePlan.Leg {
    /// Live data predicts this ride's departure.
    nonisolated var hasLiveDeparture: Bool {
        realtimeDepartureTime != nil || liveStatus == .live || liveStatus == .delayed
    }
}

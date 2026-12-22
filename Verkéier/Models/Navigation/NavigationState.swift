import Foundation

/// One position from Core Location.
nonisolated struct NavigationFix: Codable, Hashable, Sendable {
    let latitude: Double
    let longitude: Double
    /// Metres. The real position is probably within this distance.
    let accuracy: Double
    /// Metres per second, when known.
    var speed: Double?
    /// Compass degrees of the movement, when known.
    var course: Double?
    let time: Date

    var coordinate: RouteMapCoordinate { .init(latitude: latitude, longitude: longitude) }
    var point: LocationPoint { .init(latitude: latitude, longitude: longitude) }
}

/// Everything navigation knows at one moment. It is saved after every step, so
/// a trip continues after the app was closed.
nonisolated struct NavigationState: Codable, Hashable, Sendable {
    enum Phase: String, Codable, CaseIterable, Sendable {
        case walking, waiting, riding, takingBike, biking, arrived
    }

    enum LocationQuality: String, Codable, Sendable {
        /// No usable position yet.
        case searching
        case good
        case weak
        /// Switched off, or the rider chose to go on without it.
        case off
    }

    /// The path being followed on foot or by bike.
    struct Guide: Codable, Hashable, Sendable {
        var guidance: WalkGuidance?
        /// Counts the paths of this trip, so a late answer or an old alert is
        /// never mistaken for the current one.
        var number = 0
        var isLoading = false
        /// The path was asked for from a real position, not from the plan.
        var startsAtRider = false
        /// The path replaces one the rider has left.
        var isCorrection = false
        var along = 0.0
        var offPathSince: Date?
        var offPathFixes = 0
        var awayFixes = 0
        var isFacingAway = false
    }

    struct Ride: Codable, Hashable, Sendable {
        /// The last stop the vehicle has passed. The boarding stop is 0.
        var passedStop = 0
        /// Metres from the boarding stop. Nil when only the clock is known.
        var along: Double?
        /// When a position last fitted the ride's line.
        var matchDate: Date?
        var fastFixes = 0
        /// When the rider was last at the boarding stop.
        var atStopDate: Date?
        /// Fast positions beyond the stop of the ride before.
        var onwardFixes = 0
        var nearStopSince: Date?
        /// Since when the rider is no faster than on foot, and where that began.
        var slowSince: Date?
        var slowFrom: RouteMapCoordinate?
        /// Fast and far from the ride's line: since when, and the last time.
        var farSince: Date?
        var farDate: Date?
        /// Where the search began after leaving another vehicle.
        var searchedFrom: RouteMapCoordinate?
        /// Time to get ready: the stop is the next one, and close.
        var isStopNear = false
        /// The rider said they are not on this vehicle.
        var isDenied = false
        /// The ride as planned, once the rider stayed on past their stop.
        var plannedRide: NavigationRide?

        var hasStayedOn: Bool { plannedRide != nil }
    }

    struct Bike: Codable, Hashable, Sendable {
        var fastFixes = 0
        var stillSince: Date?
        var stationsDate: Date?
    }

    struct PlatformChange: Codable, Hashable, Sendable {
        let legID: String
        let old: String
        let new: String
        let until: Date
    }

    var trip: NavigationTrip
    var stepIndex = 0
    var phase = Phase.walking
    var phaseStartedAt: Date

    var guide = Guide()
    var ride = Ride()
    var bike = Bike()

    var location = LocationQuality.searching
    var locationChangedAt: Date
    /// The last position good enough to use.
    var fix: NavigationFix?
    /// When any position last arrived, usable or not.
    var fixDate: Date?

    /// When live times were last read, and whether the last attempt failed.
    var liveDate: Date?
    var isLiveFailing = false

    var problem: NavigationProblem?
    /// Problems the rider chose to live with, and how bad they were then.
    var acceptedProblems: [String: TimeInterval] = [:]
    /// The connection that looks lost, and since when.
    var missingLegID: String?
    var missingSince: Date?
    /// The ride the rider says they left, although the position suggests otherwise.
    var leftLegID: String?

    var platformChange: PlatformChange?
    var newPathUntil: Date?
    var sentAlerts: Set<String> = []
    var walkedDistance = 0.0
    /// The last time the rider got closer to the destination.
    var progressDate: Date
    var arrivedAt: Date?
    var isFinished = false

    init(trip: NavigationTrip, now: Date) {
        self.trip = trip
        phaseStartedAt = now
        locationChangedAt = now
        progressDate = now
    }
}

// MARK: - Reading

nonisolated extension NavigationState {
    var step: NavigationStep? {
        trip.steps.indices.contains(stepIndex) ? trip.steps[stepIndex] : nil
    }

    /// The ride being taken, or the next one while walking to it.
    var nextRide: (index: Int, ride: NavigationRide)? { trip.nextRide(from: stepIndex) }

    /// The ride after the one being taken, or the next one while walking.
    var upcomingRide: (index: Int, ride: NavigationRide)? {
        step?.ride == nil ? nextRide : trip.nextRide(from: stepIndex + 1)
    }

    /// The first ride that is not under way. Its platform and time still matter.
    var rideToBoard: (index: Int, ride: NavigationRide)? {
        trip.nextRide(from: phase == .riding ? stepIndex + 1 : stepIndex)
    }

    struct Connection: Hashable, Sendable {
        let stepIndex: Int
        let ride: NavigationRide
        /// When the rider is at the boarding stop.
        let reachedAt: Date
        /// Seconds left there before the ride leaves. Negative when it is lost.
        let spare: TimeInterval
    }

    /// Every ride still to be reached, in order.
    func connections(at now: Date) -> [Connection] { outlook(at: now).connections }

    /// Seconds between reaching the next ride's stop and its departure.
    func spareTime(at now: Date) -> TimeInterval? { connections(at: now).first?.spare }

    /// When the rider reaches the destination, from live times and progress.
    func arrival(at now: Date) -> Date? { arrivedAt ?? outlook(at: now).arrival }

    /// Seconds left of the walk or bike ride under way.
    func remainingDuration(at now: Date) -> TimeInterval {
        switch step {
        case let .walk(walk): guide.guidance?.remainingDuration(from: guide.along) ?? walk.plannedDuration
        case let .bike(bike):
            phase == .biking ? guide.guidance?.remainingDuration(from: guide.along) ?? bike.duration : bike.duration
        case let .ride(ride): max(0, (ride.arrival ?? now).timeIntervalSince(now))
        case nil: 0
        }
    }

    /// Plays the rest of the route forward from now.
    private func outlook(at now: Date) -> (connections: [Connection], arrival: Date?) {
        var clock = now
        var connections: [Connection] = []
        for (index, step) in trip.steps.enumerated() where index >= stepIndex {
            switch step {
            case let .walk(walk):
                clock += index == stepIndex ? remainingDuration(at: now) : walk.plannedDuration
            case let .bike(bike):
                clock += index == stepIndex ? remainingDuration(at: now) : bike.duration
            case let .ride(ride):
                guard let departure = ride.departure, let arrival = ride.arrival else { return (connections, nil) }
                if ride.isUnscheduled {
                    clock += arrival.timeIntervalSince(departure)
                    continue
                }
                if index > stepIndex {
                    connections.append(
                        .init(
                            stepIndex: index,
                            ride: ride,
                            reachedAt: clock,
                            spare: departure.timeIntervalSince(clock)
                        )
                    )
                }
                clock = max(clock, arrival)
            }
        }
        return (connections, clock)
    }
}

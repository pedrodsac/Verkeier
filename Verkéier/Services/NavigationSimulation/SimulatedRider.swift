#if DEBUG || targetEnvironment(simulator)
import Foundation

/// A rider who does what navigation says, unless a script tells them otherwise.
/// They have a place of their own, so navigation can be wrong about them.
@MainActor
final class SimulatedRider {
    private struct Seat {
        let vehicle: SimulatedVehicle
        let plannedExit: Int
        var along = 0.0

        var run: SimulatedRun { vehicle.runs[0] }
    }

    /// Straight on where the path turns.
    private struct Detour {
        let bearing: Double
        let path: PathGeometry
    }

    private(set) var position: RouteMapCoordinate
    /// Metres walked since the current step began.
    private(set) var walked = 0.0

    // What the script wants. Each is forgotten once done.
    var walkingSpeed = 1.4
    var turnsBackUntil: Date?
    var missesTurn = false
    var missesRide = false
    var stopsTooFar = 0
    var stopsTooEarly = 0
    var wrongLine: SimulatedLine?

    private var path: PathGeometry?
    private var along = 0.0
    private var detour: Detour?
    private var seat: Seat?
    private var missedRun: SimulatedRun?
    /// The rest of a ride on foot, after getting off too early.
    private var lineOnFoot: (path: PathGeometry, along: Double, end: Double)?
    private var stepStart: Date?

    init(at position: RouteMapCoordinate) { self.position = position }

    var isOnBoard: Bool { seat != nil }
    /// Doing something the viewer should see slowly.
    var isStraying: Bool { turnsBackUntil != nil || detour != nil || (seat?.along ?? 0) > plannedExitAlong + 1 }

    private var plannedExitAlong: Double { seat.map { $0.vehicle.along(ofStop: $0.plannedExit) } ?? .infinity }

    /// Moves one second on. `state` is nil while the app is closed.
    func move(_ state: NavigationState?, in world: SimulatedWorld, at now: Date) {
        if let start = state?.phaseStartedAt, start != stepStart {
            stepStart = start
            walked = 0
        }
        if seat != nil { return ride(in: world, at: now) }
        guard let state, let step = state.step else { return follow(path, speed: walkingSpeed) }
        switch step {
        case let .walk(walk):
            lineOnFoot = nil
            self.walk(state.guide, to: RouteMapCoordinate(walk.destination), at: now)
        case let .bike(bike): cycle(bike, state: state, at: now)
        case let .ride(ride): wait(for: ride, state: state, in: world, at: now)
        }
    }

    // MARK: On foot

    private func walk(_ guide: NavigationState.Guide, to goal: RouteMapCoordinate, at now: Date) {
        guard let next = guide.guidance?.path else { return }
        walked += walkingSpeed
        if let detour {
            guard next == detour.path || guide.isLoading else {
                self.detour = nil
                return follow(next, speed: walkingSpeed)
            }
            return go(towards: detour.bearing, walkingSpeed)
        }
        if let until = turnsBackUntil {
            guard now >= until else { return follow(next, speed: -walkingSpeed) }
            turnsBackUntil = nil
        }
        if missesTurn, next == path, let turn = guide.guidance?.nextTurn(after: along, tolerance: 0),
            turn.distance - along < walkingSpeed, let bearing = next.bearing(at: along - 12)
        {
            missesTurn = false
            detour = .init(bearing: bearing, path: next)
            return go(towards: bearing, walkingSpeed)
        }
        follow(next, speed: walkingSpeed)
        if along >= next.length { go(to: goal, walkingSpeed) }
    }

    private func follow(_ next: PathGeometry?, speed: Double) {
        guard let next, !next.isEmpty else { return }
        if next != path {
            path = next
            along = next.match(position)?.along ?? 0
        }
        along = min(next.length, max(0, along + speed))
        position = next.coordinate(at: along) ?? position
    }

    private func go(to goal: RouteMapCoordinate, _ speed: Double) {
        let left = PathGeometry.meters(from: position, to: goal)
        guard left > speed else {
            position = goal
            return
        }
        position = PathGeometry([position, goal]).coordinate(at: speed) ?? position
    }

    private func go(towards bearing: Double, _ speed: Double) {
        let angle = bearing * .pi / 180
        position = .init(
            latitude: position.latitude + cos(angle) * speed / 111_195,
            longitude: position.longitude + sin(angle) * speed
                / (111_320 * cos(position.latitude * .pi / 180))
        )
    }

    // MARK: At a stop

    private func wait(for ride: NavigationRide, state: NavigationState, in world: SimulatedWorld, at now: Date) {
        if var line = lineOnFoot {
            line.along = min(line.end, line.along + walkingSpeed)
            position = line.path.coordinate(at: line.along) ?? position
            lineOnFoot = line
            return
        }
        let stop = ride.boardingStop.coordinate
        if ride.isUnscheduled {
            // Half a minute to get on, then down with it.
            guard now.timeIntervalSince(state.phaseStartedAt) > 30 else { return go(to: stop, walkingSpeed) }
            return follow(ride.path, speed: 4)
        }
        let distance = PathGeometry.meters(from: position, to: stop)
        // Farther away, only another route helps.
        if distance > 1, distance < 300 { go(to: stop, walkingSpeed) }
        guard distance < 45 else { return }
        if let wrongLine, boardWrong(wrongLine, in: world, at: now) { return }
        guard let run = SimulatedRun(tripID: ride.firstLeg.tripId), run != missedRun, !world[run].isCancelled,
            let from = ride.firstLeg.boardingStopSequence, let departure = world.departure(of: run, from: from)
        else { return }
        if missesRide {
            guard now >= departure else { return }
            missesRide = false
            missedRun = run
            return
        }
        guard isAtDoor(departure, at: now) else { return }
        board(run, from: from, exit: ride.stops.count - 1, in: world)
    }

    private func isAtDoor(_ departure: Date, at now: Date) -> Bool {
        (-20...10).contains(now.timeIntervalSince(departure))
    }

    private func board(_ run: SimulatedRun, from stop: Int, exit: Int, in world: SimulatedWorld) {
        let vehicle = SimulatedVehicle(
            run: run,
            from: stop,
            continuingAs: world.continuations(of: run.lineID),
            builder: world.builder
        )
        seat = vehicle.map { .init(vehicle: $0, plannedExit: exit) }
    }

    private func boardWrong(_ line: SimulatedLine, in world: SimulatedWorld, at now: Date) -> Bool {
        guard
            let stop = line.stops.firstIndex(where: {
                PathGeometry.meters(from: $0.coordinate, to: position) < 45
            }),
            let run = (0..<10).map({ SimulatedRun(line, number: $0) }).first(where: { run in
                world.departure(of: run, from: stop).map { isAtDoor($0, at: now) } ?? false
            })
        else { return false }
        wrongLine = nil
        board(run, from: stop, exit: 1, in: world)
        return true
    }

    // MARK: On board

    private func ride(in world: SimulatedWorld, at now: Date) {
        guard var seat else { return }
        // A growing delay slows the vehicle down. It never drives back.
        seat.along = max(seat.along, seat.vehicle.along(at: now, delay: world[seat.run].delay))
        position = seat.vehicle.path.coordinate(at: seat.along) ?? position
        self.seat = seat
        let exit = seat.vehicle.along(ofStop: seat.plannedExit - stopsTooEarly + stopsTooFar)
        guard seat.along >= exit - 1 else { return }
        if stopsTooEarly > 0 { lineOnFoot = (seat.vehicle.path, seat.along, plannedExitAlong) }
        stopsTooEarly = 0
        stopsTooFar = 0
        path = nil
        self.seat = nil
    }

    /// "I'm not on this tram": the phone was wrong, the rider got off as planned.
    func isBackAtPlannedStop() {
        guard let seat, seat.along > plannedExitAlong else { return }
        position = seat.vehicle.path.coordinate(at: plannedExitAlong) ?? position
        stopsTooFar = 0
        self.seat = nil
    }

    // MARK: On a bike

    private func cycle(_ bike: NavigationBike, state: NavigationState, at now: Date) {
        // Half a minute to unlock a bike, then away with it.
        guard state.phase == .biking || now.timeIntervalSince(state.phaseStartedAt) > 30 else {
            return go(to: RouteMapCoordinate(bike.pickup.location), walkingSpeed)
        }
        guard let next = state.guide.guidance?.path else { return }
        follow(next, speed: 4.2)
        if along >= next.length { go(to: RouteMapCoordinate(bike.dropoff.location), 4.2) }
    }
}
#endif

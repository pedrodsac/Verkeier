import Foundation

/// Turns the state of a trip into lines, markers and a camera.
nonisolated struct NavigationMapBuilder: Sendable {
    enum CameraMode: Sendable { case following, free, wholeRoute }

    var turnsMap = true

    func map(for state: NavigationState, camera: CameraMode) -> NavigationMapState {
        var map = NavigationMapState(rest: rest(of: state))
        if let line = line(of: state) {
            map.path = .init(id: line.id, mode: line.mode, coordinates: line.path.coordinates)
            map.progress = line.path.length > 0 ? min(1, max(0, line.along / line.path.length)) : 0
            map.turn = turn(in: state)
        }
        map.goal = goal(of: state)
        map.course = state.fix.flatMap { ($0.speed ?? 0) > 0.6 ? $0.course : nil }
        map.camera = self.camera(camera, for: state)
        return map
    }

    // MARK: Lines

    private func line(
        of state: NavigationState
    ) -> (id: String, mode: TransportMode, path: PathGeometry, along: Double)? {
        let trip = state.trip.id.uuidString
        switch state.step {
        case let .walk(walk):
            let path = state.guide.guidance?.path ?? PathGeometry(walk.plannedPath)
            guard !path.isEmpty else { return nil }
            return ("\(trip)-\(state.stepIndex)-\(state.guide.number)", .walking, path, state.guide.along)
        case let .bike(bike):
            let path = state.guide.guidance?.path ?? bike.path
            guard !path.isEmpty else { return nil }
            let along = state.phase == .biking ? state.guide.along : 0
            return ("\(trip)-\(state.stepIndex)-\(state.guide.number)", .bicycle, path, along)
        case let .ride(ride):
            guard !ride.path.isEmpty else { return nil }
            let passed = ride.stops[min(state.ride.passedStop, ride.stops.count - 1)].along
            let along = state.phase == .riding ? state.ride.along ?? passed : 0
            return ("\(trip)-\(state.stepIndex)-\(ride.stops.count)", ride.mode, ride.path, along)
        case nil: return nil
        }
    }

    private func rest(of state: NavigationState) -> RouteMapOverlay {
        var segments: [RouteMapSegment] = []
        var markers: [RouteMapStopMarker] = []
        for (index, step) in state.trip.steps.enumerated() where index >= state.stepIndex {
            let id = "navigation-\(index)"
            let isCurrent = index == state.stepIndex
            switch step {
            case let .walk(walk):
                guard !isCurrent else { continue }
                segments.append(.init(id: id, mode: .walking, coordinates: walk.plannedPath))
            case let .bike(bike):
                guard !isCurrent else { continue }
                segments.append(.init(id: id, mode: .bicycle, coordinates: bike.path.coordinates))
            case let .ride(ride):
                if !isCurrent {
                    segments.append(
                        .init(
                            id: id,
                            mode: ride.mode,
                            coordinates: ride.path.coordinates,
                            routeShortName: ride.lineName
                        )
                    )
                }
                markers += self.markers(of: ride, id: id)
            }
        }
        return RouteMapOverlay(segments: segments, stopMarkers: markers)
    }

    private func markers(of ride: NavigationRide, id: String) -> [RouteMapStopMarker] {
        ride.stops.enumerated().map { index, stop in
            .init(
                id: "\(id):\(index)",
                name: stop.name,
                coordinate: stop.coordinate,
                segmentIDs: [id],
                mode: ride.mode,
                role: index == 0 ? .boarding : index == ride.stops.count - 1 ? .alighting : .intermediate
            )
        }
    }

    /// From a little before the turn to a little after it.
    private func turn(in state: NavigationState) -> [RouteMapCoordinate] {
        guard state.phase == .walking, state.location == .good, let guidance = state.guide.guidance,
            let turn = guidance.turns.first(where: { $0.distance > state.guide.along })
        else { return [] }
        return guidance.path.slice(from: turn.distance - 18, to: turn.distance + 22)
    }

    private func goal(of state: NavigationState) -> NavigationMapState.Goal? {
        let next = state.trip.steps.dropFirst(state.phase == .walking ? state.stepIndex + 1 : state.stepIndex).first
        switch next {
        case let .bike(bike):
            let station = state.phase == .biking ? bike.dropoff : bike.pickup
            return .init(
                coordinate: RouteMapCoordinate(station.location),
                title: station.shortName,
                mode: .bicycle
            )
        // Stops have their own markers.
        case .ride: return nil
        case .walk, nil:
            let destination = state.trip.destination
            return .init(coordinate: RouteMapCoordinate(destination), title: destination.name ?? "", mode: nil)
        }
    }

    // MARK: Camera

    private func camera(_ mode: CameraMode, for state: NavigationState) -> NavigationMapState.Camera {
        switch mode {
        case .free: return .free
        case .wholeRoute: return .fit(remaining(of: state))
        case .following:
            guard let position = position(in: state) else {
                return .fit(line(of: state)?.path.coordinates ?? remaining(of: state))
            }
            return .follow(position, heading: heading(for: state), metersPerPoint: scale(for: state))
        }
    }

    /// Where the rider is. When that is unknown, where the current step happens.
    private func position(in state: NavigationState) -> RouteMapCoordinate? {
        if state.phase == .arrived { return RouteMapCoordinate(state.trip.destination) }
        let isLocated = state.location == .good || state.location == .weak
        if state.phase == .riding, state.ride.along == nil, !isLocated || state.ride.passedStop > 0,
            let line = line(of: state)
        {
            // In a tunnel or without location: the stop the clock has reached.
            return line.path.coordinate(at: line.along)
        }
        if isLocated, let fix = state.fix { return fix.coordinate }
        switch state.phase {
        case .waiting: return state.step?.ride?.boardingStop.coordinate
        case .takingBike: return (state.step?.bike?.pickup.location).map(RouteMapCoordinate.init)
        case .walking, .riding, .biking, .arrived: return nil
        }
    }

    /// Up is where the rider goes. Standing still, it is where the path goes.
    private func heading(for state: NavigationState) -> Double {
        guard turnsMap, state.phase == .walking || state.phase == .biking else { return 0 }
        if let path = state.guide.guidance?.path, let bearing = path.bearing(at: state.guide.along + 2) {
            // A phone's course jumps around at walking speed, the path does not.
            guard state.guide.isFacingAway || state.guide.offPathSince != nil else { return bearing }
        }
        return (state.fix?.speed ?? 0) > 0.8 ? state.fix?.course ?? 0 : 0
    }

    private func scale(for state: NavigationState) -> Double {
        switch state.phase {
        case .walking, .waiting, .takingBike, .arrived: 0.55
        case .biking: 1.4
        // Any wider hides the stops in between.
        case .riding: state.ride.isStopNear ? 2.5 : 3.8
        }
    }

    private func remaining(of state: NavigationState) -> [RouteMapCoordinate] {
        let current = line(of: state).map { $0.path.slice(from: $0.along, to: $0.path.length) } ?? []
        return current + rest(of: state).segments.flatMap(\.coordinates)
    }
}

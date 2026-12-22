import Foundation

/// Taking, riding and returning a shared bike.
nonisolated extension NavigationReducer {
    mutating func takeBike(_ fix: NavigationFix) {
        guard let bike = state.step?.bike else { return }
        let distance = PathGeometry.meters(from: fix.coordinate, to: RouteMapCoordinate(bike.pickup.location))
        guard distance > tuning.bikeTakenDistance, (fix.speed ?? 0) > tuning.bikeTakenSpeed else {
            state.bike.fastFixes = 0
            return
        }
        state.bike.fastFixes += 1
        guard state.bike.fastFixes >= tuning.boardedFixes else { return }
        enter(.biking)
        cycle(fix)
    }

    mutating func cycle(_ fix: NavigationFix) {
        guard let bike = state.step?.bike else { return }
        state.guide.startsAtRider = true
        follow(fix) {
            $0.load(
                from: fix.point,
                to: bike.dropoff.location,
                by: .bicycle,
                startsAtRider: true,
                isCorrection: true
            )
        }
        let distance = PathGeometry.meters(from: fix.coordinate, to: RouteMapCoordinate(bike.dropoff.location))
        if distance <= tuning.bikeReturnRadius, (fix.speed ?? 0) < tuning.bikeStillSpeed {
            state.bike.stillSince = state.bike.stillSince ?? now
        } else {
            state.bike.stillSince = nil
        }
        finishBikeRideIfStill()
    }

    mutating func finishBikeRideIfStill() {
        guard state.phase == .biking, let since = state.bike.stillSince,
            now.timeIntervalSince(since) >= tuning.bikeReturnTime
        else { return }
        advance()
    }

    /// Takes fresh counts of free bikes and docks.
    mutating func receive(_ stations: [BikeShareStation]) {
        guard
            let index = state.trip.steps.indices.first(where: {
                $0 >= state.stepIndex && state.trip.steps[$0].bike != nil
            })
        else { return }
        let byID = Dictionary(stations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        state.trip.updateBike(at: index) {
            $0.pickup = byID[$0.pickup.id] ?? $0.pickup
            $0.dropoff = byID[$0.dropoff.id] ?? $0.dropoff
        }
        state.bike.stationsDate = now
        guard index == state.stepIndex, let bike = state.step?.bike else { return }
        // Only a reported zero counts. An unknown number is not a full station.
        if bike.dropoff.docksAvailable == 0 {
            raiseFullStation(bike)
        } else if state.problem?.kind == .stationFull {
            state.problem = nil
        }
    }
}

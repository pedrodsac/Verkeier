import Foundation
import MobiliteitKit

/// Applies live run timings to a route's legs.
///
/// Transit legs take the live boarding departure and alighting arrival of
/// their run. Walks after a ride move with that ride's arrival. Connections
/// are checked again with the new times. Legs without timings keep their
/// previous values.
nonisolated enum RouteRealtimeMapper {
    /// The leg warning ``RouteOption/status(at:)`` reads as a missed connection.
    static let connectionMissWarning = "Connection miss"
    static let tightTransferWarning = "Tight transfer"

    /// - Parameter timings: Live timings keyed by transit leg id.
    static func apply(_ timings: [String: RouteTripTimings], to option: RouteOption) -> RouteOption {
        var legs = option.plan.legs
        var shift: TimeInterval = 0
        for index in legs.indices {
            let leg = legs[index]
            if leg.transportKind == .transit {
                shift = 0
                guard let run = timings[leg.id], let updated = updatedTransitLeg(leg, run: run) else { continue }
                if let before = leg.arrivalTime, let after = updated.arrivalTime {
                    shift = after.timeIntervalSince(before)
                }
                legs[index] = updated
            } else if shift != 0 {
                // Screens read live times first, so the moved walk carries them.
                let departure = leg.departureTime?.addingTimeInterval(shift)
                let arrival = leg.arrivalTime?.addingTimeInterval(shift)
                legs[index] = leg.replacingTimes(
                    departure: departure,
                    arrival: arrival,
                    realtimeDeparture: .some(departure),
                    realtimeArrival: .some(arrival)
                )
            }
        }
        legs = recheckingConnections(legs)

        let first = legs.first?.departureTime
        let last = legs.last?.arrivalTime
        let elapsed = first.flatMap { departure in last.map { max(0, $0.timeIntervalSince(departure)) } }
        var refreshed = option.replacingLegs(legs, expectedTravelTime: elapsed)
        // The planner's summaries describe the times at search time. Derive
        // everything from the refreshed legs instead.
        refreshed.journeySummary = nil
        refreshed.statusEvidence = nil
        return refreshed
    }

    private static func updatedTransitLeg(_ leg: RoutePlan.Leg, run: RouteTripTimings) -> RoutePlan.Leg? {
        guard let boardSequence = leg.boardingStopSequence, let alightSequence = leg.alightingStopSequence else {
            return nil
        }
        let boarding = run.stop(sequence: boardSequence)
        let alighting = run.stop(sequence: alightSequence)
        let isCancelled =
            run.isCancelled || boarding?.departure?.isCancelled == true || alighting?.arrival?.isCancelled == true
        guard run.liveDataAvailable || isCancelled else { return nil }

        // A stop without a fresh prediction keeps the last one it had.
        let realtimeDeparture = boarding?.departure?.realtime ?? leg.realtimeDepartureTime
        let realtimeArrival = alighting?.arrival?.realtime ?? leg.realtimeArrivalTime
        let scheduledDeparture = leg.scheduledDepartureTime ?? boarding?.departure?.scheduled
        let scheduledArrival = leg.scheduledArrivalTime ?? alighting?.arrival?.scheduled
        let delayMinutes: Int? = {
            guard let realtimeDeparture, let scheduledDeparture else { return nil }
            return Int((realtimeDeparture.timeIntervalSince(scheduledDeparture) / 60).rounded())
        }()
        let liveStatus: RouteLegLiveStatus =
            if isCancelled {
                .cancelled
            } else if realtimeDeparture != nil || realtimeArrival != nil {
                (delayMinutes ?? 0) > 0 ? .delayed : .live
            } else {
                leg.liveStatus
            }

        let platform: String? = boarding?.platform ?? leg.platform
        let delay: Int? = delayMinutes ?? leg.delayMinutes
        var updated = leg.replacingTimes(
            departure: realtimeDeparture ?? scheduledDeparture ?? leg.departureTime,
            arrival: realtimeArrival ?? scheduledArrival ?? leg.arrivalTime,
            realtimeDeparture: realtimeDeparture,
            realtimeArrival: realtimeArrival,
            platform: platform,
            delayMinutes: delay,
            liveStatus: liveStatus
        )
        if let event = boarding?.departure, event.realtime != nil {
            updated.departureTimingSource = event.isObserved ? .observed : .estimated
        }
        if let event = alighting?.arrival, event.realtime != nil {
            updated.arrivalTimingSource = event.isObserved ? .observed : .estimated
        }
        return updated
    }

    /// Marks each change that the new times make tight or impossible.
    private static func recheckingConnections(_ legs: [RoutePlan.Leg]) -> [RoutePlan.Leg] {
        var legs = legs
        var previousArrival: Date?
        var walkingSeconds: TimeInterval = 0
        for index in legs.indices {
            let leg = legs[index]
            guard leg.transportKind == .transit else {
                if previousArrival != nil, let departure = leg.departureTime, let arrival = leg.arrivalTime {
                    walkingSeconds += max(0, arrival.timeIntervalSince(departure))
                }
                continue
            }
            defer {
                previousArrival = legs[index].arrivalTime
                walkingSeconds = 0
            }
            guard let arrival = previousArrival, leg.continuesInSeatFromTripID == nil,
                leg.liveStatus != .cancelled, let departure = leg.departureTime
            else { continue }
            let gap = departure.timeIntervalSince(arrival)
            let needed = walkingSeconds + TimeInterval(leg.requiredTransferSeconds ?? 0)
            if gap < needed {
                legs[index].transferWarning = connectionMissWarning
            } else if gap < JourneyItineraryValidator.tightTransferThresholdSeconds {
                legs[index].transferWarning = tightTransferWarning
            } else if leg.transferWarning == connectionMissWarning || leg.transferWarning == tightTransferWarning {
                legs[index].transferWarning = nil
            }
        }
        return legs
    }
}

extension RoutePlan.Leg {
    /// A copy with new times and live fields. Scheduled times never change.
    nonisolated func replacingTimes(
        departure: Date?,
        arrival: Date?,
        realtimeDeparture: Date?? = nil,
        realtimeArrival: Date?? = nil,
        platform: String?? = nil,
        delayMinutes: Int?? = nil,
        liveStatus: RouteLegLiveStatus? = nil
    ) -> RoutePlan.Leg {
        var updated = RoutePlan.Leg(
            id: id,
            mode: mode,
            instruction: instruction,
            transportKind: transportKind,
            routeName: routeName,
            headsign: headsign,
            routeId: routeId,
            tripId: tripId,
            originStopId: originStopId,
            destinationStopId: destinationStopId,
            stopCount: stopCount,
            origin: origin,
            destination: destination,
            departureTime: departure,
            arrivalTime: arrival,
            scheduledDepartureTime: scheduledDepartureTime,
            scheduledArrivalTime: scheduledArrivalTime,
            realtimeDepartureTime: realtimeDeparture ?? realtimeDepartureTime,
            realtimeArrivalTime: realtimeArrival ?? realtimeArrivalTime,
            distanceMeters: distanceMeters,
            mapCoordinates: mapCoordinates,
            roadRoutingHint: roadRoutingHint,
            platform: platform ?? self.platform,
            delayMinutes: delayMinutes ?? self.delayMinutes,
            liveStatus: liveStatus ?? self.liveStatus,
            transferWarning: transferWarning,
            bikeShareDetails: bikeShareDetails,
            mapStops: mapStops,
            routeShortName: routeShortName
        )
        updated.departureTimingSource = departureTimingSource
        updated.arrivalTimingSource = arrivalTimingSource
        updated.requiredTransferSeconds = requiredTransferSeconds
        updated.requiredTotalTransferSeconds = requiredTotalTransferSeconds
        updated.continuesInSeatFromTripID = continuesInSeatFromTripID
        updated.tripInstance = tripInstance
        updated.trainNumber = trainNumber
        updated.transitInstanceKey = transitInstanceKey
        updated.boardingStopSequence = boardingStopSequence
        updated.alightingStopSequence = alightingStopSequence
        updated.walkingEvidence = walkingEvidence
        updated.nativeWalkingRange = nativeWalkingRange
        return updated
    }
}

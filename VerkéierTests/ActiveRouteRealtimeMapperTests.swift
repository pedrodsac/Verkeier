import Foundation
import Testing
@testable import Verkeier

@Suite("Active route live timings")
struct ActiveRouteRealtimeMapperTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func delayedRunMovesItsRideAndTheWalkAfterIt() throws {
        let ride = transit("ride", departs: 0, arrives: 600)
        let walk = walking("walk", departs: 600, arrives: 900)
        let option = route([ride, walk])
        let refreshed = ActiveRouteRealtimeMapper.apply(
            ["ride": run(departure: 120, arrival: 180, of: ride)],
            to: option
        )
        let leg = try #require(refreshed.plan.legs.first)
        #expect(leg.departureTime == anchor.addingTimeInterval(120))
        #expect(leg.arrivalTime == anchor.addingTimeInterval(780))
        #expect(leg.scheduledDepartureTime == anchor)
        #expect(leg.delayMinutes == 2)
        #expect(leg.liveStatus == .delayed)
        #expect(leg.departureTimingSource == .estimated)
        #expect(leg.boardingStopSequence == ride.boardingStopSequence)
        let movedWalk = try #require(refreshed.plan.legs.last)
        #expect(movedWalk.departureTime == anchor.addingTimeInterval(780))
        #expect(movedWalk.arrivalTime == anchor.addingTimeInterval(1_080))
        #expect(movedWalk.realtimeArrivalTime == anchor.addingTimeInterval(1_080))
        #expect(movedWalk.scheduledArrivalTime == anchor.addingTimeInterval(900))
        #expect(refreshed.arrivalTime == anchor.addingTimeInterval(1_080))
        #expect(refreshed.id == option.id)
    }

    @Test func onTimeRunIsLive() throws {
        let ride = transit("ride", departs: 0, arrives: 600)
        let refreshed = ActiveRouteRealtimeMapper.apply(["ride": run(departure: 0, arrival: 0, of: ride)], to: route([ride]))
        let leg = try #require(refreshed.transitLegs.first)
        #expect(leg.liveStatus == .live)
        #expect(leg.delayMinutes == 0)
    }

    @Test func cancelledRunIsMarkedCancelled() throws {
        let ride = transit("ride", departs: 0, arrives: 600)
        let timings = ActiveRouteTripTimings(stops: [], isCancelled: true, liveDataAvailable: true)
        let refreshed = ActiveRouteRealtimeMapper.apply(["ride": timings], to: route([ride]))
        #expect(refreshed.transitLegs.first?.liveStatus == .cancelled)
    }

    @Test func runWithoutLiveDataKeepsTheLeg() {
        let ride = transit("ride", departs: 0, arrives: 600)
        let timings = ActiveRouteTripTimings(stops: [], isCancelled: false, liveDataAvailable: false)
        let refreshed = ActiveRouteRealtimeMapper.apply(["ride": timings], to: route([ride]))
        #expect(refreshed.plan.legs == [ride])
    }

    @Test func stopWithoutAFreshPredictionKeepsTheLastOne() throws {
        let earlier = ActiveRouteRealtimeMapper.apply(
            ["ride": run(departure: 240, arrival: 240, of: transit("ride", departs: 0, arrives: 600))],
            to: route([transit("ride", departs: 0, arrives: 600)])
        )
        let ride = try #require(earlier.transitLegs.first)
        let onlyArrival = ActiveRouteTripTimings(
            stops: [
                .init(
                    sequence: try #require(ride.alightingStopSequence),
                    arrival: .init(scheduled: anchor.addingTimeInterval(600), realtime: anchor.addingTimeInterval(660)),
                    departure: nil,
                    platform: nil
                )
            ],
            isCancelled: false,
            liveDataAvailable: true
        )
        let refreshed = ActiveRouteRealtimeMapper.apply(["ride": onlyArrival], to: earlier)
        let leg = try #require(refreshed.transitLegs.first)
        #expect(leg.departureTime == anchor.addingTimeInterval(240))
        #expect(leg.arrivalTime == anchor.addingTimeInterval(660))
        #expect(leg.delayMinutes == 4)
    }

    @Test func reportedTimeIsMarkedObserved() throws {
        let ride = transit("ride", departs: 0, arrives: 600)
        var timings = run(departure: 60, arrival: 60, of: ride)
        timings = .init(
            stops: timings.stops.map { stop in
                .init(
                    sequence: stop.sequence,
                    arrival: stop.arrival,
                    departure: stop.departure.map { .init(scheduled: $0.scheduled, realtime: $0.realtime, isObserved: true) },
                    platform: "2"
                )
            },
            isCancelled: false,
            liveDataAvailable: true
        )
        let leg = try #require(ActiveRouteRealtimeMapper.apply(["ride": timings], to: route([ride])).transitLegs.first)
        #expect(leg.departureTimingSource == .observed)
        #expect(leg.platform == "2")
    }

    @Test func lateFirstRideMarksTheNextConnectionAsMissed() throws {
        let first = transit("first", departs: 0, arrives: 600)
        let transfer = walking("transfer", departs: 600, arrives: 780)
        let second = transit("second", departs: 1_080, arrives: 1_800)
        let refreshed = ActiveRouteRealtimeMapper.apply(
            ["first": run(departure: 300, arrival: 420, of: first)],
            to: route([first, transfer, second])
        )
        let next = try #require(refreshed.transitLegs.last)
        #expect(next.transferWarning == ActiveRouteRealtimeMapper.connectionMissWarning)
    }

    @Test func recoveredConnectionClearsItsWarning() throws {
        let first = transit("first", departs: 0, arrives: 600)
        let transfer = walking("transfer", departs: 600, arrives: 720)
        var second = transit("second", departs: 1_500, arrives: 2_100)
        second.transferWarning = ActiveRouteRealtimeMapper.connectionMissWarning
        let refreshed = ActiveRouteRealtimeMapper.apply(
            ["first": run(departure: 0, arrival: 0, of: first)],
            to: route([first, transfer, second])
        )
        #expect(refreshed.transitLegs.last?.transferWarning == nil)
    }

    @Test func shortButPossibleConnectionIsTight() throws {
        let first = transit("first", departs: 0, arrives: 600)
        let second = transit("second", departs: 900, arrives: 1_500)
        let refreshed = ActiveRouteRealtimeMapper.apply(
            ["first": run(departure: 0, arrival: 180, of: first)],
            to: route([first, second])
        )
        #expect(refreshed.transitLegs.last?.transferWarning == ActiveRouteRealtimeMapper.tightTransferWarning)
    }

    // MARK: - Fixtures

    private func transit(_ id: String, departs: TimeInterval, arrives: TimeInterval) -> RoutePlan.Leg {
        var leg = RoutePlan.Leg(
            id: id,
            mode: .bus,
            transportKind: .transit,
            routeName: "16",
            origin: .init(latitude: 49.6, longitude: 6.1),
            destination: .init(latitude: 49.62, longitude: 6.12),
            departureTime: anchor.addingTimeInterval(departs),
            arrivalTime: anchor.addingTimeInterval(arrives)
        )
        leg.boardingStopSequence = 4
        leg.alightingStopSequence = 11
        return leg
    }

    private func walking(_ id: String, departs: TimeInterval, arrives: TimeInterval) -> RoutePlan.Leg {
        RoutePlan.Leg(
            id: id,
            mode: .walking,
            transportKind: .walking,
            origin: .init(latitude: 49.62, longitude: 6.12),
            destination: .init(latitude: 49.63, longitude: 6.13),
            departureTime: anchor.addingTimeInterval(departs),
            arrivalTime: anchor.addingTimeInterval(arrives)
        )
    }

    private func route(_ legs: [RoutePlan.Leg]) -> RouteOption {
        let plan = RoutePlan(
            id: "route",
            origin: .init(latitude: 49.6, longitude: 6.1),
            destination: .init(latitude: 49.63, longitude: 6.13),
            expectedTravelTime: nil,
            distanceMeters: nil,
            legs: legs,
            dataSource: .local
        )
        return RouteOption(id: "route", plan: plan, mapOverlay: nil)
    }

    /// Live times for a leg's run, as delays in seconds at boarding and alighting.
    private func run(departure: TimeInterval, arrival: TimeInterval, of leg: RoutePlan.Leg) -> ActiveRouteTripTimings {
        let scheduledDeparture = leg.scheduledDepartureTime ?? anchor
        let scheduledArrival = leg.scheduledArrivalTime ?? anchor
        return .init(
            stops: [
                .init(
                    sequence: leg.boardingStopSequence ?? 0,
                    arrival: nil,
                    departure: .init(
                        scheduled: scheduledDeparture,
                        realtime: scheduledDeparture.addingTimeInterval(departure)
                    ),
                    platform: nil
                ),
                .init(
                    sequence: leg.alightingStopSequence ?? 0,
                    arrival: .init(scheduled: scheduledArrival, realtime: scheduledArrival.addingTimeInterval(arrival)),
                    departure: nil,
                    platform: nil
                ),
            ],
            isCancelled: false,
            liveDataAvailable: true
        )
    }
}


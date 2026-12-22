import Foundation
import Testing
@testable import Verkeier

@Suite("Times and later stops of a ride")
struct NavigationRideDetailsTests {
    private typealias Fixtures = NavigationFixtures

    /// Tram T1 with one stop before the rider boards and two after they get off.
    private let run: [(name: String, east: Double, arrives: TimeInterval)] = [
        ("Luxembourg, Theater", 200, 360), ("Luxembourg, Place de Metz", -200, 480),
        ("Luxembourg, Hamilius", -800, 620), ("Luxembourg, Coque", -1_500, 760),
        ("Luxembourg, Luxexpo", -2_300, 900), ("Luxembourg, Héienhaff", -3_000, 1_000),
        ("Luxembourg, Findel", -3_900, 1_100),
    ]

    private func snapshot(
        delay: TimeInterval? = nil,
        stops count: Int? = nil,
        first: Int = 0,
        continuations: [TripDetailContinuation] = []
    ) -> TripDetailSnapshot {
        let visits = run.dropFirst(first).prefix(count ?? run.count)
        let entries = visits.enumerated().map { index, visit in
            let place = Fixtures.place(visit.name, visit.east, 100)
            let timing = TripStopTiming(
                scheduled: Fixtures.at(visit.arrives),
                realtime: delay.map { Fixtures.at(visit.arrives + $0) },
                isHistoricalReport: false,
                observedAt: nil,
                isCancelled: false
            )
            return TripStopEntry(
                sequence: index + 1,
                stop: Stop(id: visit.name, name: visit.name, location: place, dataSource: .mock),
                arrival: timing,
                departure: timing,
                platform: nil
            )
        }
        return .init(
            instance: .init(feedGeneration: 1, tripID: "trip-tram", serviceDate: "20270115"),
            stops: entries,
            mapOverlay: .init(segments: []),
            isApproximateRoute: true,
            liveDataAvailable: delay != nil,
            isCancelled: false,
            fetchedAt: Fixtures.anchor,
            continuations: continuations
        )
    }

    /// The rider boards at the run's second stop.
    private func tram() throws -> NavigationRide {
        var leg = Fixtures.tram
        leg.boardingStopSequence = 2
        leg.alightingStopSequence = 5
        return try #require(NavigationRide(legs: [leg]))
    }

    @Test func onlyTheStopsOfTheRideGetTimes() throws {
        let details = try #require(NavigationRideDetailsBuilder.details(for: tram(), from: snapshot()))
        #expect(details.stopTimes == [480, 620, 760, 900].map(Fixtures.at))
    }

    @Test func liveTimesWin() throws {
        let details = try #require(NavigationRideDetailsBuilder.details(for: tram(), from: snapshot(delay: 60)))
        #expect(details.stopTimes.dropFirst() == [680, 820, 960].map(Fixtures.at)[...])
    }

    // MARK: Two requests, one list

    private func times(_ ride: NavigationRide) -> [Date?] { ride.stops.map(\.time) }

    private func delayed(_ ride: NavigationRide, by delay: TimeInterval) -> [String: RoutePlan.Leg] {
        [ride.firstLeg.id: Fixtures.delayed(ride.firstLeg, by: delay)]
    }

    @Test func aNewDelayMovesEveryStopAhead() throws {
        var ride = try tram()
        let details = try #require(NavigationRideDetailsBuilder.details(for: ride, from: snapshot()))
        ride.update(with: details, at: Fixtures.at(600))
        ride.update(with: delayed(ride, by: 360), passedStop: 1, at: Fixtures.at(630))
        // Hamilius has been passed at 620. What comes after is 6 minutes later.
        #expect(times(ride) == [840, 620, 1_120, 1_260].map(Fixtures.at))
    }

    @Test func theSameDelayFromBothRequestsCountsOnce() throws {
        var ride = try tram()
        let details = try #require(NavigationRideDetailsBuilder.details(for: ride, from: snapshot(delay: 360)))
        ride.update(with: details, at: Fixtures.at(600))
        // The list waits for the arrival the rest of the screen shows.
        #expect(times(ride) == [480, 620, 760, 900].map(Fixtures.at))
        ride.update(with: delayed(ride, by: 360), at: Fixtures.at(610))
        #expect(times(ride) == [840, 980, 1_120, 1_260].map(Fixtures.at))
        ride.update(with: details, at: Fixtures.at(630))
        #expect(times(ride) == [840, 980, 1_120, 1_260].map(Fixtures.at))
    }

    /// The delay was wrong: Hamilius has been passed on time.
    @Test func aDelayThatEndsCorrectsThePassedStopToo() throws {
        var ride = try tram()
        let details = try #require(NavigationRideDetailsBuilder.details(for: ride, from: snapshot(delay: 360)))
        ride.update(with: delayed(ride, by: 360), at: Fixtures.at(590))
        ride.update(with: details, at: Fixtures.at(600))
        ride.update(with: delayed(ride, by: 0), passedStop: 1, at: Fixtures.at(650))
        #expect(times(ride) == [480, 620, 760, 900].map(Fixtures.at))
    }

    @Test func laterStopsFollowTheLineOnwards() throws {
        let details = try #require(NavigationRideDetailsBuilder.details(for: tram(), from: snapshot()))
        #expect(details.onwardStops.map(\.name) == ["Héienhaff", "Findel"])
        let along = details.onwardStops.map(\.along)
        #expect(abs(along[0] - 700) < 5)
        #expect(abs(along[1] - 1_600) < 5)
        #expect(abs(try #require(details.onwardPath).length - 1_600) < 5)
    }

    @Test func theLastStopOfTheLineHasNothingAfterIt() throws {
        let details = try #require(NavigationRideDetailsBuilder.details(for: tram(), from: snapshot(stops: 5)))
        #expect(details.onwardStops.isEmpty)
        #expect(details.onwardPath == nil)
    }

    /// A run that no longer matches the ride must not put times on wrong stops.
    @Test func aRunThatEndsEarlyIsIgnored() throws {
        #expect(try NavigationRideDetailsBuilder.details(for: tram(), from: snapshot(stops: 4)) == nil)
    }

    @Test func aVehicleThatChangesItsNumberCountsTheSharedStopOnce() throws {
        let first = Fixtures.ride(
            "a", line: "T1", mode: .tram, headsign: "Luxembourg, Coque",
            stops: Array(Fixtures.tramStops.prefix(3)), departs: 480, arrives: 760, firstSequence: 2
        )
        let second = Fixtures.ride(
            "b", line: "T2", mode: .tram, headsign: "Luxembourg, Findel",
            stops: Array(Fixtures.tramStops.suffix(2)), departs: 760, arrives: 900
        )
        let ride = try #require(NavigationRide(legs: [first, second]))
        #expect(ride.stops.count == 4)
        let selection = try #require(TripDetailSelection(leg: second, followingLegs: []))
        let whole = snapshot(stops: 4, continuations: [.init(selection: selection, snapshot: snapshot(first: 3))])
        let details = try #require(NavigationRideDetailsBuilder.details(for: ride, from: whole))
        #expect(details.stopTimes == [480, 620, 760, 900].map(Fixtures.at))
        #expect(details.onwardStops.map(\.name) == ["Héienhaff", "Findel"])
        // Without the second run there is nothing to go by.
        #expect(NavigationRideDetailsBuilder.details(for: ride, from: snapshot(stops: 4)) == nil)
    }
}

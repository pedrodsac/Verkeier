import Foundation
import Testing

@testable import Verkeier

@Suite("Active route progress")
struct ActiveRouteProgressTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func sharesFollowDurationsAndAddUpToOne() {
        let progress = ActiveRouteProgress(legs: legs(), at: anchor)
        let shares = progress.segments.map(\.share)
        #expect(abs(shares.reduce(0, +) - 1) < 0.0001)
        #expect(shares[2] > shares[1])
        #expect(progress.segments.map(\.kind) == [.walk, .ride(.tram), .ride(.bus)])
    }

    @Test func shortLegsKeepAVisibleShare() {
        var legs = legs()
        legs[0] = legs[0].replacingTimes(departure: at(4.9), arrival: at(5))
        let progress = ActiveRouteProgress(legs: legs, at: anchor)
        #expect(progress.segments[0].share >= ActiveRouteProgress.minimumShare * 0.9)
    }

    @Test func legsFillUpToNow() {
        let progress = ActiveRouteProgress(legs: legs(), at: at(9))
        #expect(progress.segments.map(\.completed) == [1, 0.5, 0])
    }

    @Test func waitingBetweenLegsKeepsThePreviousLegFull() {
        let progress = ActiveRouteProgress(legs: legs(), at: at(13))
        #expect(progress.segments.map(\.completed) == [1, 1, 0])
    }

    // MARK: - Fixtures

    private func at(_ minutes: Double) -> Date { anchor.addingTimeInterval(minutes * 60) }

    private func legs() -> [RoutePlan.Leg] {
        let a = LocationPoint(id: "a", name: "A", latitude: 49.61, longitude: 6.13)
        let b = LocationPoint(id: "b", name: "B", latitude: 49.62, longitude: 6.14)
        return [
            RoutePlan.Leg(
                id: "walk",
                mode: .walking,
                transportKind: .walking,
                origin: a,
                destination: b,
                departureTime: at(1),
                arrivalTime: at(5)
            ),
            RoutePlan.Leg(
                id: "tram",
                mode: .tram,
                transportKind: .transit,
                routeName: "T1",
                origin: a,
                destination: b,
                departureTime: at(6),
                arrivalTime: at(12)
            ),
            RoutePlan.Leg(
                id: "bus",
                mode: .bus,
                transportKind: .transit,
                routeName: "16",
                origin: a,
                destination: b,
                departureTime: at(15),
                arrivalTime: at(24)
            ),
        ]
    }
}

import Foundation
import Testing
@testable import Verkeier

@Suite("Turns of a walk")
struct WalkGuidanceBuilderTests {
    private typealias Fixtures = NavigationFixtures

    /// 100 m north, 20 m west, 180 m north, then 50 m east.
    private let coordinates = [
        Fixtures.point(0, 0), Fixtures.point(0, 100), Fixtures.point(-20, 100), Fixtures.point(-20, 280),
        Fixtures.point(30, 280),
    ]

    private func maneuver(
        _ type: Int,
        at index: Int,
        streets: [String]? = nil,
        says instruction: String = ""
    ) -> WalkGuidanceResponse.Maneuver {
        .init(type: type, instruction: instruction, streetNames: streets, beginShapeIndex: index)
    }

    @Test func turnsKeepTheirPlaceAndStreet() {
        let guidance = WalkGuidanceBuilder.guidance(
            coordinates: coordinates,
            duration: 240,
            maneuvers: [
                maneuver(1, at: 0, streets: ["Rue Renert"]),
                maneuver(15, at: 1, streets: ["Rue Michel Rodange"]),
                maneuver(10, at: 2),
                maneuver(8, at: 2, streets: ["Rue Goethe"]),
                maneuver(5, at: 4),
            ]
        )
        #expect(guidance.turns.map(\.kind) == [.left, .right])
        #expect(guidance.turns.map { Int($0.distance.rounded()) } == [100, 120])
        #expect(guidance.turns.map(\.street) == ["Rue Michel Rodange", nil])
        #expect(guidance.firstStreet == "Rue Renert")
        #expect(guidance.destinationSide == .right)
        // The same slower pace as everywhere else in the app.
        #expect(guidance.duration == 300)
        #expect(guidance.street(at: 50) == "Rue Renert")
        #expect(guidance.street(at: 110) == "Rue Michel Rodange")
        #expect(guidance.street(at: 200) == nil)
    }

    @Test(arguments: [
        (9, WalkTurn.Kind.slightRight), (10, .right), (11, .sharpRight), (12, .turnAround), (13, .turnAround),
        (14, .sharpLeft), (15, .left), (16, .slightLeft), (23, .slightRight), (24, .slightLeft), (39, .lift),
        (40, .stairs), (41, .escalator),
    ])
    func everyKindOfTurnIsKnown(type: Int, kind: WalkTurn.Kind) {
        let guidance = WalkGuidanceBuilder.guidance(
            coordinates: coordinates,
            duration: 240,
            maneuvers: [maneuver(1, at: 0), maneuver(type, at: 1), maneuver(4, at: 4)]
        )
        #expect(guidance.turns.map(\.kind) == [kind])
        #expect(guidance.destinationSide == nil)
    }

    @Test func aCrossingIsRecognisedByItsSentence() {
        let crossing = maneuver(15, at: 1, streets: ["Rue Goethe"], says: "Turn left onto the crosswalk.")
        let guidance = WalkGuidanceBuilder.guidance(coordinates: coordinates, duration: 240, maneuvers: [crossing])
        #expect(guidance.turns.map(\.kind) == [.crossing])
        #expect(guidance.turns.first?.street == nil)

        // Other words make it a normal turn, never a wrong one.
        let reworded = maneuver(15, at: 1, says: "Turn left onto the zebra.")
        let fallback = WalkGuidanceBuilder.guidance(coordinates: coordinates, duration: 240, maneuvers: [reworded])
        #expect(fallback.turns.map(\.kind) == [.left])
    }

    @Test func roadNumbersAreNotStreetNames() {
        let guidance = WalkGuidanceBuilder.guidance(
            coordinates: coordinates,
            duration: 240,
            maneuvers: [
                maneuver(15, at: 1, streets: ["N 7", "Avenue de la Porte-Neuve"]), maneuver(10, at: 2, streets: ["CR124"]),
            ]
        )
        #expect(guidance.turns.map(\.street) == ["Avenue de la Porte-Neuve", nil])
    }

    @Test func turnsCloseTogetherAreJoined() throws {
        let guidance = Fixtures.guidance(coordinates)
        #expect(guidance.turns.count == 3)
        #expect(guidance.joinedTurn(after: guidance.turns[0], within: 35)?.id == 1)
        #expect(guidance.joinedTurn(after: guidance.turns[1], within: 35) == nil)
        #expect(guidance.joinedTurn(after: guidance.turns[2], within: 35) == nil)
        #expect(guidance.nextTurn(after: 104, tolerance: 5)?.id == 0)
        #expect(guidance.nextTurn(after: 106, tolerance: 5)?.id == 1)
        #expect(guidance.nextTurn(after: 400, tolerance: 5) == nil)
        #expect(abs(guidance.remainingDuration(from: guidance.path.length / 2) - guidance.duration / 2) < 0.01)
    }

    @Test func brokenAnswersAreErrors() {
        #expect(throws: (any Error).self) { try WalkGuidanceBuilder.guidance(from: Data("{}".utf8), for: .walking) }
        let failed = #"{"trip":{"status":442,"summary":{"time":0},"legs":[]}}"#
        #expect(throws: WalkingRoutingError.noRoute) {
            try WalkGuidanceBuilder.guidance(from: Data(failed.utf8), for: .walking)
        }
    }

    // MARK: With the bundled street map

    private func router() throws -> ValhallaWalkingRouter {
        try ValhallaWalkingRouter(
            tileArchiveURL: #require(Bundle.main.url(forResource: "luxembourg-walking-tiles", withExtension: "tar")),
            datasetVersion: "bundled"
        )
    }

    /// The same made-up places every time.
    private struct Places: RandomNumberGenerator {
        var seed: UInt64 = 42
        mutating func next() -> UInt64 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return seed ^ (seed >> 29)
        }
        mutating func pair(distance: ClosedRange<Double>) -> (LocationPoint, LocationPoint) {
            let latitude = Double.random(in: 49.598...49.628, using: &self)
            let longitude = Double.random(in: 6.115...6.165, using: &self)
            let angle = Double.random(in: 0...(2 * .pi), using: &self)
            let length = Double.random(in: distance, using: &self)
            return (
                .init(latitude: latitude, longitude: longitude),
                .init(
                    latitude: latitude + length * cos(angle) / 111_195,
                    longitude: longitude + length * sin(angle) / 72_100
                )
            )
        }
    }

    @Test func realWalksHaveTurnsStreetsAndCrossings() async throws {
        let router = try router()
        var places = Places()
        var walks: [WalkGuidance] = []
        for _ in 0..<60 {
            let (start, end) = places.pair(distance: 250...800)
            guard let walk = try? await router.guidance(from: start, to: end, by: .walking) else { continue }
            walks.append(walk)
            #expect(walk.turns.map(\.distance) == walk.turns.map(\.distance).sorted())
            #expect(walk.turns.allSatisfy { $0.distance <= walk.path.length })
            #expect(walk.turns.map(\.id) == Array(walk.turns.indices))
        }
        #expect(walks.count >= 50)
        let kinds = Set(walks.flatMap(\.turns).map(\.kind))
        // If crossings disappear, Valhalla's wording has changed.
        #expect(kinds.isSuperset(of: [.left, .right, .crossing]))
        #expect(walks.contains { $0.turns.contains { $0.street != nil } })
    }

    @Test func bikeRidesAvoidStairs() async throws {
        let router = try router()
        var places = Places()
        var rides = 0
        var withStairs = 0
        for _ in 0..<600 {
            let (start, end) = places.pair(distance: 600...3_000)
            guard let ride = try? await router.guidance(from: start, to: end, by: .bicycle) else { continue }
            rides += 1
            let stairs = ride.turns.filter(\.kind.needsCarrying)
            if !stairs.isEmpty { withStairs += 1 }
            // Some made-up places can only be reached by stairs. On the way there are none.
            #expect(stairs.allSatisfy { min($0.distance, ride.path.length - $0.distance) < 300 })
        }
        #expect(rides >= 500)
        #expect(withStairs < rides / 50)
    }
}

import Foundation
import Testing
@testable import Verkeier

@Suite("Following a line")
struct PathGeometryTests {
    private func point(_ east: Double, _ north: Double) -> RouteMapCoordinate { NavigationFixtures.point(east, north) }

    @Test func measuresLikeTheAppsPreciseDistance() {
        let start = point(0, 0)
        let end = point(300, 400)
        let precise = GeodesicDistance.meters(
            from: .init(latitude: start.latitude, longitude: start.longitude),
            to: .init(latitude: end.latitude, longitude: end.longitude)
        )
        #expect(abs(PathGeometry.meters(from: start, to: end) - precise) < 2)
    }

    @Test func matchesTheNearestPart() throws {
        let path = PathGeometry([point(0, 0), point(0, 100), point(100, 100)])
        #expect(abs(path.length - 200) < 1)
        let match = try #require(path.match(point(50, 110)))
        #expect(abs(match.along - 150) < 1)
        #expect(abs(match.offset - 10) < 1)
    }

    @Test func aLoopDoesNotPullTheRiderAhead() throws {
        // Around a block, back past the start.
        let path = PathGeometry([point(0, 0), point(0, 200), point(200, 200), point(200, 0), point(-50, 0)])
        let match = try #require(
            path.match(point(3, 4), after: .init(along: 0, backtrack: 20, jumpPenalty: 0.15))
        )
        #expect(match.along < 10)
    }

    @Test func aParallelStreetDoesNotPullTheRiderAhead() throws {
        // Up one street and down the next, 20 m apart.
        let path = PathGeometry([point(0, 0), point(0, 300), point(20, 300), point(20, 0)])
        let match = try #require(
            path.match(point(12, 100), after: .init(along: 95, backtrack: 20, jumpPenalty: 0.15))
        )
        #expect(abs(match.along - 100) < 2)
    }

    @Test func aUTurnIsFollowedBack() throws {
        let path = PathGeometry([point(0, 0), point(0, 100), point(2, 100), point(2, 0)])
        var along = 90.0
        for north in stride(from: 98.0, through: 40, by: -2) {
            let match = try #require(
                path.match(point(2, north), after: .init(along: along, backtrack: 20, jumpPenalty: 0.15))
            )
            along = match.along
        }
        #expect(along > 150)
    }

    @Test func progressGoesBackTwentyMetresAtMost() throws {
        let path = PathGeometry([point(0, 0), point(0, 300)])
        let match = try #require(
            path.match(point(0, 50), after: .init(along: 200, backtrack: 20, jumpPenalty: 0.15))
        )
        #expect(abs(match.along - 180) < 1)
    }

    @Test func aShortcutIsAccepted() throws {
        let path = PathGeometry([point(0, 0), point(0, 200), point(200, 200), point(200, 0)])
        let match = try #require(
            path.match(point(195, 100), after: .init(along: 100, backtrack: 20, jumpPenalty: 0.15))
        )
        #expect(match.along > 450)
    }

    @Test func slicesAndPointsAgree() {
        let path = PathGeometry([point(0, 0), point(0, 100), point(100, 100)])
        #expect(abs(PathGeometry(path.slice(from: 50, to: 150)).length - 100) < 1)
        #expect(path.slice(from: 150, to: 50).isEmpty)
        #expect(path.coordinate(at: -5) == path.coordinates.first)
        #expect(path.coordinate(at: 900) == path.coordinates.last)
        #expect(abs((path.bearing(at: 10) ?? 0)) < 1)
        #expect(abs((path.bearing(at: 150) ?? 0) - 90) < 1)
    }

    @Test func emptyLinesDoNotMatch() {
        #expect(PathGeometry([]).match(point(0, 0)) == nil)
        #expect(PathGeometry([point(0, 0)]).match(point(0, 0)) == nil)
        #expect(PathGeometry([]).coordinate(at: 0) == nil)
    }
}

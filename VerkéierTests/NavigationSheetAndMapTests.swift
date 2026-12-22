import Foundation
import Testing
@testable import Verkeier

@Suite("Navigation screen content")
struct NavigationSheetAndMapTests {
    private typealias Fixtures = NavigationFixtures
    private let composer = NavigationInstructionComposer(
        format: .init(locale: Locale(identifier: "en_GB"), timeZone: .init(identifier: "UTC")!)
    )

    private func sheet(_ player: NavigationPlayer) -> NavigationSheetContent {
        composer.sheet(for: player.state, at: player.now)
    }

    // MARK: Card

    @Test func walkingShowsTheRideToReach() throws {
        let content = sheet(NavigationPlayer())
        let ride = try #require(content.ride)
        #expect(ride.line == "T1")
        #expect(ride.title == "Place de Metz")
        #expect(ride.subtitle == "Platform 1")
        #expect(ride.time == composer.format.clock(Fixtures.at(480)))
        #expect(ride.level == .good)
        #expect(content.button == nil)
        #expect(content.arrival != nil)
        #expect(!content.showsSteps)
    }

    @Test func theBoardingButtonStandsOutWhenItIsTime() {
        var player = NavigationPlayer()
        player.walkToTram()
        player.stand(at: (-200, 100), until: 300)
        #expect(sheet(player).button == .init(action: .boarded, title: "I'm on board", isProminent: false))
        player.stand(at: (-200, 100), until: 430)
        #expect(sheet(player).button?.isProminent == true)
        #expect(sheet(player).ride?.title == "Get off at Luxexpo")
    }

    @Test func onBoardTheStopsAheadAreListed() {
        var player = NavigationPlayer()
        player.boardTram()
        var content = sheet(player)
        #expect(content.stops.map(\.name) == ["Place de Metz", "Hamilius", "Coque", "Luxexpo"])
        #expect(content.stops.map(\.state) == [.passed, .ahead, .ahead, .yours])
        #expect(content.ride?.line == "211")
        #expect(content.button?.action == .gotOff)
        player.move(from: (-500, 100), to: (-900, 100), speed: 12)
        content = sheet(player)
        #expect(content.stops.map(\.name) == ["Hamilius", "Coque", "Luxexpo"])
    }

    @Test func aCancelledRideIsStruck() {
        var player = NavigationPlayer()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0, status: .cancelled))))
        let ride = sheet(player).ride
        #expect(ride?.isTimeStruck == true)
        #expect(ride?.note == "Cancelled")
        #expect(ride?.level == .lost)
    }

    @Test func withoutLocationThereAreBackAndNext() {
        var player = NavigationPlayer()
        player.send(.locationAvailable(false))
        #expect(sheet(player).showsSteps)
        #expect(!sheet(player).canGoBack)
        player.send(.action(.next))
        #expect(sheet(player).canGoBack)
    }

    // MARK: Map

    private func map(
        _ player: NavigationPlayer,
        _ camera: NavigationMapBuilder.CameraMode = .following,
        turnsMap: Bool = true
    ) -> NavigationMapState {
        NavigationMapBuilder(turnsMap: turnsMap).map(for: player.state, camera: camera)
    }

    @Test func progressMovesWithoutANewLine() {
        var player = NavigationPlayer()
        player.fix((0, 1), speed: 1.4, course: 0)
        let before = map(player)
        player.move(from: (0, 1), to: (0, 50), speed: 1.4)
        let after = map(player)
        #expect(after.path == before.path)
        #expect(after.progress > before.progress)
        #expect(abs(after.progress - 50 / 300) < 0.03)
        #expect(after.rest == before.rest)
        #expect(after.path?.mode == .walking)
    }

    @Test func theMapTurnsWithThePath() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 100), speed: 1.4)
        player.move(from: (0, 100), to: (-100, 100), speed: 1.4)
        guard case let .follow(_, heading, _) = map(player).camera else {
            Issue.record("The camera does not follow")
            return
        }
        #expect(abs(heading - 270) < 3)
        guard case let .follow(_, north, _) = map(player, turnsMap: false).camera else { return }
        #expect(north == 0)
    }

    @Test func theNextTurnHasAnArrow() {
        var player = NavigationPlayer()
        player.move(from: (0, 0), to: (0, 40), speed: 1.4)
        #expect(map(player).turn.count >= 3)
        player.move(from: (0, 40), to: (0, 100), speed: 1.4)
        player.move(from: (0, 100), to: (-60, 100), speed: 1.4)
        #expect(map(player).turn.isEmpty)
    }

    @Test func whatIsBehindLeavesTheMap() {
        var player = NavigationPlayer()
        #expect(map(player).rest.segments.count == 4)
        player.boardTram()
        let riding = map(player)
        #expect(riding.path?.mode == .tram)
        #expect(riding.rest.segments.map(\.mode) == [.walking, .bus, .walking])
        // Stops of the tram and of the bus.
        #expect(riding.rest.stopMarkers.count == 8)
    }

    @Test func inATunnelTheMapFollowsTheClock() {
        var player = NavigationPlayer()
        player.boardTram()
        player.accuracy = 400
        for time in stride(from: 510.0, to: 760, by: 1) { player.stand(at: (-500, 100), until: time) }
        guard case let .follow(center, _, _) = map(player).camera, let ride = player.state.step?.ride else {
            Issue.record("The camera does not follow")
            return
        }
        #expect(PathGeometry.meters(from: center, to: ride.stops[1].coordinate) < 30)
        #expect(map(player).progress > 0)
    }

    @Test func withoutLocationTheMapShowsTheCurrentStep() throws {
        var player = NavigationPlayer()
        player.send(.locationAvailable(false))
        guard case .fit = map(player).camera else {
            Issue.record("The walk is not shown")
            return
        }
        func center() throws -> RouteMapCoordinate {
            guard case let .follow(center, heading, _) = map(player).camera else {
                throw CancellationError()
            }
            #expect(heading == 0)
            return center
        }
        player.send(.action(.next))
        let stop = try #require(player.state.step?.ride?.boardingStop.coordinate)
        #expect(try center() == stop)
        player.send(.action(.next))
        #expect(try PathGeometry.meters(from: center(), to: stop) < 30)
        while player.state.phase != .arrived { player.send(.action(.next)) }
        #expect(try center() == RouteMapCoordinate(player.state.trip.destination))
    }

    @Test func aFreeMapStaysWhereItIs() {
        #expect(map(NavigationPlayer(), .free).camera == .free)
        guard case let .fit(points) = map(NavigationPlayer(), .wholeRoute).camera else {
            Issue.record("The whole route is not shown")
            return
        }
        #expect(points.count > 10)
    }
}

@Suite("Navigation model")
@MainActor
struct NavigationModelTests {
    private func model(_ player: NavigationPlayer) -> NavigationModel {
        let model = NavigationModel()
        model.update(player.state, at: player.now, usesMiles: false, turnsMap: true)
        return model
    }

    @Test func shrinkingKeepsTheTrip() {
        let player = NavigationPlayer()
        let model = model(player)
        #expect(model.isOnScreen)
        model.isMinimised = true
        #expect(model.isActive)
        #expect(!model.isOnScreen)
        #expect(model.map?.camera == .free)
        model.isMinimised = false
        #expect(model.map?.camera != .free)
    }

    @Test func anEndedTripLeavesNothing() {
        let model = model(NavigationPlayer())
        model.sheet = .end
        model.isMinimised = true
        model.update(nil, at: .now, usesMiles: false, turnsMap: true)
        #expect(!model.isActive)
        #expect(model.sheet == nil)
        #expect(!model.isMinimised)
        #expect(model.map == nil)
    }

    @Test func theChosenPlaceNamesTheDestination() {
        let plan = NavigationFixtures.route.plan
        let unnamed = RouteOption(
            id: "route",
            plan: .init(
                id: plan.id,
                origin: plan.origin,
                destination: .init(latitude: 49.6, longitude: 6.1),
                expectedTravelTime: nil,
                distanceMeters: nil,
                legs: plan.legs,
                dataSource: plan.dataSource
            ),
            mapOverlay: nil
        )
        #expect(unnamed.namingDestination("Luxexpo").plan.destination.name == "Luxexpo")
        #expect(unnamed.namingDestination("Luxexpo").plan.legs == plan.legs)
        #expect(unnamed.namingDestination(nil) == unnamed)
        let named = unnamed.namingDestination("Luxexpo")
        #expect(named.namingDestination("Elsewhere") == named)
    }

    @Test func allStepsShowTheWholeRoute() {
        let model = model(NavigationPlayer())
        #expect(model.steps.isEmpty)
        model.sheet = .allSteps
        #expect(!model.steps.isEmpty)
        #expect(model.camera == .wholeRoute)
        model.sheet = nil
        #expect(model.camera == .following)
    }

    @Test func movingTheMapStopsFollowing() {
        let model = model(NavigationPlayer())
        model.camera = .free
        #expect(model.map?.camera == .free)
        // Closing a sheet does not take the map back.
        model.sheet = .end
        model.sheet = nil
        #expect(model.camera == .free)
    }

    @Test func startingTheSameRouteReturnsToIt() {
        final class Guidance: NavigationGuiding {
            var state: NavigationState?
            let access = NavigationLocationAccess.full
            var started: [String] = []
            func requestAccess() async -> NavigationLocationAccess { access }
            func start(_ option: RouteOption, usesLocation _: Bool) { started.append(option.id) }
            func send(_: NavigationAction) {}
            func end() {}
        }
        let guidance = Guidance()
        let model = model(NavigationPlayer())
        model.isMinimised = true
        model.start(NavigationFixtures.route, usesLocation: true, using: guidance)
        #expect(model.isOnScreen)
        #expect(guidance.started.isEmpty)
        let other = NavigationFixtures.option([NavigationFixtures.firstWalk], id: "other")
        model.start(other, usesLocation: true, using: guidance)
        #expect(guidance.started == ["other"])
    }
}

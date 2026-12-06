import Foundation
import Testing
@testable import Verkeier

@Suite("Active route store")
struct ActiveRouteStoreTests {
    private let anchor = Date(timeIntervalSince1970: 1_800_000_000)
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "ActiveRouteStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    @Test func savedRouteLoadsBackUnchanged() throws {
        let store = ActiveRouteStore(directory: directory)
        var route = route()
        route.lastRefreshedAt = anchor.addingTimeInterval(45)
        store.save(route)
        #expect(store.load(now: anchor) == route)
    }

    @Test func routePastItsEndIsDroppedAndForgotten() {
        let store = ActiveRouteStore(directory: directory)
        let route = route()
        store.save(route)
        #expect(store.load(now: route.endsAt) == nil)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path()))
    }

    @Test func clearingRemovesTheSavedRoute() {
        let store = ActiveRouteStore(directory: directory)
        store.save(route())
        store.clear()
        #expect(store.load(now: anchor) == nil)
    }

    @Test func nothingSavedLoadsNothing() {
        #expect(ActiveRouteStore(directory: directory).load(now: anchor) == nil)
    }

    @Test func unreadableFileLoadsNothing() throws {
        let store = ActiveRouteStore(directory: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.fileURL)
        #expect(store.load(now: anchor) == nil)
    }

    private func route() -> ActiveRoute {
        let tram = RoutePlan.Leg(
            id: "tram",
            mode: .tram,
            transportKind: .transit,
            routeName: "T1",
            origin: .init(id: "hamilius", name: "Hamilius", latitude: 49.611, longitude: 6.127),
            destination: .init(id: "luxexpo", name: "Luxexpo", latitude: 49.633, longitude: 6.175),
            departureTime: anchor.addingTimeInterval(6 * 60),
            arrivalTime: anchor.addingTimeInterval(14 * 60)
        )
        let option = RouteOption(
            id: "route",
            plan: RoutePlan(
                id: "route",
                origin: tram.origin,
                destination: tram.destination,
                expectedTravelTime: 8 * 60,
                distanceMeters: nil,
                legs: [tram],
                dataSource: .local
            ),
            mapOverlay: nil
        )
        return ActiveRoute(option: option, originTitle: "Hamilius", destinationTitle: "Luxexpo", startedAt: anchor)
    }
}

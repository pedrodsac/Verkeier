import Foundation
import Testing
@testable import Verkeier

@Suite("Places in search")
@MainActor
struct SearchPlacesTests {
    @Test func searchKeepsPlacesApartFromStops() async {
        struct Places: PlaceSearchService {
            let place: RoutePlace
            func searchPlaces(query _: String, near _: LocationPoint?) async -> [RoutePlace] { [place, place] }
        }
        let address = RoutePlace(
            title: "Rue de Test",
            location: LocationPoint(latitude: 49.61, longitude: 6.13),
            source: .search
        )
        let search = SearchModel()
        search.searchQuery = "Rue"
        await search.search(using: UnavailableGTFSService(), places: Places(place: address))
        #expect(search.searchResults.isEmpty)
        #expect(search.placeResults == [address])
        #expect(!address.isStop)
        #expect(RoutePlace(stop: stop("a"), source: .search).isStop)
    }

    @Test func addressesAreNotRecentStops() throws {
        let address = Stop(
            id: "mapkit:1",
            name: "Rue de Test",
            location: LocationPoint(latitude: 49.61, longitude: 6.13),
            dataSource: .mapKit
        )
        let defaults = try #require(UserDefaults(suiteName: "SearchPlaces-\(UUID())"))
        let plannerStore = RoutePlannerStore(defaults: defaults)
        plannerStore.saveRecentStops([address, stop("a")])
        #expect(plannerStore.recentStops().map(\.id) == ["a"])
        #expect(plannerStore.recordRecentStop(address).map(\.id) == ["a"])
    }

    @Test func recentStopsSavedWithCutIdentifiersAreRepaired() throws {
        let defaults = try #require(UserDefaults(suiteName: "SearchPlaces-\(UUID())"))
        let plannerStore = RoutePlannerStore(defaults: defaults)
        // Opening a favourite used to record it like this.
        let cut = Stop(
            id: "hafas:A=1@O=Luxembourg, Hamilius@L=200405020@",
            name: "Luxembourg, Hamilius",
            location: LocationPoint(latitude: 49.61, longitude: 6.13),
            dataSource: .atpOpenAPI,
            platformIds: ["hafas:A=1@O=Luxembourg", "Hamilius@L=200405020@"],
            hafasStationIDs: ["A=1@O=Luxembourg", "Hamilius@L=200405020@"]
        )
        plannerStore.saveRecentStops([cut])

        let repaired = try #require(plannerStore.recentStops().first)
        #expect(repaired.hafasStationIDs == ["A=1@O=Luxembourg,Hamilius@L=200405020@"])
        #expect(repaired.platformIds == ["hafas:A=1@O=Luxembourg,Hamilius@L=200405020@"])
    }

    private func stop(_ id: String) -> Stop {
        Stop(
            id: id,
            name: "Stop \(id)",
            location: LocationPoint(latitude: 49.61, longitude: 6.13),
            modes: [.bus],
            dataSource: .gtfs
        )
    }
}

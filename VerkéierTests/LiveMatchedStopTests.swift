import Foundation
import Testing

@testable import Verkeier

struct LiveMatchedStopTests {
    private let timetableStop = Stop(
        id: "200403005",
        name: "Luxembourg, Hamilius",
        location: LocationPoint(name: "Hamilius", latitude: 49.6116, longitude: 6.1300),
        modes: [.bus],
        dataSource: .gtfs,
        gtfsStopID: "200403005"
    )

    @Test func addsTheStationIDOfTheOnlyNearbyStopWithTheSameName() async {
        let service = NearbyStopsService(stops: [
            liveStop(id: "A=1@L=200403005@", name: "Luxembourg, Hamilius", latitude: 49.6117),
            liveStop(id: "A=1@L=200403006@", name: "Luxembourg, Royal", latitude: 49.6118),
        ])

        let matched = await service.liveMatchedStop(for: timetableStop)

        #expect(matched.id == timetableStop.id)
        #expect(matched.gtfsStopID == timetableStop.gtfsStopID)
        #expect(matched.hafasStationIDs == ["A=1@L=200403005@"])
        #expect(matched.liveStationID == "A=1@L=200403005@")
    }

    @Test func keepsTheStopWhenTheNameMatchIsAmbiguous() async {
        let service = NearbyStopsService(stops: [
            liveStop(id: "1", name: "Luxembourg, Hamilius", latitude: 49.6117),
            liveStop(id: "2", name: "Luxembourg, Hamilius", latitude: 49.6115),
        ])

        let matched = await service.liveMatchedStop(for: timetableStop)

        #expect(matched == timetableStop)
    }

    @Test func keepsAStopThatAlreadyHasALiveStation() async {
        let service = NearbyStopsService(stops: [liveStop(id: "other", name: "Luxembourg, Hamilius", latitude: 49.6117)]
        )
        let stop = Stop(
            id: timetableStop.id,
            name: timetableStop.name,
            location: timetableStop.location,
            dataSource: .gtfs,
            gtfsStopID: timetableStop.gtfsStopID,
            hafasStationIDs: ["existing"]
        )

        let matched = await service.liveMatchedStop(for: stop)

        #expect(matched.hafasStationIDs == ["existing"])
    }

    private func liveStop(id: String, name: String, latitude: Double) -> LiveTransitStop {
        LiveTransitStop(
            stationID: id,
            externalID: nil,
            name: name,
            location: LocationPoint(name: name, latitude: latitude, longitude: 6.1300),
            distanceMeters: nil,
            modes: [.bus]
        )
    }
}

private nonisolated struct NearbyStopsService: LiveTransitService {
    let isConfigured = true
    let stops: [LiveTransitStop]
    func nearbyStops(to location: LocationPoint, radiusMeters: Int, limit: Int) async throws -> [LiveTransitStop] {
        stops
    }
    func departureBoard(for stop: Stop, filter: TransitBoardFilter) async throws -> [Departure] { [] }
}

import Foundation
import MobiliteitKit

/// Every stop in the timetable, searchable by a possibly misspelled name.
nonisolated struct StopSearchIndex: Sendable {
    private let stops: [Stop]
    private let names: StopNameIndex

    init(store: GTFSStore) async throws {
        let sources = try await store.allStops()
        var routes: [String: [MobiliteitKit.TransitRoute]] = [:]
        for start in stride(from: 0, to: sources.count, by: GTFSStore.resultLimit) {
            let batch = sources[start..<min(start + GTFSStore.resultLimit, sources.count)]
            // Stops stay findable by name when their lines cannot be read.
            let found = (try? await store.routes(servingStopIDs: batch.map(\.id))) ?? [:]
            routes.merge(found) { first, _ in first }
        }

        stops = sources.map { MobiliteitGTFSService.stop($0, routes: routes[$0.id] ?? []) }
        names = StopNameIndex(
            zip(sources, stops).map { source, stop in
                // Railway stations have few lines, but many riders.
                let importance = (routes[source.id]?.count ?? 0) + (stop.modes.contains(.train) ? 40 : 0)
                return (source.name, importance)
            }
        )
    }

    @concurrent
    func search(_ query: String, limit: Int) async -> [Stop] {
        names.search(query, limit: limit).map { stops[$0] }
    }
}

private extension GTFSStore {
    /// The most rows the store returns, or identifiers it accepts, at once.
    nonisolated static let resultLimit = 500

    /// Reads every stop through the bounded nearby query, splitting areas that
    /// hold more stops than it returns.
    func allStops() async throws -> [TransitStop] {
        struct Area {
            let centre: Coordinate
            /// Half the length of a side, in metres.
            let reach: Double
        }
        // Luxembourg and the places abroad its lines reach, with room to spare.
        var areas = [Area(centre: Coordinate(latitude: 49.75, longitude: 6.15), reach: 200_000)]
        var stops: [String: TransitStop] = [:]
        while let area = areas.popLast() {
            // The circle around the square, a little larger so that none is missed between areas.
            let found = try nearbyStops(
                to: area.centre,
                withinMeters: area.reach * 1.5,
                limit: Self.resultLimit
            )
            if found.count < Self.resultLimit || area.reach < 50 {
                for stop in found { stops[stop.id] = stop }
                continue
            }
            let half = area.reach / 2
            let latitude = half / 111_320
            let longitude = half / (111_320 * cos(area.centre.latitude * .pi / 180))
            for (north, east) in [(-1.0, -1.0), (-1, 1), (1, -1), (1, 1)] {
                let centre = Coordinate(
                    latitude: area.centre.latitude + north * latitude,
                    longitude: area.centre.longitude + east * longitude
                )
                areas.append(Area(centre: centre, reach: half))
            }
        }
        return stops.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }
}

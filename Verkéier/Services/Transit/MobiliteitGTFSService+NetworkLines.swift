import Foundation
import MobiliteitKit

/// The train and tram network drawn on the map, read from the installed feed's shapes.
extension MobiliteitGTFSService {
    func networkLines(for modes: Set<TransportMode>) async -> [TransitNetworkLine] {
        guard !modes.isEmpty, let store = installedStore(),
            let routes = try? await store.routes(limit: 10_000)
        else { return [] }

        var candidates: [TransitNetworkLine] = []
        var seenShapeIDs = Set<String>()
        for route in routes {
            let mode = Self.transportMode(forGTFSRouteType: route.type)
            guard modes.contains(mode), let trips = try? await store.trips(forRouteID: route.id, limit: 10_000)
            else { continue }
            for shapeID in Set(trips.compactMap(\.shapeID)).sorted() where seenShapeIDs.insert(shapeID).inserted {
                guard let shape = try? await store.shape(id: shapeID), shape.coordinates.count >= 2 else { continue }
                candidates.append(
                    TransitNetworkLine(
                        id: shapeID,
                        mode: mode,
                        coordinates: shape.coordinates.map {
                            RouteMapCoordinate(latitude: $0.latitude, longitude: $0.longitude)
                        }
                    )
                )
            }
        }
        // Keep the geometry work off the feed actor so departures stay responsive.
        let lines = await Task.detached(priority: .utility) {
            TransitNetworkLineBuilder.lines(from: candidates)
        }.value
        Self.debugLog(
            "Network lines: kept \(lines.count) of \(candidates.count) shapes for \(modes.map(\.rawValue).sorted())."
        )
        return lines
    }
}

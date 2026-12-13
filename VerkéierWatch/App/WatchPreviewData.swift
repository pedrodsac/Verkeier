import Foundation

/// Fixed stops, departures and a route for previews and the simulator-only
/// demo launch. Never shown in a release build.
nonisolated enum WatchPreviewData {
    static let favourites: [WatchStop] = [
        WatchStop(id: "1", name: "Hamilius", locality: "Luxembourg", liveStationID: "1", isTramStop: false),
        WatchStop(id: "2", name: "Gare Centrale", locality: "Luxembourg", liveStationID: "2", isTramStop: false),
    ]

    static let nearbyStops: [WatchStop] = [
        WatchStop(
            id: "3",
            name: "Luxembourg, Place de Metz",
            locality: nil,
            liveStationID: "3",
            isTramStop: false,
            distanceMeters: 140
        ),
        WatchStop(
            id: "4",
            name: "Luxembourg, Badanstalt",
            locality: nil,
            liveStationID: "4",
            isTramStop: false,
            distanceMeters: 380
        ),
    ]

    static func departures(from now: Date = .now) -> [SharedWidgetDeparture] {
        func row(
            _ line: String,
            _ kind: LineKind,
            _ destination: String,
            _ minutes: Double,
            delay: Int? = 0,
            cancelled: Bool = false,
            platform: String? = nil
        ) -> SharedWidgetDeparture {
            let scheduled = now.addingTimeInterval(minutes * 60)
            return SharedWidgetDeparture(
                id: "\(line)-\(minutes)",
                lineName: line,
                destination: destination,
                scheduledDeparture: scheduled,
                realtimeDeparture: delay.map { scheduled.addingTimeInterval(Double($0) * 60) },
                delayMinutes: delay,
                platform: platform,
                isCancelled: cancelled,
                sourceLabel: "Preview",
                lineKind: kind
            )
        }
        return [
            row("16", .bus, "Luxembourg, Kirchberg", 1.5),
            row("T1", .tram, "Luxexpo", 4, delay: 2),
            row("18", .bus, "Luxembourg, Merl", 7, delay: nil, platform: "B"),
            row("4", .bus, "Luxembourg, Bonnevoie", 11, cancelled: true),
            row("RE 11", .train, "Troisvierges", 14, delay: 5, platform: "3"),
        ]
    }

    static func board(from now: Date = .now) -> SharedDepartureBoard {
        SharedDepartureBoard(stopId: "1", departures: departures(from: now), updatedAt: now, sourceSummary: "Preview")
    }

    /// A walk, a bus, a transfer walk, a tram and a final walk. `startingIn`
    /// moves the start relative to now; negative values are already under way.
    static func route(startingIn minutes: Double = 3, now: Date = .now) -> WatchRoute {
        let start = now.addingTimeInterval(minutes * 60)
        func at(_ offset: Double) -> Date { start.addingTimeInterval(offset * 60) }
        func leg(
            _ id: String,
            _ mode: WatchRoute.Mode,
            _ from: String,
            _ to: String,
            _ depart: Double,
            _ arrive: Double,
            line: String? = nil,
            headsign: String? = nil,
            stops: Int? = nil,
            platform: String? = nil,
            delay: Int? = nil,
            distance: Double? = nil
        ) -> WatchRoute.Leg {
            WatchRoute.Leg(
                id: id,
                mode: mode,
                lineName: line,
                headsign: headsign,
                originName: from,
                destinationName: to,
                departure: at(depart),
                arrival: at(arrive),
                scheduledDeparture: at(depart),
                scheduledArrival: at(arrive),
                platform: platform,
                stopCount: stops,
                distanceMeters: distance,
                delayMinutes: delay,
                isCancelled: false,
                isConnectionAtRisk: false
            )
        }
        return WatchRoute(
            id: "preview",
            originTitle: "Rue de Strasbourg 12",
            destinationTitle: "Philharmonie",
            legs: [
                leg("w1", .walk, "Rue de Strasbourg 12", "Gare Centrale", 0, 4, distance: 320),
                leg(
                    "b1",
                    .bus,
                    "Gare Centrale",
                    "Hamilius",
                    5,
                    12,
                    line: "16",
                    headsign: "Kirchberg",
                    stops: 4,
                    platform: "C",
                    delay: 1
                ),
                leg("w2", .walk, "Hamilius", "Hamilius", 12, 14, distance: 90),
                leg("t1", .tram, "Hamilius", "Philharmonie", 15, 23, line: "T1", headsign: "Luxexpo", stops: 6),
                leg("w3", .walk, "Philharmonie", "Philharmonie", 23, 25, distance: 140),
            ],
            startedAt: now,
            lastUpdated: now
        )
    }

    static func payload(withRoute: Bool) -> WatchSyncPayload {
        WatchSyncPayload(
            favourites: favourites.map {
                var stop = SharedFavouriteStop(id: $0.id, name: $0.name, locality: $0.locality)
                stop.liveStationID = $0.liveStationID
                return stop
            },
            route: withRoute ? route(startingIn: -2) : nil
        )
    }
}

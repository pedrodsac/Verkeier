import Foundation
import Testing

@testable import Verkeier

@MainActor
@Suite("Watch trip planner")
struct WatchTripPlannerTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let stop = Stop(
        id: "hamilius",
        name: "Luxembourg, Hamilius",
        location: LocationPoint(latitude: 49.6117, longitude: 6.1300),
        dataSource: .gtfs,
        gtfsStopID: "hamilius"
    )
    private let request = WatchTripRequest(stopID: "hamilius", latitude: 49.60, longitude: 6.13)

    private func option(
        _ id: String,
        departure: TimeInterval,
        arrival: TimeInterval,
        transit: Bool = true
    )
        -> RouteOption
    {
        let origin = LocationPoint(latitude: 49.60, longitude: 6.13)
        let destination = LocationPoint(latitude: 49.61, longitude: 6.13)
        return .init(
            id: id,
            plan: .init(
                id: id,
                origin: origin,
                destination: destination,
                expectedTravelTime: arrival - departure,
                distanceMeters: nil,
                legs: [
                    .init(
                        id: id,
                        mode: transit ? .bus : .walking,
                        transportKind: transit ? .transit : .walking,
                        origin: origin,
                        destination: destination,
                        departureTime: now.addingTimeInterval(departure),
                        arrivalTime: now.addingTimeInterval(arrival)
                    )
                ],
                dataSource: .local
            ),
            mapOverlay: nil
        )
    }

    private func planner(
        _ result: Result<RouteCalculation, RoutingError>,
        favourite: Stop? = nil,
        started: StartedRoutes
    ) -> WatchTripPlanner {
        let stop = favourite ?? self.stop
        return WatchTripPlanner(
            routeService: FixedRouteService(result: result),
            favourite: { $0 == stop.id ? stop : nil },
            start: { started.routes.append($0) },
            now: { [now] in now }
        )
    }

    @Test func startsTheRecommendedRoute() async {
        let started = StartedRoutes()
        let calculation = RouteCalculation(
            options: [option("early", departure: 60, arrival: 900), option("later", departure: 300, arrival: 1200)],
            selectedOptionID: "later"
        )
        let reply = await planner(.success(calculation), started: started).reply(to: request)

        #expect(started.routes.map(\.id) == ["later"])
        #expect(started.routes.first?.originTitle == "Current Location")
        #expect(started.routes.first?.destinationTitle == "Hamilius")
        guard case .started(let route) = reply else {
            Issue.record("Expected a started route, got \(reply)")
            return
        }
        #expect(route.destinationTitle == "Hamilius")
    }

    @Test func skipsARecommendationThatHasLeft() {
        let calculation = RouteCalculation(
            options: [
                option("gone", departure: -60, arrival: 600),
                option("slow", departure: 120, arrival: 1500),
                option("fast", departure: 180, arrival: 1100),
            ],
            selectedOptionID: "gone"
        )
        #expect(WatchTripPlanner.bestOption(in: calculation, at: now)?.id == "fast")
    }

    @Test func neverStartsAWalkOnlyOrInvalidatedOption() {
        var calculation = RouteCalculation(
            options: [
                option("walk", departure: 0, arrival: 600, transit: false), option("bad", departure: 60, arrival: 700),
            ],
            selectedOptionID: "walk"
        )
        calculation.invalidatedOptionIDs = ["bad"]
        #expect(WatchTripPlanner.bestOption(in: calculation, at: now) == nil)
    }

    @Test func explainsWhyNothingStarted() async {
        let started = StartedRoutes()
        let noTransit = await planner(.failure(.noPublicTransportRoute), started: started).reply(to: request)
        let unknownStop = await planner(.failure(.noRouteFound), started: started)
            .reply(to: WatchTripRequest(stopID: "elsewhere", latitude: 0, longitude: 0))

        #expect(started.routes.isEmpty)
        #expect(noTransit == .failed(WatchTripPlanner.message(for: RoutingError.noPublicTransportRoute)))
        #expect(unknownStop == .failed("This stop is no longer a favourite."))
    }

    @Test func requestAndReplySurviveTheTrip() throws {
        let message = try request.message()
        #expect(WatchTripRequest(message: message) == request)
        #expect(WatchTripRequest(message: ["other": Data()]) == nil)

        let reply = WatchTripReply.failed("No route")
        #expect(WatchTripReply(message: reply.message()) == reply)
    }
}

@MainActor
private final class StartedRoutes {
    var routes: [ActiveRoute] = []
}

private struct FixedRouteService: RouteService {
    let result: Result<RouteCalculation, RoutingError>

    nonisolated func calculateRoute(
        from: LocationPoint,
        to: LocationPoint,
        time: RoutePlanningTime,
        filters: RoutePlannerFilters,
        realtimeRefreshPolicy: RouteRealtimeRefreshPolicy,
        page: RouteSearchPage
    ) async throws -> RouteCalculation {
        try result.get()
    }

    @MainActor func openInAppleMaps(from: LocationPoint, to: LocationPoint) {}
}

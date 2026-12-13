import CoreLocation
import Foundation

/// Starting a route from the wrist to a favourite stop. The watch has no
/// timetable, so iPhone plans the route, starts it and sends it back.
extension HomeModel {
    enum TripState: Equatable {
        case idle
        case locating(WatchStop)
        case planning(WatchStop)
        case failed(WatchStop, String)

        var stop: WatchStop? {
            switch self {
            case .idle: nil
            case .locating(let stop), .planning(let stop), .failed(let stop, _): stop
            }
        }

        var isBusy: Bool {
            switch self {
            case .locating, .planning: true
            case .idle, .failed: false
            }
        }
    }

    func isFavourite(_ stop: WatchStop) -> Bool {
        favourites.contains { $0.id == stop.id }
    }

    /// Finds the wrist, asks iPhone for the best route to `stop` from there,
    /// and shows it once iPhone has started it.
    func startTrip(to stop: WatchStop, link: any WatchPhoneLink, location: WatchLocationService) async {
        guard !trip.isBusy else { return }
        trip = .locating(stop)
        guard let here = await location.currentLocation() else {
            trip = .failed(
                stop,
                location.authorization == .denied
                    ? "Allow location for Verkéier in Settings to plan from here."
                    : "Your location is unavailable."
            )
            return
        }
        guard trip == .locating(stop) else { return }
        trip = .planning(stop)
        let request = WatchTripRequest(
            stopID: stop.id,
            latitude: here.coordinate.latitude,
            longitude: here.coordinate.longitude
        )
        switch await link.requestTrip(request) {
        case .started(let route):
            trip = .idle
            show(startedRoute: route)
        case .failed(let message):
            trip = .failed(stop, message)
        }
    }

    func retryTrip(to stop: WatchStop, link: any WatchPhoneLink, location: WatchLocationService) async {
        trip = .idle
        await startTrip(to: stop, link: link, location: location)
    }

    /// Closes a failed attempt.
    func dismissTrip() {
        guard !trip.isBusy else { return }
        trip = .idle
    }
}

import CoreLocation
import Foundation
import MapKit

/// Turns free-form location text into a coordinate.
protocol PlaceGeocoding: Sendable {
    nonisolated func coordinate(for text: String) async -> LocationPoint?
}

/// Geocodes with MapKit, biased to Luxembourg.
nonisolated struct MapKitPlaceGeocoder: PlaceGeocoding {
    private static let luxembourg = CLLocationCoordinate2D(latitude: 49.6116, longitude: 6.1319)

    func coordinate(for text: String) async -> LocationPoint? {
        if #available(iOS 26.0, *) {
            guard let request = MKGeocodingRequest(addressString: text) else { return nil }
            request.region = MKCoordinateRegion(
                center: Self.luxembourg,
                latitudinalMeters: 120_000,
                longitudinalMeters: 120_000
            )
            guard let item = try? await request.mapItems.first else { return nil }
            let coordinate = item.location.coordinate
            return LocationPoint(name: item.name, latitude: coordinate.latitude, longitude: coordinate.longitude)
        } else {
            let region = CLCircularRegion(center: Self.luxembourg, radius: 60_000, identifier: "luxembourg")
            guard let placemark = try? await CLGeocoder().geocodeAddressString(text, in: region).first,
                let location = placemark.location
            else { return nil }
            return LocationPoint(
                name: placemark.name,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
        }
    }
}

/// Whether public transport serves a place.
protocol TransitCoverage: Sendable {
    nonisolated func covers(_ point: LocationPoint) async -> Bool
}

/// A place is covered when a timetable stop is within walking distance.
nonisolated struct TimetableTransitCoverage: TransitCoverage {
    let gtfsService: any GTFSService
    var radiusMeters: Double = 1_500

    func covers(_ point: LocationPoint) async -> Bool {
        !(await gtfsService.nearbyStops(to: point, radiusMeters: radiusMeters, limit: 1)).isEmpty
    }
}

/// Finds where a calendar event takes place, if transit can get there.
///
/// Prefers the coordinate Calendar stored, then geocodes the location text.
/// Places transit does not serve, such as events abroad, get no reminder.
nonisolated struct EventDestinationResolver: Sendable {
    let geocoder: any PlaceGeocoding
    let coverage: any TransitCoverage
    let store: CommuteReminderStore

    nonisolated enum Resolution: Equatable, Sendable {
        case place(CommuteDestination)
        /// Online, abroad, or not a place public transport serves.
        case noPlace
        /// Only a geocoding lookup could tell, and it was not allowed.
        case needsLookup
    }

    func destination(for event: CalendarEventSnapshot) async -> CommuteDestination? {
        if case .place(let destination) = await resolve(event, allowLookup: true) {
            return destination
        }
        return nil
    }

    /// - Parameter allowLookup: `false` on a location wake, which has only a
    ///   few seconds: then only the event's coordinate and cached lookups count.
    func resolve(_ event: CalendarEventSnapshot, allowLookup: Bool) async -> Resolution {
        let name = Self.placeName(for: event)
        if let coordinate = event.coordinate {
            let destination = CommuteDestination(
                name: name,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
            return await isCovered(destination) ? .place(destination) : .noPlace
        }

        guard let text = event.locationText?.trimmingCharacters(in: .whitespacesAndNewlines),
            Self.looksLikePlace(text)
        else { return .noPlace }

        if let cached = store.cachedDestination(for: text) {
            return cached.destination.map(Resolution.place) ?? .noPlace
        }
        guard allowLookup else { return .needsLookup }
        var destination: CommuteDestination?
        if let point = await geocoder.coordinate(for: text) {
            let candidate = CommuteDestination(name: name, latitude: point.latitude, longitude: point.longitude)
            destination = await isCovered(candidate) ? candidate : nil
        }
        store.cacheDestination(destination, for: text)
        return destination.map(Resolution.place) ?? .noPlace
    }

    private func isCovered(_ destination: CommuteDestination) async -> Bool {
        await coverage.covers(destination.locationPoint)
    }

    /// The first line of the location: Calendar often appends the address.
    static func placeName(for event: CalendarEventSnapshot) -> String {
        let firstLine = event.locationText?
            .split(whereSeparator: \.isNewline)
            .first
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if let firstLine, !firstLine.isEmpty { return firstLine }
        return event.coordinate?.name ?? event.displayTitle
    }

    /// Rejects text that is clearly not somewhere to travel to.
    static func looksLikePlace(_ text: String) -> Bool {
        guard text.count >= 3 else { return false }
        let lowered = text.lowercased()
        if lowered.contains("://") || lowered.hasPrefix("www.") { return false }
        let online = ["zoom", "teams", "microsoft teams", "google meet", "webex", "facetime", "skype", "online"]
        return !online.contains { service in
            lowered == service || lowered.contains("\(service) meeting") || lowered.contains("\(service) call")
        }
    }
}

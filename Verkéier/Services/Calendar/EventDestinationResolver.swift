import CoreLocation
import Foundation
import MapKit

/// Turns free-form location text into a coordinate.
protocol PlaceGeocoding: Sendable {
    /// Returns `nil` when no place matches the text. Throws when the lookup
    /// itself failed, such as without a network, so it can be tried again.
    nonisolated func coordinate(for text: String) async throws -> LocationPoint?
}

/// Geocodes with MapKit, biased to Luxembourg.
nonisolated struct MapKitPlaceGeocoder: PlaceGeocoding {
    private static let luxembourg = CLLocationCoordinate2D(latitude: 49.6116, longitude: 6.1319)

    func coordinate(for text: String) async throws -> LocationPoint? {
        if #available(iOS 26.0, *) {
            guard let request = MKGeocodingRequest(addressString: text) else { return nil }
            request.region = MKCoordinateRegion(
                center: Self.luxembourg,
                latitudinalMeters: 120_000,
                longitudinalMeters: 120_000
            )
            let items: [MKMapItem]
            do {
                items = try await request.mapItems
            } catch let error as MKError where error.code == .placemarkNotFound {
                return nil
            }
            guard let item = items.first else { return nil }
            let coordinate = item.location.coordinate
            return LocationPoint(name: item.name, latitude: coordinate.latitude, longitude: coordinate.longitude)
        } else {
            let region = CLCircularRegion(center: Self.luxembourg, radius: 60_000, identifier: "luxembourg")
            let placemarks: [CLPlacemark]
            do {
                placemarks = try await CLGeocoder().geocodeAddressString(text, in: region)
            } catch let error as CLError where error.code == .geocodeFoundNoResult {
                return nil
            }
            guard let location = placemarks.first?.location else { return nil }
            return LocationPoint(
                name: placemarks.first?.name,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
        }
    }
}

/// Whether public transport serves a place.
protocol TransitCoverage: Sendable {
    /// `nil` when it cannot tell yet, such as before the timetable is installed.
    nonisolated func covers(_ point: LocationPoint) async -> Bool?
}

/// A place is covered when a timetable stop is within walking distance.
nonisolated struct TimetableTransitCoverage: TransitCoverage {
    let gtfsService: any GTFSService
    var radiusMeters: Double = 1_500

    func covers(_ point: LocationPoint) async -> Bool? {
        if !(await gtfsService.nearbyStops(to: point, radiusMeters: radiusMeters, limit: 1)).isEmpty {
            return true
        }
        // No stops nearby means nothing while the timetable is missing.
        return await gtfsService.feedStatus().isReady ? false : nil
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
            return await isCovered(destination) == true ? .place(destination) : .noPlace
        }

        guard let text = event.locationText?.trimmingCharacters(in: .whitespacesAndNewlines),
            Self.looksLikePlace(text)
        else { return .noPlace }

        if let cached = store.cachedDestination(for: text) {
            return cached.destination.map(Resolution.place) ?? .noPlace
        }
        guard allowLookup else { return .needsLookup }
        let point: LocationPoint?
        do {
            point = try await geocoder.coordinate(for: text)
        } catch {
            // A failed lookup says nothing about the place: try again next time.
            return .noPlace
        }
        guard let point else {
            store.cacheDestination(nil, for: text)
            return .noPlace
        }
        let candidate = CommuteDestination(name: name, latitude: point.latitude, longitude: point.longitude)
        switch await isCovered(candidate) {
        case true?:
            store.cacheDestination(candidate, for: text)
            return .place(candidate)
        case false?:
            store.cacheDestination(nil, for: text)
            return .noPlace
        case nil:
            // Coverage is unknown until the timetable is installed: don't remember.
            return .noPlace
        }
    }

    private func isCovered(_ destination: CommuteDestination) async -> Bool? {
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

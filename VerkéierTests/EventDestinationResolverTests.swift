import Foundation
import Testing

@testable import Verkeier

@Suite("Event destination resolver")
struct EventDestinationResolverTests {
    private let geocoded = LocationPoint(name: "Kirchberg", latitude: 49.63, longitude: 6.16)

    private func resolver(
        geocoder: FakeGeocoder,
        covered: Bool = true,
        store: CommuteReminderStore = CommuteFixtures.temporaryStore()
    ) -> EventDestinationResolver {
        EventDestinationResolver(geocoder: geocoder, coverage: FixedCoverage(covered: covered), store: store)
    }

    @Test func usesTheCalendarCoordinateWithoutGeocoding() async {
        let geocoder = FakeGeocoder(geocoded)
        let event = CommuteFixtures.event(coordinate: LocationPoint(latitude: 49.61, longitude: 6.13))

        let destination = await resolver(geocoder: geocoder).destination(for: event)

        #expect(destination == CommuteDestination(name: "Dentist Kirchberg", latitude: 49.61, longitude: 6.13))
        #expect(geocoder.queries.isEmpty)
    }

    @Test func geocodesTheLocationTextOnce() async {
        let geocoder = FakeGeocoder(geocoded)
        let resolver = resolver(geocoder: geocoder)
        let event = CommuteFixtures.event()

        let first = await resolver.destination(for: event)
        let second = await resolver.destination(for: event)

        #expect(first?.latitude == 49.63)
        #expect(first?.name == "Dentist Kirchberg")
        #expect(second == first)
        #expect(geocoder.queries.count == 1)
    }

    @Test func placesTransitDoesNotServeGetNoReminderAndAreNotGeocodedAgain() async {
        let geocoder = FakeGeocoder(geocoded)
        let resolver = resolver(geocoder: geocoder, covered: false)
        let event = CommuteFixtures.event(locationText: "Hotel Adlon, Berlin")

        #expect(await resolver.destination(for: event) == nil)
        #expect(await resolver.destination(for: event) == nil)
        #expect(geocoder.queries.count == 1)
    }

    @Test func onlineMeetingsAreNotPlaces() {
        #expect(!EventDestinationResolver.looksLikePlace("Zoom"))
        #expect(!EventDestinationResolver.looksLikePlace("Microsoft Teams Meeting"))
        #expect(!EventDestinationResolver.looksLikePlace("Online"))
        #expect(!EventDestinationResolver.looksLikePlace("https://meet.example.com/abc"))
        #expect(EventDestinationResolver.looksLikePlace("Zoom Café, Grand-Rue"))
        #expect(EventDestinationResolver.looksLikePlace("Gare Centrale"))
    }
}

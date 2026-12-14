import Foundation
import Testing

@testable import Verkeier

@Suite("Event destination resolver")
struct EventDestinationResolverTests {
    private let geocoded = LocationPoint(name: "Kirchberg", latitude: 49.63, longitude: 6.16)

    private func resolver(
        geocoder: FakeGeocoder,
        covered: Bool? = true,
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

    @Test func aFailedLookupIsTriedAgain() async {
        let store = CommuteFixtures.temporaryStore()
        let event = CommuteFixtures.event()

        let offline = resolver(geocoder: FakeGeocoder(nil, fails: true), store: store)
        #expect(await offline.destination(for: event) == nil)

        let online = FakeGeocoder(geocoded)
        #expect(await resolver(geocoder: online, store: store).destination(for: event)?.latitude == 49.63)
        #expect(online.queries.count == 1)
    }

    @Test func placesAreNotRememberedAsUnservedBeforeTheTimetableIsInstalled() async {
        let store = CommuteFixtures.temporaryStore()
        let event = CommuteFixtures.event()

        let installing = resolver(geocoder: FakeGeocoder(geocoded), covered: nil, store: store)
        #expect(await installing.destination(for: event) == nil)

        let geocoder = FakeGeocoder(geocoded)
        #expect(await resolver(geocoder: geocoder, store: store).destination(for: event) != nil)
        #expect(geocoder.queries.count == 1)
    }

    @Test func noPlaceIsForgottenAfterADay() {
        let store = CommuteFixtures.temporaryStore()
        store.cacheDestination(nil, for: "Somewhere")
        let found = CommuteDestination(name: "Gare", latitude: 49.6, longitude: 6.13)
        store.cacheDestination(found, for: "Gare")
        let later = Date().addingTimeInterval(CommuteReminderStore.noPlaceLifetime + 60)

        #expect(store.cachedDestination(for: "Somewhere") != nil)
        #expect(store.cachedDestination(for: "Somewhere", now: later) == nil)
        #expect(store.cachedDestination(for: "Gare", now: later)?.destination == found)
    }

    @Test func withoutLookupsOnlyKnownPlacesResolve() async {
        let geocoder = FakeGeocoder(geocoded)
        let resolver = resolver(geocoder: geocoder)
        let event = CommuteFixtures.event()

        #expect(await resolver.resolve(event, allowLookup: false) == .needsLookup)
        #expect(geocoder.queries.isEmpty)

        _ = await resolver.destination(for: event)
        let cached = await resolver.resolve(event, allowLookup: false)
        #expect(cached == .place(CommuteDestination(name: "Dentist Kirchberg", latitude: 49.63, longitude: 6.16)))
        #expect(geocoder.queries.count == 1)

        let online = CommuteFixtures.event(locationText: "Zoom")
        #expect(await resolver.resolve(online, allowLookup: false) == .noPlace)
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

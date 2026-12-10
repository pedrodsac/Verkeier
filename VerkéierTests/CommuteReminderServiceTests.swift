import CoreLocation
import Foundation
import Testing
import UserNotifications

@testable import Verkeier

@MainActor
@Suite("Commute reminder service")
struct CommuteReminderServiceTests {
    private let event = CommuteFixtures.event()
    private let here = CLLocation(latitude: 49.6000, longitude: 6.1100)

    private struct Harness {
        let service: CommuteReminderService
        let center: FakeCommuteNotificationCenter
        let routes: CountingRouteService
        let store: CommuteReminderStore
        let scheduler: FakeCommuteRefreshScheduler
        let locationWakes: FakeCommuteLocationWakes
        let geocoder: FakeGeocoder
    }

    private func harness(
        events: [CalendarEventSnapshot]? = nil,
        result: Result<RouteCalculation, RoutingError>? = nil,
        calendarAccess: CalendarAccess = .granted,
        covered: Bool = true,
        enabled: Bool = true,
        liveDelay: Duration? = nil,
        updatesWhenMoving: Bool = false,
        alwaysLocation: Bool = true
    ) -> Harness {
        let store = CommuteFixtures.temporaryStore()
        var settings = CommuteFixtures.settings()
        settings.isEnabled = enabled
        settings.updatesWhenMoving = updatesWhenMoving
        store.settings = settings
        let center = FakeCommuteNotificationCenter()
        let routes = CountingRouteService(
            result
                ?? .success(
                    RouteCalculation(
                        options: [CommuteFixtures.option("bus", leave: 20, arrive: 50)],
                        selectedOptionID: "bus"
                    )
                ),
            liveDelay: liveDelay
        )
        let scheduler = FakeCommuteRefreshScheduler()
        let locationWakes = FakeCommuteLocationWakes(alwaysAllowed: alwaysLocation)
        let geocoder = FakeGeocoder(CommuteFixtures.destination.locationPoint)
        let service = CommuteReminderService(
            calendarService: FixtureCalendarEventService(accessState: calendarAccess, eventList: events ?? [event]),
            resolver: EventDestinationResolver(
                geocoder: geocoder,
                coverage: FixedCoverage(covered: covered),
                store: store
            ),
            routeService: routes,
            notificationCenter: center,
            scheduler: scheduler,
            locationWakes: locationWakes,
            store: store,
            content: CommuteFixtures.content,
            now: { CommuteFixtures.now }
        )
        return Harness(
            service: service,
            center: center,
            routes: routes,
            store: store,
            scheduler: scheduler,
            locationWakes: locationWakes,
            geocoder: geocoder
        )
    }

    @Test func schedulesTheLeaveReminderArrivingBeforeTheEvent() async {
        let h = harness()

        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        #expect(h.routes.calls == [.arriveBy(CommuteFixtures.minutes(55))])
        let request = try! #require(h.center.added.first)
        #expect(request.identifier == CommuteReminderPlanner.leaveIdentifier(event.occurrenceKey))
        #expect(request.content.title == "Leave by 08:20 for Dentist")
        #expect(request.content.interruptionLevel == .timeSensitive)
        #expect(request.content.categoryIdentifier == CommuteReminderNotification.categoryIdentifier)
        #expect(h.service.status == .scheduled(eventTitle: "Dentist", leaveBy: CommuteFixtures.minutes(20)))
        #expect(h.store.record?.eventKey == event.occurrenceKey)
    }

    @Test func refreshesCloseTogetherAreSkippedUnlessForced() async {
        let h = harness()

        await h.service.refresh(origin: here, filters: RoutePlannerFilters())
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())
        #expect(h.routes.calls.count == 1)

        await h.service.refresh(origin: here, filters: RoutePlannerFilters(), force: true)
        #expect(h.routes.calls.count == 2)
    }

    @Test func usesTheLastKnownOriginWithoutAFreshFix() async {
        let h = harness()
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        await h.service.refresh(origin: nil, filters: RoutePlannerFilters(), force: true)
        #expect(h.routes.calls.count == 2)
    }

    @Test func needsALocationTheFirstTime() async {
        let h = harness()
        await h.service.refresh(origin: nil, filters: RoutePlannerFilters())

        #expect(h.service.status == .needsLocation)
        #expect(h.routes.calls.isEmpty)
    }

    @Test func noRouteFoundTellsTheRider() async {
        let h = harness(result: .failure(.noRouteFound))
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        #expect(h.service.status == .noRoute(eventTitle: "Dentist"))
        #expect(h.center.added.first?.identifier == CommuteReminderPlanner.noRouteIdentifier(event.occurrenceKey))
    }

    @Test func anUnavailableTimetableKeepsWhatIsScheduled() async {
        let h = harness()
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())
        let removedBefore = h.center.removed
        h.routes.result = .failure(.timetableUnavailable)
        await h.service.refresh(origin: here, filters: RoutePlannerFilters(), force: true)

        #expect(h.center.removed == removedBefore)
        #expect(h.store.record?.leaveBy == CommuteFixtures.minutes(20))
        #expect(h.service.status == .timetableUnavailable)
    }

    @Test func eventsTransitDoesNotReachClearTheReminder() async {
        let h = harness(covered: false)
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        #expect(h.service.status == .noUpcomingEvent)
        #expect(h.routes.calls.isEmpty)
        #expect(h.center.added.isEmpty)
    }

    @Test func alreadyAtThePlaceGetsNoReminder() async {
        let h = harness()
        let atTheDentist = CLLocation(
            latitude: CommuteFixtures.destination.latitude,
            longitude: CommuteFixtures.destination.longitude
        )
        await h.service.refresh(origin: atTheDentist, filters: RoutePlannerFilters())

        #expect(h.service.status == .noUpcomingEvent)
        #expect(h.routes.calls.isEmpty)
    }

    @Test func turningOffRemovesTheReminders() async {
        let h = harness()
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        h.service.disable()

        #expect(Set(h.center.removed) == Set(CommuteReminderPlanner.identifiers(for: event.occurrenceKey)))
        #expect(h.store.record == nil)
        #expect(h.store.settings.isEnabled == false)
        #expect(h.service.status == .off)
    }

    @Test func skippingAnEventRemovesItsRemindersAndMovesOn() async {
        let later = CommuteFixtures.event(id: "lunch", title: "Lunch", startsIn: 150)
        let h = harness(events: [event, later])
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        h.service.skipEvent(withKey: event.occurrenceKey)
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        #expect(h.center.removed.contains(CommuteReminderPlanner.leaveIdentifier(event.occurrenceKey)))
        #expect(h.store.record?.eventKey == later.occurrenceKey)
    }

    @Test func withoutCalendarAccessNothingIsPlanned() async {
        let h = harness(calendarAccess: .denied)
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        #expect(h.service.status == .needsCalendarAccess)
        #expect(h.routes.calls.isEmpty)
    }

    @Test func turningOnAsksForAccessAndSaves() async {
        let h = harness(enabled: false)
        await h.service.enable()

        #expect(h.store.settings.isEnabled)
        #expect(h.service.calendars.map(\.id) == ["home", "work"])
    }

    @Test func turningOnWithoutNotificationsStaysOff() async {
        let h = harness(enabled: false)
        h.center.authorization = .denied
        await h.service.enable()

        #expect(!h.store.settings.isEnabled)
        #expect(h.service.status == .needsNotificationAccess)
    }
}

@Suite("Commute reminder notification")
struct CommuteReminderNotificationTests {
    @Test func tappingOpensThePlannerArrivingInTime() {
        let request = CommuteNotificationRequest(
            identifier: "id",
            title: "t",
            body: "b",
            fireDate: nil,
            destination: CommuteFixtures.destination,
            arriveBy: CommuteFixtures.minutes(55),
            eventKey: "key"
        )
        let userInfo = CommuteReminderNotification.userInfo(for: request)

        #expect(
            CommuteReminderNotification.handoff(from: userInfo)
                == .planRouteArrivingBy(
                    name: "Dentist Kirchberg",
                    latitude: 49.63,
                    longitude: 6.16,
                    arriveBy: CommuteFixtures.minutes(55)
                )
        )
        #expect(CommuteReminderNotification.eventKey(from: userInfo) == "key")
    }

    @Test func theHandoffSurvivesBeingSaved() throws {
        let handoff = TransitIntentHandoff.planRouteArrivingBy(
            name: "Dentist",
            latitude: 49.63,
            longitude: 6.16,
            arriveBy: CommuteFixtures.now
        )
        let data = try JSONEncoder().encode(handoff)
        #expect(try JSONDecoder().decode(TransitIntentHandoff.self, from: data) == handoff)
    }
}

// MARK: - Background refresh

extension CommuteReminderServiceTests {
    @Test func everyRefreshAsksForTheNextBackgroundRun() async {
        let h = harness()

        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        // The reminder fires at 08:10, too soon for a run 20 min before it.
        #expect(h.scheduler.requests == [CommuteFixtures.minutes(5)])
    }

    @Test func withNoEventItChecksAgainInAnHour() async {
        let h = harness(events: [])

        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        #expect(h.scheduler.requests == [CommuteFixtures.minutes(60)])
    }

    @Test func turningOffCancelsTheBackgroundRun() async {
        let h = harness()

        h.service.disable()
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())
        h.service.scheduleBackgroundRefresh()

        #expect(h.scheduler.cancelCount == 1)
        #expect(h.scheduler.requests.isEmpty)
    }

    @Test func slowLiveDataFallsBackToTheTimetable() async {
        let h = harness(liveDelay: .seconds(30))

        await h.service.refresh(
            origin: here,
            filters: RoutePlannerFilters(),
            liveDataTimeout: .milliseconds(50)
        )

        #expect(h.routes.policies == [.forceRefresh, .scheduleOnly])
        #expect(h.service.status == .scheduled(eventTitle: "Dentist", leaveBy: CommuteFixtures.minutes(20)))
    }

    @Test func fastLiveDataIsUsedAsIs() async {
        let h = harness()

        await h.service.refresh(
            origin: here,
            filters: RoutePlannerFilters(),
            liveDataTimeout: .seconds(5)
        )

        #expect(h.routes.policies == [.forceRefresh])
    }
}

// MARK: - Location wakes

extension CommuteReminderServiceTests {
    @Test func aPendingReminderWakesOnMovesWhenOptedIn() async {
        let h = harness(updatesWhenMoving: true)

        await h.service.refresh(origin: here, filters: RoutePlannerFilters())

        #expect(h.locationWakes.isMonitoring)
    }

    @Test func movesAreIgnoredWithoutTheOptInOrAlwaysLocation() async {
        let notOptedIn = harness()
        await notOptedIn.service.refresh(origin: here, filters: RoutePlannerFilters())
        #expect(!notOptedIn.locationWakes.isMonitoring)

        let whenInUseOnly = harness(updatesWhenMoving: true, alwaysLocation: false)
        await whenInUseOnly.service.refresh(origin: here, filters: RoutePlannerFilters())
        #expect(!whenInUseOnly.locationWakes.isMonitoring)
    }

    @Test func nothingPlannedOrTurnedOffStopsWaking() async {
        let h = harness(updatesWhenMoving: true)
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())
        #expect(h.locationWakes.isMonitoring)

        h.service.disable()

        #expect(!h.locationWakes.isMonitoring)
    }

    @Test func optingInAsksForAlwaysLocation() async {
        let h = harness(alwaysLocation: false)
        var settings = h.service.settings
        settings.updatesWhenMoving = true

        h.service.update(settings)

        #expect(h.locationWakes.authorizationRequests == 1)
    }

    @Test func aWakeNeverLooksUpANewPlace() async {
        let h = harness(updatesWhenMoving: true)

        await h.service.refresh(
            origin: here,
            filters: RoutePlannerFilters(),
            liveDataTimeout: .seconds(5),
            allowPlaceLookup: false
        )

        #expect(h.geocoder.queries.isEmpty)
        #expect(h.routes.calls.isEmpty)
        #expect(h.center.removed.isEmpty)
    }

    @Test func aWakeReplansFromWhereTheRiderIs() async {
        let h = harness(updatesWhenMoving: true)
        await h.service.refresh(origin: here, filters: RoutePlannerFilters())
        let moved = CLLocation(latitude: 49.6100, longitude: 6.1300)

        await h.service.refresh(
            origin: moved,
            filters: RoutePlannerFilters(),
            allowPlaceLookup: false,
            force: true
        )

        #expect(h.routes.calls.count == 2)
        #expect(h.geocoder.queries.count == 1)
        #expect(h.store.lastOrigin?.latitude == 49.6100)
    }
}

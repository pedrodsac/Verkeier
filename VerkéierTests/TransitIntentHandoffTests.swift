import Foundation
import Testing
import UIKit
@testable import Verkeier

@Suite("System integration")
@MainActor
struct TransitIntentHandoffTests {
    private let defaults: UserDefaults
    private let store: TransitIntentHandoffStore

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "TransitIntentHandoff-\(UUID())"))
        store = TransitIntentHandoffStore(defaults: defaults)
    }

    // MARK: Handoffs

    @Test(arguments: [
        TransitIntentHandoff.showNearbyStops, .openFavouriteStop(stopId: "a"), .planRoute(destinationName: "Kirchberg"),
        .openScreen(.alerts), .search(query: "Gare"), .planRouteToStop(stopId: "a"), .openCommute(id: "work"),
    ])
    func aHandoffIsReadOnce(_ handoff: TransitIntentHandoff) {
        TransitIntentHandoff.save(handoff, store: store)
        #expect(TransitIntentHandoff.consumePending(from: store) == handoff)
        #expect(TransitIntentHandoff.consumePending(from: store) == nil)
    }

    @Test func savingTellsAMapThatIsAlreadyOpen() async {
        await confirmation { saved in
            let observer = NotificationCenter.default.addObserver(
                forName: TransitIntentHandoff.didSaveNotification, object: nil, queue: nil
            ) { _ in
                saved()
            }
            TransitIntentHandoff.save(.showNearbyStops, store: store)
            NotificationCenter.default.removeObserver(observer)
        }
    }

    @Test func anUnreadableHandoffIsDropped() {
        store.save("not a handoff", forKey: "TransitIntentHandoff")
        #expect(TransitIntentHandoff.consumePending(from: store) == nil)
        #expect(defaults.data(forKey: "TransitIntentHandoff") == nil)
    }

    @Test(arguments: TransitScreen.allCases)
    func screensHaveLinks(_ screen: TransitScreen) {
        let link = TransitDeepLink.openScreen(screen)
        #expect(TransitDeepLink(url: link.url) == link)
    }

    @Test func tappingAWidgetOnlyOpensTheStop() {
        let url = TransitDeepLink.showDepartures(stopId: "a").url
        #expect(TransitIntentHandoff(url: url) == .openFavouriteStop(stopId: "a"))
    }

    @Test func tappingTheTripOpensNavigation() {
        let link = TransitDeepLink.openNavigation
        #expect(TransitDeepLink(url: link.url) == link)
        #expect(TransitIntentHandoff(url: link.url) == .openNavigation)
    }

    // MARK: Home Screen quick actions

    @Test func quickActionsStartWithTheFirstFavourites() {
        let favourites = ["a", "b", "c"].map { IntentStop(stop: stop($0)) }
        let items = HomeScreenQuickActions.items(favourites: favourites)
        #expect(items.count == 4)
        #expect(items.prefix(2).map(\.localizedTitle) == ["Stop a", "Stop b"])
        #expect(HomeScreenQuickActions.open(items[1], store: store))
        #expect(TransitIntentHandoff.consumePending(from: store) == .openFavouriteStop(stopId: "b"))
        #expect(HomeScreenQuickActions.open(items[3], store: store))
        #expect(TransitIntentHandoff.consumePending(from: store) == .openScreen(.plan))
    }

    @Test func anotherAppsQuickActionIsIgnored() {
        let item = UIApplicationShortcutItem(type: "other", localizedTitle: "Other")
        #expect(!HomeScreenQuickActions.open(item, store: store))
        #expect(TransitIntentHandoff.consumePending(from: store) == nil)
    }

    // MARK: Continuing on another device

    @Test func aStopContinuesOnADeviceThatHasNeverSeenIt() {
        let knownStops = KnownStopStore(defaults: defaults)
        let activity = NSUserActivity(activityType: StopUserActivity.type)
        StopUserActivity.describe(stop("a"), in: activity)
        #expect(activity.isEligibleForHandoff)
        #expect(StopUserActivity.handoff(from: activity, knownStops: knownStops) == .openFavouriteStop(stopId: "a"))
        #expect(knownStops.stop(withID: "a")?.name == "Stop a")
        #expect(StopUserActivity.handoff(from: NSUserActivity(activityType: "other"), knownStops: knownStops) == nil)
    }

    // MARK: Known stops

    @Test func knownStopsForgetTheOldest() {
        let knownStops = KnownStopStore(defaults: defaults)
        knownStops.remember((0..<60).map { stop("\($0)") })
        knownStops.remember([stop("new"), stop("59")])
        #expect(knownStops.stop(withID: "new") != nil)
        #expect(knownStops.stop(withID: "59") != nil)
        #expect(knownStops.stop(withID: "58") == nil)
    }

    // MARK: Spotlight and shortcuts

    @Test func removedFavouritesLeaveSpotlight() {
        #expect(FavouriteStopSpotlightIndexer.removedIDs(indexed: ["a", "b"], current: ["b", "c"]) == ["a"])
    }

    @Test func theSystemAcceptsTheShortcuts() {
        #expect(VerkéierShortcuts.appShortcuts.count <= 10)
    }

    private func stop(_ id: String) -> Stop {
        Stop(
            id: id,
            name: "Stop \(id)",
            location: LocationPoint(latitude: 49.61, longitude: 6.13),
            modes: [.bus],
            dataSource: .gtfs
        )
    }
}

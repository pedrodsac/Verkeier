import AppIntents
import Foundation

/// The stop on screen, as the system sees it: Siri resolves "this stop" to it,
/// and another of the rider's devices can continue from it.
@MainActor
enum StopUserActivity {
    static let type = "dev.pedrocordeiro.Verkeier.viewStop"
    private static let stopKey = "stop"

    static func describe(_ stop: Stop, in activity: NSUserActivity) {
        activity.title = stop.displayName
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = false
        if #available(iOS 18.2, *) {
            activity.appEntityIdentifier = EntityIdentifier(for: FavouriteStopEntity.self, identifier: stop.id)
        }
        if let data = try? JSONEncoder().encode(stop) {
            activity.addUserInfoEntries(from: [stopKey: data])
        }
    }

    /// What to open to continue from another device, which may know a stop this
    /// one has never seen.
    static func handoff(
        from activity: NSUserActivity,
        knownStops: KnownStopStore = .shared
    ) -> TransitIntentHandoff? {
        guard let data = activity.userInfo?[stopKey] as? Data,
            let stop = try? JSONDecoder().decode(Stop.self, from: data)
        else { return nil }
        knownStops.remember([stop])
        return .openFavouriteStop(stopId: stop.id)
    }
}

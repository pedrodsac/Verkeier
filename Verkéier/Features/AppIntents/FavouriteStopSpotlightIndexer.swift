import AppIntents
import CoreSpotlight
import Foundation

/// Keeps the favourite stops in Spotlight. Each is indexed as its App Intents
/// entity, so Siri can use it too and tapping it runs ``OpenStopIntent``.
@MainActor
enum FavouriteStopSpotlightIndexer {
    /// Older releases indexed plain items under this domain.
    private static let legacyDomainIdentifier = "lu.verkeier.favouritestop"
    private static let indexedIDsKey = "SpotlightIndexedStopIDs"
    private static var update: Task<Void, Never>?

    /// Replaces the indexed favourites with `stops`. Updates run one at a time.
    /// Entities can be indexed from iOS 18; earlier releases keep no favourites in Spotlight.
    static func index(_ stops: [FavouriteStopEntity], defaults: UserDefaults = .standard) {
        guard #available(iOS 18.0, *) else { return }
        let previous = update
        update = Task {
            await previous?.value
            let index = CSSearchableIndex.default()
            let indexedIDs = defaults.stringArray(forKey: indexedIDsKey)
            if indexedIDs == nil {
                try? await index.deleteSearchableItems(withDomainIdentifiers: [legacyDomainIdentifier])
            }
            let removed = removedIDs(indexed: indexedIDs ?? [], current: stops.map(\.id))
            do {
                if !removed.isEmpty {
                    try await index.deleteAppEntities(identifiedBy: removed, ofType: FavouriteStopEntity.self)
                }
                try await index.indexAppEntities(stops)
                defaults.set(stops.map(\.id), forKey: indexedIDsKey)
            } catch {
                // Kept as they were, so the next change tries again.
            }
        }
    }

    static func removedIDs(indexed: [String], current: [String]) -> [String] {
        let current = Set(current)
        return indexed.filter { !current.contains($0) }
    }
}

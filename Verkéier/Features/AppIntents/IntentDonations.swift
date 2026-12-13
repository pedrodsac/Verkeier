import AppIntents

/// Tells the system what the rider did in the app, so it can suggest the same
/// at the right time and place. Only for things done in the app: the system
/// already knows what Siri and Shortcuts ran.
@MainActor
enum IntentDonations {
    static func didOpen(_ stop: Stop) {
        // An address or place has no departures to come back to.
        guard stop.dataSource != .mapKit, stop.dataSource != .mock else { return }
        donate(OpenStopIntent(target: FavouriteStopEntity(IntentStop(stop: stop))))
    }

    static func didTrackDeparture(from stop: Stop) {
        donate(TrackNextDepartureIntent(stop: FavouriteStopEntity(IntentStop(stop: stop))))
    }

    static func didPlan(commuteWithID id: String, from commutes: [RouteCommutePreset]) {
        guard let commute = commutes.first(where: { $0.id == id }) else { return }
        donate(PlanCommuteIntent(commute: CommuteEntity(commute)))
    }

    /// Forgets everything donated, so nothing the rider deleted is suggested.
    static func deleteAll() {
        let intents: [any AppIntent.Type] = [
            OpenStopIntent.self, TrackNextDepartureIntent.self, PlanCommuteIntent.self,
        ]
        Task {
            for intent in intents {
                _ = try? await IntentDonationManager.shared.deleteDonations(matching: .intentType(intent))
            }
        }
    }

    private static func donate(_ intent: some AppIntent) {
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }
}

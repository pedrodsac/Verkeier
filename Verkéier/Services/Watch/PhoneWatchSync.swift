import Foundation
import WatchConnectivity

/// Keeps the Apple Watch app current with the rider's favourite stops and the
/// route they started.
///
/// Both travel as one ``WatchSyncPayload`` in the WatchConnectivity
/// application context, which the system delivers even when the watch app is
/// closed and keeps only the latest copy of. The watch fetches departures
/// itself, so nothing time-critical depends on the phone being nearby.
@MainActor
final class PhoneWatchSync: NSObject {
    static let shared = PhoneWatchSync()

    /// Plans and starts a route when the watch asks for one. Set before
    /// ``activate()``: a request can be what launched the app.
    var tripHandler: (@MainActor (WatchTripRequest) async -> WatchTripReply)?

    private var favourites: [SharedFavouriteStop] = []
    private var route: WatchRoute?
    private var lastSent: WatchSyncPayload?
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    /// Starts the session. Safe to call more than once.
    func activate() {
        guard let session, session.delegate == nil else { return }
        favourites = SharedTransitDataStore.favouriteStops()
        session.delegate = self
        session.activate()
    }

    /// Sends the favourites the app last saved for widgets and controls.
    func favouritesDidChange() {
        favourites = SharedTransitDataStore.favouriteStops()
        send()
    }

    /// Sends the route the rider is on, or that there is none.
    func update(route activeRoute: ActiveRoute?) {
        route = activeRoute.map(WatchRoute.init)
        send()
    }

    private func send() {
        guard let session, session.activationState == .activated else { return }
        guard session.isPaired, session.isWatchAppInstalled else { return }
        let payload = WatchSyncPayload(favourites: favourites, route: route)
        guard payload != lastSent else { return }
        do {
            try session.updateApplicationContext(payload.applicationContext())
            lastSent = payload
        } catch {
            // The next change sends again; the watch keeps its last copy meanwhile.
        }
    }
}

extension PhoneWatchSync: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in self.send() }
    }

    /// A newly paired or installed watch needs the current state.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.lastSent = nil
            self.send()
        }
    }

    /// The watch asks for a route to a favourite stop.
    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        nonisolated(unsafe) let replyHandler = replyHandler
        guard let request = WatchTripRequest(message: message) else {
            replyHandler(WatchTripReply.failed("Update Verkéier on your watch.").message())
            return
        }
        Task { @MainActor in
            let reply =
                await self.tripHandler?(request)
                ?? .failed("Open Verkéier on iPhone and try again.")
            replyHandler(reply.message())
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Switching watches deactivates the session; activate it for the new one.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
        Task { @MainActor in self.lastSent = nil }
    }
}

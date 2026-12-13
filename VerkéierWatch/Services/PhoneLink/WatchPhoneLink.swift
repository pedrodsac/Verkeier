import Foundation
import WatchConnectivity

/// Receives favourites and the started route from iPhone.
///
/// The last payload is kept on the watch, so both are there at launch even
/// when the phone is out of reach.
nonisolated protocol WatchPhoneLink: AnyObject, Sendable {
    /// The payload last received, or `nil` before the first one.
    var latest: WatchSyncPayload? { get }
    /// Every payload from now on.
    func updates() -> AsyncStream<WatchSyncPayload>
    /// Asks iPhone to plan and start a route. Failures come back as
    /// ``WatchTripReply/failed(_:)`` with a message for the rider.
    func requestTrip(_ request: WatchTripRequest) async -> WatchTripReply
}

nonisolated extension WatchTripReply {
    static let phoneUnreachable = WatchTripReply.failed("Keep your iPhone nearby to start a route.")
}

/// The link over WatchConnectivity.
nonisolated final class ConnectivityWatchPhoneLink: NSObject, WatchPhoneLink, @unchecked Sendable {
    static let shared = ConnectivityWatchPhoneLink()

    private static let storageKey = "LastWatchSyncPayload"
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<WatchSyncPayload>.Continuation] = [:]
    private var stored: WatchSyncPayload?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        stored = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode(WatchSyncPayload.self, from: $0) }
        super.init()
    }

    var latest: WatchSyncPayload? {
        lock.withLock { stored }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.delegate == nil else { return }
        session.delegate = self
        session.activate()
    }

    func updates() -> AsyncStream<WatchSyncPayload> {
        let id = UUID()
        return AsyncStream { continuation in
            lock.withLock { continuations[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.lock.withLock { _ = self?.continuations.removeValue(forKey: id) }
            }
        }
    }

    func requestTrip(_ request: WatchTripRequest) async -> WatchTripReply {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
            WCSession.default.isReachable, let message = try? request.message()
        else { return .phoneUnreachable }
        return await withCheckedContinuation { continuation in
            // Sending wakes Verkéier on iPhone in the background if it is closed.
            WCSession.default.sendMessage(
                message,
                replyHandler: { reply in
                    continuation.resume(
                        returning: WatchTripReply(message: reply)
                            ?? .failed("Update Verkéier on iPhone to start routes from your watch.")
                    )
                },
                errorHandler: { _ in continuation.resume(returning: .phoneUnreachable) }
            )
        }
    }

    private func receive(_ context: [String: Any]) {
        guard let payload = WatchSyncPayload(applicationContext: context) else { return }
        let listeners = lock.withLock {
            stored = payload
            return Array(continuations.values)
        }
        if let data = try? JSONEncoder().encode(payload) {
            defaults.set(data, forKey: Self.storageKey)
        }
        listeners.forEach { $0.yield(payload) }
    }
}

extension ConnectivityWatchPhoneLink: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        // A context sent while the app was closed is waiting here.
        let context = session.receivedApplicationContext
        if !context.isEmpty { receive(context) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receive(applicationContext)
    }
}

/// A fixed link for previews. Trips start the preview route after a moment.
nonisolated final class PreviewWatchPhoneLink: WatchPhoneLink, @unchecked Sendable {
    let latest: WatchSyncPayload?

    init(_ payload: WatchSyncPayload?) {
        latest = payload
    }

    func requestTrip(_: WatchTripRequest) async -> WatchTripReply {
        try? await Task.sleep(for: .seconds(2))
        return .started(WatchPreviewData.route())
    }

    func updates() -> AsyncStream<WatchSyncPayload> {
        AsyncStream { _ in }
    }
}

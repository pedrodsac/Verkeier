import Foundation

/// Shows a trip outside the app, on the Lock Screen and in the Dynamic Island.
@MainActor
protocol NavigationActivityPresenting: AnyObject {
    /// False when Live Activities are off, or the rider removed this one.
    var isShowing: Bool { get }
    func begin(tripID: UUID, content: NavigationActivityAttributes.ContentState, staleDate: Date)
    func update(
        _ content: NavigationActivityAttributes.ContentState,
        staleDate: Date,
        alert: (title: String, body: String)?
    )
    /// Leaves the last content for `linger` seconds, or removes it at once.
    func end(_ content: NavigationActivityAttributes.ContentState?, linger: TimeInterval)
}

/// Makes a moment felt while the app is open.
@MainActor
protocol NavigationFeedbackPlaying: AnyObject {
    func play(_ kind: NavigationAlert.Kind)
    /// For a locked phone without a Live Activity.
    func notify(title: String, body: String)
}

final class UnavailableNavigationPresenter: NavigationActivityPresenting, NavigationFeedbackPlaying {
    let isShowing = false
    func begin(tripID _: UUID, content _: NavigationActivityAttributes.ContentState, staleDate _: Date) {}
    func update(
        _: NavigationActivityAttributes.ContentState,
        staleDate _: Date,
        alert _: (title: String, body: String)?
    ) {}
    func end(_: NavigationActivityAttributes.ContentState?, linger _: TimeInterval) {}
    func play(_: NavigationAlert.Kind) {}
    func notify(title _: String, body _: String) {}
}

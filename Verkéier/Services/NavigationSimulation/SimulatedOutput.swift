#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Passes the Live Activity and alerts on, except while time is skipped.
@MainActor
final class SimulatedOutput: NavigationActivityPresenting, NavigationFeedbackPlaying {
    private let presenter: any NavigationActivityPresenting
    private let feedback: any NavigationFeedbackPlaying
    private var latest: (content: NavigationActivityAttributes.ContentState, staleDate: Date)?

    var isMuted = false {
        didSet {
            guard !isMuted, let latest else { return }
            presenter.update(latest.content, staleDate: latest.staleDate, alert: nil)
            self.latest = nil
        }
    }

    init(presenter: any NavigationActivityPresenting, feedback: any NavigationFeedbackPlaying) {
        self.presenter = presenter
        self.feedback = feedback
    }

    var isShowing: Bool { presenter.isShowing }

    func begin(tripID: UUID, content: NavigationActivityAttributes.ContentState, staleDate: Date) {
        latest = nil
        presenter.begin(tripID: tripID, content: content, staleDate: staleDate)
    }

    func update(
        _ content: NavigationActivityAttributes.ContentState,
        staleDate: Date,
        alert: (title: String, body: String)?
    ) {
        guard !isMuted else {
            latest = (content, staleDate)
            return
        }
        presenter.update(content, staleDate: staleDate, alert: alert)
    }

    func end(_ content: NavigationActivityAttributes.ContentState?, linger: TimeInterval) {
        latest = nil
        presenter.end(content, linger: linger)
    }

    func play(_ kind: NavigationAlert.Kind) { if !isMuted { feedback.play(kind) } }
    func notify(title: String, body: String) { if !isMuted { feedback.notify(title: title, body: body) } }
}
#endif

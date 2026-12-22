import Foundation

/// Decides when the Live Activity is worth an update. iOS allows only so many,
/// so a distance that merely got shorter waits for its turn.
nonisolated struct NavigationActivityPace: Sendable {
    /// Between two updates that change only a distance.
    var distanceInterval: TimeInterval = 8
    /// Without any change, only to say that the trip is still followed.
    var keepAliveInterval: TimeInterval = 45
    var staleInterval: TimeInterval = 90

    private(set) var last: (content: NavigationActivityAttributes.ContentState, date: Date)?

    func staleDate(at now: Date) -> Date { now.addingTimeInterval(staleInterval) }

    func shouldSend(_ content: NavigationActivityAttributes.ContentState, at now: Date) -> Bool {
        guard let last else { return true }
        let elapsed = now.timeIntervalSince(last.date)
        if elapsed >= keepAliveInterval { return true }
        if content == last.content { return false }
        if content.withoutDistance != last.content.withoutDistance { return true }
        return elapsed >= distanceInterval
    }

    mutating func didSend(_ content: NavigationActivityAttributes.ContentState, at now: Date) {
        last = (content, now)
    }
}

nonisolated extension NavigationActivityAttributes.ContentState {
    /// Everything but the number that shrinks while moving. Only distances have
    /// a spoken form of their own.
    fileprivate var withoutDistance: Self {
        var copy = self
        guard copy.card.spokenValue != nil else { return copy }
        copy.card.value = ""
        copy.card.short = ""
        copy.card.spokenValue = nil
        return copy
    }
}

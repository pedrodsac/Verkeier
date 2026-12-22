import Foundation

/// A broken route and the way out, in finished words.
nonisolated struct NavigationProblemPresentation: Hashable, Sendable {
    struct Line: Hashable, Sendable {
        let name: String
        let mode: TransportMode
    }

    struct Option: Hashable, Sendable {
        let id: String
        let lines: [Line]
        let title: String
        let subtitle: String?
        let arrival: String
        /// "37 min later"
        let change: String
        let isLater: Bool
        /// One sentence for the Live Activity.
        let sentence: String
        let takeTitle: String
    }

    let problemID: String
    let kind: NavigationProblem.Kind
    let title: String
    let message: String?
    let option: Option?
    /// Shown instead of an option while searching, or when nothing was found.
    let status: String?
    let isSearching: Bool
    let keepTitle: String
}

/// One line of the whole trip.
nonisolated struct NavigationStepRow: Hashable, Identifiable, Sendable {
    enum State: Hashable, Sendable { case done, current, ahead }

    let id: String
    let symbol: NavigationInstruction.Symbol
    let title: String
    let subtitle: String?
    let time: String?
    let state: State
}

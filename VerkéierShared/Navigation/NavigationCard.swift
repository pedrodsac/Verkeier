import Foundation

/// The picture that belongs to an instruction.
nonisolated enum NavigationGlyph: Codable, Hashable, Sendable {
    enum Vehicle: String, Codable, Sendable {
        case bus, tram, train, funicular
    }

    /// An SF Symbol.
    case symbol(String)
    /// A line number on its line colour.
    case line(String, Vehicle)
    case bike, arrived, problem, cancelled
}

/// One instruction in finished words, small enough for a Live Activity.
nonisolated struct NavigationCard: Codable, Hashable, Sendable {
    enum Tone: String, Codable, Sendable {
        case normal, onTime, late, cancelled
        /// Act now. The Lock Screen takes the line's colour.
        case act
    }

    var glyph: NavigationGlyph
    var value: String
    var isValueStruck = false
    var sentence: String
    var place: String?
    var detail: String?
    var tone = Tone.normal
    /// Beside the camera.
    var short: String
    /// Apple Watch and CarPlay.
    var summary: String
    /// For VoiceOver, with units spelled out.
    var spokenValue: String?
}

/// A broken route with the way out.
nonisolated struct NavigationProblemCard: Codable, Hashable, Sendable {
    struct Option: Codable, Hashable, Sendable {
        /// An old button never takes a newer offer.
        let id: String
        let arrival: String
        let takeTitle: String
    }

    let problemID: String
    let glyph: NavigationGlyph
    let title: String
    let message: String?
    let option: Option?
    let keepTitle: String
    let short: String
}

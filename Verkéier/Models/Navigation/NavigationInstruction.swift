import Foundation

/// What the rider should do now, in finished words. The panel, the bar, the
/// Live Activity and VoiceOver all show this one value, so they always agree.
nonisolated struct NavigationInstruction: Codable, Hashable, Sendable {
    enum Symbol: Codable, Hashable, Sendable {
        case turn(WalkTurn.Kind)
        case straight, walk, destination, arrived, turnBack, bike
        case line(name: String, mode: TransportMode)
    }

    enum Tone: String, Codable, Sendable {
        case normal, onTime, late, cancelled
        /// Act now. The panel takes the line's colour.
        case act
    }

    /// Something that limits what the app knows.
    enum Notice: String, Codable, CaseIterable, Sendable {
        case weakLocation, noLocation, offline
    }

    /// What comes after the instruction, or a short confirmation.
    struct Next: Codable, Hashable, Sendable {
        let symbol: Symbol?
        let text: String
    }

    var symbol: Symbol
    /// The one large value: a distance, a time, or what to do.
    var value: String
    var isValueStruck = false
    var sentence: String
    var place: String?
    /// Beside the value: how long, or how late.
    var detail: String?
    var next: Next?
    var notice: Notice?
    var noticeText: String?
    var tone = Tone.normal
    /// For the smallest views, beside the camera.
    var short: String
    /// One line for Apple Watch and CarPlay.
    var summary: String
    /// The value with its unit spelled out, when it has one.
    var spokenValue: String?
    /// The whole instruction as VoiceOver reads it.
    var spoken: String
}

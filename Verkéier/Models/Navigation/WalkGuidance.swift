import Foundation

/// One turn of a walk.
nonisolated struct WalkTurn: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case left, right, slightLeft, slightRight, sharpLeft, sharpRight, turnAround
        case crossing, stairs, lift, escalator
    }

    let id: Int
    let kind: Kind
    /// Metres from the start of the walk.
    let distance: Double
    /// The street after the turn. Most paths have none.
    let street: String?
}

/// A walking path with its turns, measured on this phone.
nonisolated struct WalkGuidance: Codable, Hashable, Sendable {
    enum Side: String, Codable, Sendable { case left, right }

    let path: PathGeometry
    /// Seconds, at the pace the planner uses.
    let duration: TimeInterval
    let turns: [WalkTurn]
    /// The street the walk starts on.
    let firstStreet: String?
    let destinationSide: Side?

    /// The next turn that is not passed yet.
    func nextTurn(after along: Double, tolerance: Double) -> WalkTurn? {
        turns.first { $0.distance + tolerance > along }
    }

    /// The turn to announce together with `turn`, because it follows at once.
    /// Only pairs that read well in one sentence are joined.
    func joinedTurn(after turn: WalkTurn, within distance: Double) -> WalkTurn? {
        guard let next = turns.first(where: { $0.id == turn.id + 1 }),
            next.distance - turn.distance < distance,
            turn.kind.joinsWithNext, next.kind.joinsWithPrevious,
            !(turn.kind == .crossing && next.kind == .crossing)
        else { return nil }
        return next
    }

    /// The street the rider is on at a distance from the start.
    func street(at along: Double) -> String? {
        turns.last { $0.distance <= along }.map(\.street) ?? firstStreet
    }

    func remainingDistance(from along: Double) -> Double { max(0, path.length - along) }

    func remainingDuration(from along: Double) -> TimeInterval {
        path.length > 0 ? duration * remainingDistance(from: along) / path.length : 0
    }
}

nonisolated extension WalkTurn.Kind {
    /// Slight and sharp turns read as plain turns when two are said together.
    var isLeft: Bool { self == .left || self == .slightLeft || self == .sharpLeft }
    var isRight: Bool { self == .right || self == .slightRight || self == .sharpRight }
    var joinsWithNext: Bool { isLeft || isRight || self == .crossing }
    var joinsWithPrevious: Bool { joinsWithNext }
    /// Where a bike has to be carried or taken up a lift.
    var needsCarrying: Bool { self == .stairs || self == .lift || self == .escalator }
}

#if DEBUG
import Foundation

/// How the rider is travelling during a field test.
nonisolated enum NavigationTestMovement: String, CaseIterable, Identifiable, Sendable {
    case walk, tram, bus, train, waiting

    var id: String { rawValue }
}

/// How often the field test updates its Live Activity.
nonisolated enum NavigationTestPace: String, CaseIterable, Identifiable, Sendable {
    /// Three minutes each of 1, 5 and 10 seconds, over and over.
    case rotating
    case everySecond
    case everyFiveSeconds
    case everyTenSeconds

    static let rotation = [1, 5, 10]
    static let rotationBlock: TimeInterval = 3 * 60

    var id: String { rawValue }

    /// Seconds until the next update, this long into the test.
    func interval(at elapsed: TimeInterval) -> Int {
        switch self {
        case .rotating: Self.rotation[Int(max(0, elapsed) / Self.rotationBlock) % Self.rotation.count]
        case .everySecond: 1
        case .everyFiveSeconds: 5
        case .everyTenSeconds: 10
        }
    }
}

/// The invented turn the Live Activity counts down to: 300 m ahead, and again
/// 300 m ahead once it is passed.
nonisolated enum NavigationTestDistance {
    static let turnSpacing = 300.0

    /// Metres left, in the 10 m steps navigation will use.
    static func toNextTurn(travelled: Double) -> Int {
        let left = turnSpacing - max(0, travelled).truncatingRemainder(dividingBy: turnSpacing)
        return max(10, Int((left / 10).rounded()) * 10)
    }
}
#endif

#if DEBUG
import CoreLocation
import Foundation

/// What a field test says about the questions of Phase 0.
nonisolated struct NavigationTestSummary: Equatable, Sendable {
    /// One update interval: how many updates iOS drew, and how far apart.
    struct Pace: Equatable, Sendable, Identifiable {
        let interval: Int
        let sent: Int
        /// Different updates drawn on the Lock Screen.
        let drawn: Int
        /// Different updates drawn for Apple Watch or CarPlay.
        let drawnSmall: Int
        /// Seconds from sending an update to drawing it.
        let typicalDelay: Double?
        /// Seconds between two redraws.
        let typicalGap: Double?
        /// 95 of 100 redraws came sooner than this.
        let slowGap: Double?
        let longestGap: Double?

        var id: Int { interval }
    }

    /// Location quality for one way of travelling.
    struct Position: Equatable, Sendable, Identifiable {
        let movement: String
        let fixes: Int
        let typicalAccuracy: Double
        /// 95 of 100 fixes were better than this.
        let poorAccuracy: Double
        let longestGap: Double

        var id: String { movement }
    }

    let duration: TimeInterval
    let paces: [Pace]
    let positions: [Position]
    /// The longest time the app sent nothing beyond the interval it had planned.
    let longestAppPause: Double
    let marksLocked: Int
    let marksUnlocked: Int
    let alerts: Int
    let batteryStart: Double?
    let batteryEnd: Double?
    let wasCharging: Bool
    let problems: [String]
    /// False when iOS or a crash ended the app during the test.
    let isComplete: Bool

    init(records: [NavigationTestRecord]) {
        let times = records.map(\.time)
        duration = (times.max() ?? .distantPast).timeIntervalSince(times.min() ?? .distantPast)
        let blocks = Self.blocks(in: records)
        paces = Self.paces(blocks: blocks, drawn: records.filter { $0.kind == .drawn })
        positions = Self.positions(in: records)
        longestAppPause = Self.longestAppPause(in: records)
        let marks = records.filter { $0.kind == .mark }
        marksLocked = marks.count { $0.isLocked == true }
        marksUnlocked = marks.count - marksLocked
        alerts = records.count { $0.kind == .alert }
        let batteries = records.filter { $0.kind == .battery && $0.battery != nil }
        batteryStart = batteries.first?.battery
        batteryEnd = batteries.last?.battery
        wasCharging = batteries.contains { $0.isCharging == true }
        problems = records.filter { $0.kind == .problem }.compactMap(\.note)
        isComplete = records.contains { $0.kind == .stop }
    }

    /// Updates sent one after another at the same interval.
    private struct Block {
        let interval: Int
        var sent: [NavigationTestRecord]
    }

    private static func blocks(in records: [NavigationTestRecord]) -> [Block] {
        var blocks: [Block] = []
        for record in records where record.kind == .sent {
            guard let interval = record.interval else { continue }
            if blocks.last?.interval == interval {
                blocks[blocks.count - 1].sent.append(record)
            } else {
                blocks.append(Block(interval: interval, sent: [record]))
            }
        }
        return blocks
    }

    private static func paces(blocks: [Block], drawn: [NavigationTestRecord]) -> [Pace] {
        let lockScreen = firstDrawn(drawn, on: .lockScreen)
        let small = firstDrawn(drawn, on: .small)
        return Dictionary(grouping: blocks, by: \.interval)
            .map { interval, blocks in
                let sent = blocks.flatMap(\.sent)
                let delays = sent.compactMap { record in
                    record.sequence.flatMap { lockScreen[$0] }?.timeIntervalSince(record.time)
                }
                let gaps = blocks.flatMap { gaps(in: $0, drawn: lockScreen) }
                return Pace(
                    interval: interval,
                    sent: sent.count,
                    drawn: delays.count,
                    drawnSmall: sent.count { record in record.sequence.map { small[$0] != nil } ?? false },
                    typicalDelay: percentile(0.5, of: delays),
                    typicalGap: percentile(0.5, of: gaps),
                    slowGap: percentile(0.95, of: gaps),
                    longestGap: gaps.max()
                )
            }
            .sorted { $0.interval < $1.interval }
    }

    private static func firstDrawn(
        _ drawn: [NavigationTestRecord],
        on surface: NavigationTestRecord.Surface
    ) -> [Int: Date] {
        drawn.filter { $0.surface == surface }.reduce(into: [:]) { times, record in
            guard let sequence = record.sequence else { return }
            times[sequence] = min(times[sequence] ?? record.time, record.time)
        }
    }

    /// Seconds between redraws in one block. The block's own start and end count
    /// too, so a Live Activity that stops being drawn shows up as a long gap.
    private static func gaps(in block: Block, drawn: [Int: Date]) -> [Double] {
        guard let start = block.sent.first?.time, let end = block.sent.last?.time else { return [] }
        let times = block.sent.compactMap { $0.sequence.flatMap { drawn[$0] } }.sorted()
        guard let first = times.first, let last = times.last else {
            return end > start ? [end.timeIntervalSince(start)] : []
        }
        let inner = zip(times.dropFirst(), times).map { $0.timeIntervalSince($1) }
        let edges = [first.timeIntervalSince(start), end.timeIntervalSince(last)]
        return inner + edges.filter { $0 > Double(block.interval) }
    }

    private static func positions(in records: [NavigationTestRecord]) -> [Position] {
        var movement = NavigationTestMovement.walk.rawValue
        var accuracies: [String: [Double]] = [:]
        var longestGaps: [String: Double] = [:]
        var previous: Date?
        for record in records {
            switch record.kind {
            case .start, .movement:
                movement = record.note ?? movement
                previous = nil
            case .location:
                guard let accuracy = record.accuracy else { continue }
                accuracies[movement, default: []].append(accuracy)
                if let previous {
                    longestGaps[movement] = max(longestGaps[movement] ?? 0, record.time.timeIntervalSince(previous))
                }
                previous = record.time
            default:
                continue
            }
        }
        return accuracies.map { movement, values in
            Position(
                movement: movement,
                fixes: values.count,
                typicalAccuracy: percentile(0.5, of: values) ?? 0,
                poorAccuracy: percentile(0.95, of: values) ?? 0,
                longestGap: longestGaps[movement] ?? 0
            )
        }
        .sorted { $0.movement < $1.movement }
    }

    private static func longestAppPause(in records: [NavigationTestRecord]) -> Double {
        let sent = records.filter { $0.kind == .sent }
        return zip(sent, sent.dropFirst())
            .map { $1.time.timeIntervalSince($0.time) - Double($0.interval ?? 0) }
            .reduce(0, max)
    }

    /// The nearest-rank percentile, or `nil` without values.
    static func percentile(_ share: Double, of values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let rank = Int((share * Double(values.count)).rounded(.up))
        return values.sorted()[min(max(rank, 1), values.count) - 1]
    }
}

/// Makes a recording safe to keep as a test fixture.
nonisolated enum NavigationTestExport {
    static let hiddenRadius: CLLocationDistance = 200

    /// Leaves out every position within `radius` of where the test began and
    /// ended, wherever in the test it was recorded: either may be a home.
    static func hidingEnds(
        of records: [NavigationTestRecord],
        radius: CLLocationDistance = hiddenRadius
    ) -> [NavigationTestRecord] {
        let positions = records.compactMap(\.position)
        let ends = [positions.first, positions.last].compactMap(\.self)
        return records.filter { record in
            guard let position = record.position else { return true }
            return ends.allSatisfy { $0.distance(from: position) > radius }
        }
    }
}

nonisolated private extension NavigationTestRecord {
    var position: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }
}
#endif

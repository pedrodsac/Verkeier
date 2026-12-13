import Foundation

/// A normalized word prepared for comparison.
nonisolated struct SearchWord: Sendable {
    let letters: [UInt8]
    let sound: [UInt8]
    /// Adjacent words of a name joined together, for queries typed without spaces.
    let isJoined: Bool
    fileprivate let letterSet: UInt64
    fileprivate let soundSet: UInt64

    init(_ text: String, isJoined: Bool = false) {
        letters = Array(text.utf8.prefix(32))
        sound = SearchText.sound(of: letters)
        self.isJoined = isJoined
        letterSet = Self.set(of: letters)
        soundSet = Self.set(of: sound)
    }

    private static func set(of letters: [UInt8]) -> UInt64 {
        letters.reduce(0) { $0 | 1 << UInt64($1 & 63) }
    }
}

/// How well a typed word matches a word in a name, from 0 to 1.
nonisolated struct WordSimilarity {
    /// Matches scoring at least this much contain the typed word as it is.
    static let literal = 0.82
    /// The share of a word that has to be right for it to count as misspelled
    /// rather than as another word.
    private static let minimumLikeness = 0.55

    // Reused between comparisons: a search makes thousands.
    private var beforePrevious = [Double](repeating: 0, count: 40)
    private var previous = [Double](repeating: 0, count: 40)
    private var current = [Double](repeating: 0, count: 40)

    mutating func score(typed: SearchWord, word: SearchWord) -> Double {
        let typedCount = typed.letters.count
        if word.letters.starts(with: typed.letters) {
            return 0.9 + 0.1 * Double(typedCount) / Double(word.letters.count)
        }
        guard typedCount >= 3 else { return 0 }
        if !word.isJoined, Self.contains(typed.letters, in: word.letters) { return Self.literal }

        var likeness = 0.0
        if Self.mayBeAlike(typed.letterSet, word.letterSet, typedCount) {
            likeness = self.likeness(typed.letters, word.letters)
        }
        if typed.sound.count >= 3, Self.mayBeAlike(typed.soundSet, word.soundSet, typed.sound.count) {
            likeness = max(likeness, 0.95 * self.likeness(typed.sound, word.sound))
        }
        return likeness >= Self.minimumLikeness ? 0.9 * likeness : 0
    }

    /// Cheaply rules out words that lack most of the typed letters.
    private static func mayBeAlike(_ typed: UInt64, _ word: UInt64, _ count: Int) -> Bool {
        (typed & ~word).nonzeroBitCount <= max(1, count / 2)
    }

    private static func contains(_ needle: [UInt8], in word: [UInt8]) -> Bool {
        guard word.count >= needle.count else { return false }
        return (0...(word.count - needle.count)).contains { word[$0...].starts(with: needle) }
    }

    /// One minus the share of wrong letters. Compares the typed word with the
    /// whole word and, as the rider may still be typing, with its beginnings.
    private mutating func likeness(_ typed: [UInt8], _ word: [UInt8]) -> Double {
        let columns = min(word.count, typed.count + 4)
        for column in 0...columns { previous[column] = Double(column) }

        for row in 1...typed.count {
            let letter = typed[row - 1]
            let before = row > 1 ? typed[row - 2] : 0
            let removal = Self.gapCost(letter, beside: before)
            current[0] = previous[0] + removal
            for column in 1...max(1, columns) where column <= columns {
                let target = word[column - 1]
                let targetBefore = column > 1 ? word[column - 2] : 0
                var cost = min(
                    previous[column - 1] + Self.substitutionCost(letter, target),
                    previous[column] + removal,
                    current[column - 1] + Self.gapCost(target, beside: targetBefore)
                )
                if row > 1, column > 1, letter == targetBefore, before == target {
                    cost = min(cost, beforePrevious[column - 2] + 0.7)
                }
                current[column] = cost
            }
            (beforePrevious, previous, current) = (previous, current, beforePrevious)
        }

        let count = Double(typed.count)
        var best = 0.0
        if columns == word.count {
            best = 1 - previous[columns] / Double(max(typed.count, word.count))
        }
        for column in 0..<columns {
            best = max(best, 1 - (previous[column] + 0.5) / count)
        }
        // People rarely get the first letter wrong.
        return typed.first == word.first ? best : best - 0.08
    }

    private static let vowels = Set("aeiouy".utf8)
    /// Consonants riders mix up, by sound.
    private static let consonantGroups: [Set<UInt8>] = ["bp", "dt", "gkcq", "szcx", "vwf", "mn", "jiyg"]
        .map { Set($0.utf8) }

    /// `substitutionCosts[a * 128 + b]`, as looking groups up is too slow here.
    private static let substitutionCosts: [Double] = (0..<(128 * 128)).map { index in
        let a = UInt8(index / 128)
        let b = UInt8(index % 128)
        if a == b { return 0 }
        if vowels.contains(a), vowels.contains(b) { return 0.5 }
        return consonantGroups.contains { $0.contains(a) && $0.contains(b) } ? 0.5 : 1
    }

    private static func substitutionCost(_ a: UInt8, _ b: UInt8) -> Double {
        guard a < 128, b < 128 else { return a == b ? 0 : 1 }
        return substitutionCosts[Int(a) * 128 + Int(b)]
    }

    /// Cost of a missing or extra letter. Doubled letters and silent h barely count.
    private static func gapCost(_ letter: UInt8, beside neighbour: UInt8) -> Double {
        if letter == neighbour { return 0.3 }
        return letter == UInt8(ascii: "h") ? 0.5 : 1
    }
}

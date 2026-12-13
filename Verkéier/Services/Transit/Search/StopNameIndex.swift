import Foundation

/// Finds names by what riders type, including badly misspelled, half-typed,
/// reordered, or wrongly spaced words.
///
/// Each typed word is compared with every distinct word in the names
/// (``WordSimilarity``). A name scores the average of its best match for each
/// typed word, and weak matches are dropped when there are good ones.
nonisolated struct StopNameIndex: Sendable {
    private struct Entry: Sendable {
        /// Indices into `vocabulary`.
        let words: [Int]
        /// The name without spaces.
        let wholeName: String
        /// The part after the locality without spaces, if it has several words,
        /// such as "bei" for "Kirchberg, B.E.I.".
        let spacedStation: String?
        /// From 0 to 1.
        let importance: Double
    }

    private static let minimumScore = 0.5
    /// How much worse than the best match a misspelled match may be.
    private static let scoreWindow = 0.2

    private var vocabulary: [SearchWord] = []
    private var entries: [Entry] = []

    /// - Parameter names: The names, each with an importance that decides
    ///   between equally good matches, such as the number of lines at a stop.
    init(_ names: [(name: String, importance: Int)]) {
        let highest = Double(max(1, names.map(\.importance).max() ?? 1))
        var indices: [String: Int] = [:]
        for (name, importance) in names {
            let words = SearchText.words(in: name)
            var ids: [Int] = []
            func add(_ word: String, isJoined: Bool) {
                let key = isJoined ? "+" + word : word
                let id = indices[key] ?? vocabulary.count
                if id == vocabulary.count {
                    indices[key] = id
                    vocabulary.append(SearchWord(word, isJoined: isJoined))
                }
                if !ids.contains(id) { ids.append(id) }
            }
            for word in words.flatMap(SearchText.variants) { add(word, isJoined: false) }
            for length in 2...3 where words.count >= length {
                for start in 0...(words.count - length) {
                    add(words[start..<(start + length)].joined(), isJoined: true)
                }
            }
            let station = SearchText.words(in: String(name.split(separator: ",", maxSplits: 1).last ?? ""))
            entries.append(
                Entry(
                    words: ids,
                    wholeName: words.joined(),
                    spacedStation: station.count > 1 ? station.joined() : nil,
                    importance: log(1 + Double(max(0, importance))) / log(1 + highest)
                )
            )
        }
    }

    /// Positions of the matching names, best first.
    func search(_ query: String, limit: Int) -> [Int] {
        let words = Array(SearchText.words(in: query).prefix(8))
        guard !words.isEmpty else { return [] }

        var scores = [Double](repeating: 0, count: entries.count)
        var literal = [Bool](repeating: false, count: entries.count)
        var similarities: [String: [Double]] = [:]
        for (reading, penalty) in Self.readings(of: words) {
            let typed = reading.map { word in
                if similarities[word] == nil { similarities[word] = similarity(of: word) }
                return (scores: similarities[word]!, weight: Self.weight(of: word))
            }
            let totalWeight = typed.reduce(0) { $0 + $1.weight }
            for (index, entry) in entries.enumerated() {
                var sum = 0.0
                var worst = 1.0
                for word in typed {
                    var best = 0.0
                    for id in entry.words { best = max(best, word.scores[id]) }
                    sum += best * word.weight
                    worst = min(worst, best)
                }
                scores[index] = max(scores[index], penalty * sum / totalWeight)
                if worst >= WordSimilarity.literal { literal[index] = true }
            }
        }

        let cutoff = max(Self.minimumScore, (scores.max() ?? 0) - Self.scoreWindow)
        let whole = words.joined()
        return entries.indices
            .filter { scores[$0] >= cutoff || literal[$0] }
            .map { index in
                let entry = entries[index]
                var score = scores[index] + 0.1 * entry.importance
                if entry.wholeName == whole {
                    score += 0.1
                } else if entry.spacedStation == whole {
                    score += 0.05
                }
                return (index: index, score: score)
            }
            .sorted { ($0.score, $1.index) > ($1.score, $0.index) }
            .prefix(max(0, limit))
            .map(\.index)
    }

    private func similarity(of word: String) -> [Double] {
        var comparison = WordSimilarity()
        let variants = SearchText.variants(of: word).map { SearchWord($0) }
        return vocabulary.map { candidate in
            variants.reduce(0) { max($0, comparison.score(typed: $1, word: candidate)) }
        }
    }

    /// The query's words as typed, then with spaces left out, which count a little less.
    private static func readings(of words: [String]) -> [(words: [String], penalty: Double)] {
        var readings = [(words, 1.0)]
        guard words.count > 1 else { return readings }
        for index in 1..<words.count {
            let joined = [words[index - 1] + words[index]]
            readings.append((words[..<(index - 1)] + joined + words[(index + 1)...], 0.97))
        }
        if words.count > 2 { readings.append(([words.joined()], 0.97)) }
        return readings
    }

    private static func weight(of word: String) -> Double {
        SearchText.connectives.contains(word) ? 1 : Double(min(8, max(3, word.count)))
    }
}

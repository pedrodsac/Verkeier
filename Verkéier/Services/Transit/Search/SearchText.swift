import Foundation

/// Turns names and queries into comparable words.
nonisolated enum SearchText {
    /// Little words that say almost nothing about which stop is meant.
    static let connectives: Set<String> = [
        "a", "am", "an", "au", "aux", "bei", "beim", "d", "de", "dem", "den", "der", "des", "di", "du", "et", "l", "la",
        "le", "les", "of", "op", "sur", "the", "um", "vum", "zu",
    ]

    /// Abbreviations, and names in another of the country's languages, with
    /// the spelling they stand for. Plain misspellings need no entry.
    private static let aliases: [String: String] = [
        "airport": "aeroport", "fluchhafen": "aeroport", "flughafen": "aeroport",
        "av": "avenue", "ave": "avenue",
        "bahnhof": "gare", "statioun": "gare", "station": "gare",
        "bd": "boulevard", "bld": "boulevard", "blvd": "boulevard", "boul": "boulevard",
        "beetebuerg": "bettembourg", "bouneweg": "bonnevoie",
        "deifferdeng": "differdange", "diddeleng": "dudelange", "dikrech": "diekirch",
        "ettelbreck": "ettelbruck", "gaasperech": "gasperich", "hesper": "hesperange",
        "kierchbierg": "kirchberg", "lampertsbierg": "limpertsberg",
        "letzebuerg": "luxembourg", "lux": "luxembourg", "luxemburg": "luxembourg",
        "miersch": "mersch", "peiteng": "petange", "pl": "place", "rte": "route",
        "st": "saint", "ste": "sainte", "stroossen": "strassen", "woltz": "wiltz",
    ]

    /// Lowercase words without accents or punctuation.
    static func words(in text: String) -> [String] {
        text
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
            .replacingOccurrences(of: "ß", with: "ss")
            .replacingOccurrences(of: "œ", with: "oe")
            .replacingOccurrences(of: "æ", with: "ae")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    /// The word and what it may stand for.
    static func variants(of word: String) -> [String] {
        [word] + (aliases[word].map { [$0] } ?? [])
    }

    /// Spellings that sound alike in French, German and Luxembourgish, longest first.
    private static let sounds: [(spelling: [UInt8], sound: [UInt8])] = [
        ("tsch", "s"), ("sch", "s"), ("eau", "o"),
        ("ch", "s"), ("sh", "s"), ("ph", "f"), ("th", "t"), ("gh", "g"), ("ck", "k"), ("qu", "k"), ("dt", "t"),
        ("ce", "se"), ("ci", "si"), ("cy", "si"),
        ("ae", "a"), ("oe", "o"), ("ue", "u"), ("au", "o"), ("ou", "u"),
        ("ei", "e"), ("ai", "e"), ("ey", "e"), ("ay", "e"), ("ie", "i"),
        ("c", "k"), ("q", "k"), ("x", "ks"), ("w", "v"), ("y", "i"), ("z", "s"), ("h", ""),
    ].map { (Array($0.0.utf8), Array($0.1.utf8)) }

    /// How a normalized word sounds, so that "Kirschbersch" meets "Kirchberg".
    static func sound(of word: [UInt8]) -> [UInt8] {
        var result: [UInt8] = []
        var index = 0
        while index < word.count {
            var sound = [word[index]]
            var length = 1
            if let match = sounds.first(where: { word[index...].starts(with: $0.spelling) }) {
                sound = match.sound
                length = match.spelling.count
            }
            for letter in sound where result.last != letter { result.append(letter) }
            index += length
        }
        return result
    }
}

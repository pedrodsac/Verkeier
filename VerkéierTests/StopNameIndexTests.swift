import Testing
@testable import Verkeier

@Suite("Stop search")
struct StopNameIndexTests {
    private static let names: [(name: String, importance: Int)] = [
        ("Hamilius (Bus)", 40),
        ("Luxembourg, Gare Centrale", 30),
        ("Luxembourg, Ste Zithe", 5),
        ("Kirchberg, Philharmonie / Mudam (Tram)", 1),
        ("Kirchberg, Alphonse Weicker (Bus)", 10),
        ("Kirchberg, B.E.I.", 10),
        ("Kirchberg, Rout Bréck - Pafendall (Bus)", 10),
        ("Ettelbruck, Gare", 30),
        ("Dudelange, Gare", 20),
        ("Differdange, Place de France", 8),
        ("Esch-sur-Alzette, Gare routière", 30),
        ("Esch-sur-Alzette, Bd. Hubert Clement", 4),
        ("Centre, Stäreplaz / Étoile (Bus)", 25),
        ("Centre, F.D. Roosevelt", 25),
        ("Aéroport Luxembourg/Findel", 12),
        ("Saarbrücken, Hauptbahnhof", 2),
        ("Wasserbillig, Gare", 10),
        ("Colmar-Berg, Gare", 10),
        ("Garnich, Botterkräiz", 3),
    ]
    private let index = StopNameIndex(Self.names)

    private func search(_ query: String) -> [String] {
        index.search(query, limit: 40).map { Self.names[$0].name }
    }

    @Test(arguments: [
        // Misspelled
        ("hammillius", "Hamilius (Bus)"),
        ("amilius", "Hamilius (Bus)"),
        ("hmailius", "Hamilius (Bus)"),
        ("etelbrook", "Ettelbruck, Gare"),
        ("diferdanj", "Differdange, Place de France"),
        ("roosvelt", "Centre, F.D. Roosevelt"),
        // Written as it sounds
        ("filarmonie", "Kirchberg, Philharmonie / Mudam (Tram)"),
        ("alfons weiker", "Kirchberg, Alphonse Weicker (Bus)"),
        ("vasserbilig", "Wasserbillig, Gare"),
        ("saarbruecken", "Saarbrücken, Hauptbahnhof"),
        // Half typed and misspelled
        ("philarm", "Kirchberg, Philharmonie / Mudam (Tram)"),
        // Spaces, order, and accents
        ("rutbreck", "Kirchberg, Rout Bréck - Pafendall (Bus)"),
        ("hami lius", "Hamilius (Bus)"),
        ("centrale gare luxemburg", "Luxembourg, Gare Centrale"),
        ("garecentrale", "Luxembourg, Gare Centrale"),
        ("etoile", "Centre, Stäreplaz / Étoile (Bus)"),
        ("bei", "Kirchberg, B.E.I."),
        // Abbreviations and other languages
        ("boulevard hubert clement", "Esch-sur-Alzette, Bd. Hubert Clement"),
        ("sainte zithe", "Luxembourg, Ste Zithe"),
        ("airport", "Aéroport Luxembourg/Findel"),
        ("Diddeleng", "Dudelange, Gare"),
    ])
    func findsTheStopThatWasMeant(query: String, expected: String) {
        #expect(search(query).first == expected)
    }

    @Test func rightlySpelledNamesHideMisspelledOnes() {
        #expect(search("gare").allSatisfy { $0.contains("Gare") })
        #expect(search("hamilius") == ["Hamilius (Bus)"])
    }

    @Test func aPartOfAWordIsAlwaysFound() {
        // "Berg" is a word of its own in Colmar-Berg.
        #expect(search("berg").first == "Colmar-Berg, Gare")
        #expect(search("berg").contains("Kirchberg, B.E.I."))
    }

    @Test func busierStopsComeFirst() {
        let gares = search("gare").filter { $0.hasSuffix(", Gare") }
        #expect(gares == ["Ettelbruck, Gare", "Dudelange, Gare", "Wasserbillig, Gare", "Colmar-Berg, Gare"])
        #expect(search("esch").first == "Esch-sur-Alzette, Gare routière")
    }

    @Test(arguments: ["", "  ", ",.-", "xqzvwk"])
    func findsNothingForNonsense(query: String) {
        #expect(search(query).isEmpty)
    }

    @Test func survivesOddInput() {
        let long = String(repeating: "hamilius ", count: 50) + String(repeating: "x", count: 500)
        _ = search(long)
        _ = search("日本語 привет hhh 🚋")
        #expect(StopNameIndex([]).search("gare", limit: 5).isEmpty)
        #expect(index.search("gare", limit: 2).count == 2)
    }
}

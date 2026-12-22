import Foundation
import Testing
@testable import Verkeier

@Suite("Navigation sentences")
struct NavigationInstructionComposerTests {
    private typealias Fixtures = NavigationFixtures

    private func composer(_ language: String = "en_LU", miles: Bool = false) -> NavigationInstructionComposer {
        .init(
            format: .init(
                usesMiles: miles,
                locale: Locale(identifier: language),
                timeZone: TimeZone(identifier: "Europe/Luxembourg")!
            )
        )
    }

    private func instruction(_ player: NavigationPlayer, _ language: String = "en_LU") -> NavigationInstruction {
        composer(language).instruction(for: player.state, at: player.now)
    }

    /// Streets on the first walk.
    private func onStreets() -> NavigationPlayer {
        var player = NavigationPlayer()
        player.paths = { origin, _ in
            NavigationFixtures.guidance(
                [RouteMapCoordinate(origin), Fixtures.point(0, 100), Fixtures.point(-200, 100)], street: "Rue Goethe"
            )
        }
        return player
    }

    // MARK: Walking

    @Test func beforeAPositionTheWholeWalkIsShown() {
        let instruction = instruction(NavigationPlayer())
        #expect(instruction.symbol == .walk)
        #expect(instruction.sentence == "Walk to Place de Metz for T1")
        #expect(instruction.place == "Platform 1, 300 m")
    }

    @Test func aLongWaitIsShownInHours() {
        let player = NavigationPlayer(at: -9_000)
        #expect(instruction(player).detail == "in 2 h 38 min")
        #expect(instruction(player, "de").detail == "in 2 Std. 38 Min.")
        let ride = composer().sheet(for: player.state, at: player.now).ride
        #expect(ride?.note?.hasSuffix(" min to spare") == true)
        #expect(ride?.note?.hasPrefix("2 h ") == true)
    }

    @Test func aRideThatLeftIsStruckInsteadOfBoarding() {
        var player = NavigationPlayer()
        player.walkToTram()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 0))))
        player.stand(at: (-200, 100), until: 601)
        #expect(player.state.problem?.kind == .missedRide)
        let missed = instruction(player)
        #expect(missed.sentence == "T1 has left")
        #expect(missed.isValueStruck)
        #expect(missed.tone == .cancelled)
    }

    @Test func aTurnShowsItsDistanceAndStreet() {
        var player = onStreets()
        player.move(from: (0, 0), to: (0, 40), speed: 1.4)
        let turn = instruction(player)
        #expect(turn.symbol == .turn(.left))
        #expect(turn.value == "60 m")
        #expect(turn.sentence == "Turn left onto Rue Goethe")
        #expect(turn.short == "60 m")
        #expect(turn.summary == "Rue Goethe")
        #expect(turn.next?.text == "Then straight on for 200 m")
        #expect(turn.spoken.hasPrefix("60 metres. Turn left onto Rue Goethe"))

        // Close by, the number would only jump.
        player.move(from: (0, 40), to: (0, 92), speed: 1.4)
        let now = instruction(player)
        #expect(now.value == "Turn left")
        #expect(now.sentence == "Onto Rue Goethe")
        #expect(now.short == "Left")
    }

    @Test func weakSignalNeverShowsADistance() {
        var player = onStreets()
        player.move(from: (0, 0), to: (0, 40), speed: 1.4)
        player.accuracy = 80
        player.fix((0, 50))
        let instruction = instruction(player)
        #expect(instruction.notice == .weakLocation)
        #expect(instruction.noticeText == "Weak location signal. Check the street name.")
        #expect(instruction.value == "Turn left")
        for text in [instruction.value, instruction.short, instruction.sentence, instruction.summary] {
            #expect(text.rangeOfCharacter(from: .decimalDigits) == nil)
        }
    }

    @Test func aLongStretchSaysStraightOn() {
        let long = Fixtures.walk(
            "long", [(0, 0), (0, 900), (-100, 900)], from: "A", to: "Home", departs: 0, arrives: 900
        )
        var player = NavigationPlayer(Fixtures.option([long]))
        player.move(from: (0, 0), to: (0, 50), speed: 1.4)
        let straight = instruction(player)
        #expect(straight.symbol == .straight)
        #expect(straight.value == "850 m")
        #expect(straight.sentence == "Continue straight on")
        #expect(straight.next?.text == "Turn left")
    }

    @Test func theDestinationHasASide() {
        var player = NavigationPlayer(Fixtures.option([Fixtures.lastWalk]))
        player.move(from: (-2_300, -2_400), to: (-2_200, -2_400), speed: 1.4)
        player.move(from: (-2_200, -2_400), to: (-2_200, -2_360), speed: 1.4)
        let near = instruction(player)
        #expect(near.symbol == .destination)
        #expect(near.value == "40 m")
        #expect(near.sentence == "Your destination is on the right")
        #expect(near.place == "Rue de Luxembourg")
        player.move(from: (-2_200, -2_360), to: (-2_200, -2_320), speed: 1.4)
        #expect(instruction(player).value == "You're here")
    }

    @Test func distancesRoundCalmly() {
        let format = composer("en_GB").format
        #expect(format.distance(19) == nil)
        #expect(format.distance(84) == "80 m")
        #expect(format.distance(299) == "300 m")
        #expect(format.distance(612) == "600 m")
        #expect(format.distance(974) == "950 m")
        #expect(format.distance(990) == "1 km")
        #expect(format.distance(1_240) == "1.2 km")
        #expect(composer("de_LU").format.distance(1_240) == "1,2 km")
        let miles = composer("en_GB", miles: true).format
        #expect(miles.distance(84) == "300 ft")
        #expect(miles.distance(1_240) == "0.8 mi")
    }

    // MARK: Boarding and riding

    private func waiting(_ leg: RoutePlan.Leg? = nil) -> NavigationPlayer {
        var player = NavigationPlayer()
        player.walkToTram()
        if let leg { player.send(.live(Fixtures.route(replacing: leg))) }
        return player
    }

    @Test func waitingShowsTheTimeAndPlatform() {
        let planned = instruction(waiting())
        #expect(planned.symbol == .line(name: "T1", mode: .tram))
        #expect(planned.value == composer().format.clock(Fixtures.at(480)))
        #expect(planned.sentence == "Board towards Findel")
        #expect(planned.place == "Place de Metz, Platform 1")
        #expect(planned.tone == .normal)
        #expect(planned.summary == "Platform 1, towards Findel")

        let live = instruction(waiting(Fixtures.delayed(Fixtures.tram, by: 0)))
        #expect(live.tone == .onTime)
        let late = instruction(waiting(Fixtures.delayed(Fixtures.tram, by: 180, status: .delayed)))
        #expect(late.tone == .late)
        #expect(late.detail == "3 min late")
        #expect(late.value == composer().format.clock(Fixtures.at(660)))
        let cancelled = instruction(waiting(Fixtures.delayed(Fixtures.tram, by: 0, status: .cancelled)))
        #expect(cancelled.isValueStruck)
        #expect(cancelled.tone == .cancelled)
        let moved = instruction(waiting(Fixtures.delayed(Fixtures.tram, by: 0, platform: .some("2"))))
        #expect(moved.value == "Platform 2")
        #expect(moved.sentence == "T1 now leaves from Platform 2")
    }

    @Test func theLastMinuteSaysBoardNow() {
        var player = waiting()
        player.stand(at: (-200, 100), until: 430)
        let instruction = instruction(player)
        #expect(instruction.value == "Board now")
        #expect(instruction.tone == .act)
        #expect(instruction.short == "Now")
    }

    @Test func ridingCountsStops() {
        var player = NavigationPlayer()
        player.boardTram()
        let start = instruction(player)
        #expect(start.value == "3 stops")
        #expect(start.sentence == "Get off at Luxexpo")
        #expect(start.place == "Arrives \(composer().format.clock(Fixtures.at(900)))")
        player.move(from: (-500, 100), to: (-1_600, 100), speed: 12)
        let end = instruction(player)
        #expect(end.value == "Next stop")
        #expect(end.tone == .act)
    }

    @Test func oldTimesAreMarkedWhenThereIsNoConnection() {
        var player = NavigationPlayer()
        player.boardTram()
        player.send(.liveFailed)
        #expect(instruction(player).notice == .offline)
        player.send(.live(Fixtures.route))
        player.send(.liveFailed)
        #expect(instruction(player).notice == nil)
        player.move(from: (-500, 100), to: (-700, 100), speed: 1)
        #expect(instruction(player).notice == .offline)
    }

    // MARK: Problems

    @Test func aLostConnectionExplainsTheWayOut() throws {
        var player = NavigationPlayer()
        player.boardTram()
        player.send(.live(Fixtures.route(replacing: Fixtures.delayed(Fixtures.tram, by: 480, status: .delayed))))
        player.stand(at: (-500, 100), until: 570)
        var problem = try #require(player.state.problem)
        let searching = composer().presentation(of: problem, in: player.state)
        #expect(searching.title == "You'll miss bus 211")
        #expect(searching.option == nil)
        #expect(searching.isSearching)
        #expect(searching.keepTitle == "Keep my route")

        let next = Fixtures.delayed(Fixtures.bus, by: 1_800)
        player.send(
            .alternative(
                .init(
                    id: "later",
                    change: .route(Fixtures.option([Fixtures.change, next, Fixtures.lastWalk]), stepIndex: 2),
                    arrival: Fixtures.at(4_200),
                    delay: 2_220
                ),
                problemID: problem.id
            )
        )
        problem = try #require(player.state.problem)
        let option = try #require(composer().presentation(of: problem, in: player.state).option)
        #expect(option.change == "37 min later")
        #expect(option.takeTitle == "Take the \(composer().format.clock(Fixtures.at(3_000)))")
        #expect(option.lines.map(\.name) == ["211"])
    }

    // MARK: Languages

    private static let languages = ["en", "de", "fr", "lb", "pt"]

    /// Every string of the catalog, by language.
    private func strings(_ language: String) throws -> [String: Any] {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        var all: [String: Any] = [:]
        for kind in ["strings", "stringsdict"] {
            let file = URL(filePath: path).appending(path: "Navigation.\(kind)")
            guard let data = try? Data(contentsOf: file) else { continue }
            let found = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            all.merge(found ?? [:]) { first, _ in first }
        }
        return all
    }

    @Test func everySentenceExistsInEveryLanguage() throws {
        let german = try strings("de")
        #expect(german.count > 150)
        for language in Self.languages where language != "en" {
            let found = try strings(language)
            #expect(Set(found.keys) == Set(german.keys), "\(language)")
            #expect(found.values.allSatisfy { ($0 as? String)?.isEmpty != true })
        }
    }

    @Test(arguments: [
        ("de_LU", "60 m", "Links abbiegen auf Rue Goethe"),
        ("fr_LU", "60 m", "Tournez à gauche sur Rue Goethe"),
        ("lb_LU", "60 m", "Lénks ofbéien op Rue Goethe"),
        ("pt_PT", "60 m", "Vire à esquerda para Rue Goethe"),
    ])
    func turnsAreTranslated(language: String, value: String, sentence: String) {
        var player = onStreets()
        player.move(from: (0, 0), to: (0, 40), speed: 1.4)
        let instruction = instruction(player, language)
        // French puts a narrow space before the unit.
        #expect(instruction.value.replacing(/\s/, with: " ") == value)
        #expect(instruction.sentence == sentence)
    }
}

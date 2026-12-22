#if DEBUG || targetEnvironment(simulator)
import Foundation

nonisolated extension BikeShareStation {
    static let theater = simulated("theater", "Theater", 49.617000, 6.126200, bikes: 7, docks: 9)
    static let philharmonie = simulated("philharmonie", "Philharmonie", 49.619000, 6.142200, bikes: 4, docks: 6)
    static let routBreck = simulated("rout-breck", "Rout Bréck", 49.618900, 6.137600, bikes: 5, docks: 11)
    static let europaparlament = simulated(
        "europaparlament",
        "Europaparlament",
        49.620700,
        6.147800,
        bikes: 8,
        docks: 4
    )

    private static func simulated(
        _ id: String,
        _ name: String,
        _ latitude: Double,
        _ longitude: Double,
        bikes: Int,
        docks: Int
    ) -> BikeShareStation {
        .init(
            id: "simulated-\(id)",
            name: name,
            location: .init(name: name, latitude: latitude, longitude: longitude),
            bikesAvailable: bikes,
            docksAvailable: docks,
            capacity: bikes + docks,
            isOpen: true
        )
    }
}

/// The trips the scenarios play. Places, lines and paths are real, times are not.
nonisolated extension SimulatedTrip {
    /// T1, then bus 211: the one with everything in it.
    static let tramAndBus = SimulatedTrip(
        id: "tramAndBus",
        parts: [
            .walk(.toTheater),
            .ride(.tram, from: 0, to: 8),
            .walk(.toBusStation),
            .ride(.bus211, from: 0, to: 2, wait: 180),
            .walk(.mierchenToHome),
        ],
        waysOut: [
            [.walk(.toBusStation), .ride(.bus211, from: 0, to: 2), .walk(.mierchenToHome)],
            // The first tram has gone.
            [
                .walk(.toTheater), .ride(.tram, from: 0, to: 8), .walk(.toBusStation),
                .ride(.bus211, from: 0, to: 2), .walk(.mierchenToHome),
            ],
            // Got off one stop late.
            [.walk(.freinenToHome)],
        ],
        platforms: ["tram": "1", "bus211": "5", "bus201": "4"]
    )

    /// The same trip, with another bus to the same village a little later.
    static let tramAndEitherBus = {
        var trip = tramAndBus
        trip.waysOut.append(
            [.walk(.toBusStation), .ride(.bus201, from: 0, to: 2), .walk(.mierchenToHome)]
        )
        trip.otherLines = [(.bus201, 34 * 60)]
        return trip
    }()

    /// Only the bus, but bus 7 leaves from the same station shortly before it.
    static let wrongBus = {
        let bus7 = SimulatedLine.bus7
        let back = SimulatedWalk(
            from: bus7.stops[3].point,
            to: SimulatedLine.bus211.stops[0].point,
            line: bus7.path.slice(from: bus7.along[2], to: bus7.along[3]).reversed()
        )
        return SimulatedTrip(
            id: "wrongBus",
            parts: [
                .walk(.toBusStation),
                .ride(.bus211, from: 0, to: 2, wait: 4 * 60),
                .walk(.mierchenToHome),
            ],
            waysOut: [[.walk(back), .ride(.bus211, from: 0, to: 2), .walk(.mierchenToHome)]],
            otherLines: [(bus7, 3 * 60)],
            platforms: ["bus211": "5"]
        )
    }()

    /// Only the bus. It is the same one, and another line follows it sooner.
    static let busHome = SimulatedTrip(
        id: "busHome",
        parts: [
            .walk(.toBusStation),
            .ride(.bus211, from: 0, to: 2, wait: 120),
            .walk(.mierchenToHome),
        ],
        waysOut: [
            [.walk(.toBusStation), .ride(.bus211, from: 0, to: 2), .walk(.mierchenToHome)],
            [.walk(.toBusStation), .ride(.bus201, from: 0, to: 2), .walk(.mierchenToHome)],
        ],
        otherLines: [(.bus201, 9 * 60)],
        platforms: ["bus211": "5", "bus201": "4"]
    )

    static let tramToCoque = SimulatedTrip(
        id: "tramToCoque",
        parts: [.walk(.toTheater), .ride(.tram, from: 0, to: 4), .walk(.toCoque)],
        waysOut: [
            [.ride(.tramBack, from: 4, to: 5), .walk(.toCoque)],
            [.walk(.toTheater), .ride(.tram, from: 0, to: 4), .walk(.toCoque)],
            // Got off one stop early.
            [.walk(.europaparlamentToCoque)],
        ],
        otherLines: [(.tramBack, 10 * 60)],
        platforms: ["tram": "1", "tramBack": "2"]
    )

    static let trainAndTrain = SimulatedTrip(
        id: "trainAndTrain",
        parts: [
            .walk(.toWalferdange),
            .ride(.regionalExpress, from: 0, to: 2),
            .ride(.trainToDiekirch, from: 0, to: 1, wait: 5 * 60),
            .walk(.diekirchTrainToHome),
        ],
        waysOut: [
            [.ride(.trainToDiekirch, from: 0, to: 1), .walk(.diekirchTrainToHome)],
            [.walk(.toEttelbruckBus), .ride(.bus180, from: 0, to: 6), .walk(.diekirchBusToHome)],
        ],
        otherLines: [(.bus180, 38 * 60)],
        platforms: ["regionalExpress": "1", "trainToDiekirch": "3"]
    )

    /// Bus 7 becomes bus 25 while the rider stays seated.
    static let busWithTwoNumbers = SimulatedTrip(
        id: "busWithTwoNumbers",
        parts: [
            .walk(.toHackin),
            .ride(.bus7, from: 0, to: 3),
            .continues(.bus25, to: 4),
            .walk(.toOffice),
        ]
    )

    static let sharedBike = SimulatedTrip(
        id: "sharedBike",
        parts: [
            .walk(.toBikeStation),
            .bike(from: .theater, to: .philharmonie, path: .byBike),
            .walk(.toMudam),
        ],
        otherStations: [.routBreck, .europaparlament]
    )

    static let funicularAndTrain = SimulatedTrip(
        id: "funicularAndTrain",
        parts: [
            .walk(.toTheater),
            .ride(.tram, from: 0, to: 1),
            .walk(.toFunicular),
            .funicular(
                .init(from: PafendallFunicularConnection.upper, to: PafendallFunicularConnection.lower, line: [])
            ),
            .walk(.funicularToTrain),
            .ride(.trainToEttelbruck, from: 0, to: 2, wait: 120),
            .walk(.walferdangeToHome),
        ],
        platforms: ["tram": "1", "trainToEttelbruck": "2"]
    )

    static let onFoot = SimulatedTrip(id: "onFoot", parts: [.walk(.everyTurn)])
}

nonisolated extension SimulatedLine {
    /// Stop 4 is Universitéit and stop 5 is Coque.
    static let tramBack = tram.reversed(id: "tramBack", headsign: "Luxembourg, Cloche d'Or Stadion")
}
#endif

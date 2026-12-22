#if DEBUG || targetEnvironment(simulator)
import Foundation

nonisolated extension SimulationScenario {
    /// Every situation navigation knows, in the order they are played.
    static let all: [SimulationScenario] =
        wholeTrips + walking + boarding + riding + changing + bikesAndFunicular + app

    static func named(_ id: String) -> SimulationScenario? { all.first { $0.id == id } }
}

nonisolated extension SimulationScenario {
    fileprivate static let wholeTrips: [SimulationScenario] = [
        .init(
            id: "everything-wrong",
            group: .trip,
            title: "Everything goes wrong",
            summary: "Wrong way, new platform, late tram, missed bus, the next bus, and past the stop",
            trip: .tramAndBus,
            events: [
                .init(.walked(70), "You walk the wrong way", .turnAround(25)),
                .init(.departure(in: 180), "The tram leaves from another platform", .platform(.tram, "2")),
                .init(.departure(in: 100), "The tram is 2 minutes late", .delay(.tram, 120)),
                .init(.phase(.riding, after: 5), "You are on the tram"),
                .init(.phase(.walking, after: 2), "You change to the bus"),
                .init(.departure(in: 40), "The bus is here, but you don’t get on", .missRide),
                .init(.departure(in: -10), "The bus has left without you"),
                .init(.problem(after: 1), "Navigation notices that you missed it"),
                .init(.phase(.riding, after: 5), "You are on the next bus"),
                .init(.stopsLeft(1), "You don’t notice your stop", .stayOn(stops: 1)),
                .init(.problem(after: 1), "You are past your stop"),
            ],
            expects: [
                .phase(.walking), .turnAround, .phase(.waiting), .platformChange, .late, .boardNow,
                .phase(.riding), .nextStop, .phase(.walking), .phase(.waiting), .boardNow,
                .problem(.missedRide), .offer(.missedRide), .tap(.take), .boardNow, .phase(.riding),
                .problem(.passedStop), .offer(.passedStop), .phase(.walking), .phase(.arrived),
            ]
        ),
        .init(
            id: "everything-right",
            group: .trip,
            title: "Everything goes right",
            summary: "The same trip without any trouble, with the buttons on the way",
            trip: .tramAndBus,
            events: [
                .init(.departure(in: 5), "You tap “I’m on board”", .tap(.boarded)),
                .init(.end(in: 5), "You tap “I got off”", .tap(.gotOff)),
            ],
            expects: [
                .phase(.walking), .turn(.left), .alert(.turns), .phase(.waiting), .boardNow, .alert(.boarding),
                .tap(.boarded), .phase(.riding), .nextStop, .alert(.yourStop), .tap(.gotOff), .phase(.walking),
                .phase(.waiting), .boardNow, .phase(.riding), .nextStop, .phase(.walking), .phase(.arrived),
            ]
        ),
    ]

    fileprivate static let walking: [SimulationScenario] = [
        .init(
            id: "every-turn",
            group: .walking,
            title: "Every kind of turn",
            summary: "Left, right, slight and sharp, crossing, lift, stairs, escalator and turning around",
            trip: .onFoot,
            expects: [
                .turn(.right), .turn(.crossing), .twoTurns, .turn(.right), .turn(.slightRight), .straight,
                .turn(.slightLeft), .turn(.sharpRight), .turn(.lift), .turn(.stairs), .turn(.turnAround),
                .turn(.left), .turn(.escalator), .turn(.sharpLeft), .phase(.arrived),
            ]
        ),
        .init(
            id: "wrong-way",
            group: .walking,
            title: "Wrong way",
            summary: "“Turn around” until you do",
            trip: .tramToCoque,
            events: [
                .init(.walked(75), "You walk back the way you came", .turnAround(30)),
                .init(.next(after: 34), "You turn around"),
                .init(.next(after: 30), "You are on your way again", .finish),
            ],
            expects: [.phase(.walking), .turnAround, .turn(.right)]
        ),
        .init(
            id: "off-path",
            group: .walking,
            title: "Leaving the path",
            summary: "You miss a turn and get a new path",
            trip: .tramToCoque,
            events: [
                .init(.walked(120), "You go straight on where you should turn", .missTurn),
                .init(.next(after: 150), "You are on the new path", .finish),
            ],
            expects: [.phase(.walking), .turn(.right), .newPath]
        ),
        .init(
            id: "weak-signal",
            group: .walking,
            title: "Weak signal",
            summary: "The position is too rough for distances",
            trip: .tramToCoque,
            events: [
                .init(.walked(60), "Your phone only knows roughly where you are", .signal(.weak)),
                .init(.next(after: 60), "The signal is back", .signal(.good)),
                .init(.next(after: 25), "Distances are shown again", .finish),
            ],
            expects: [.phase(.walking), .turn(.right), .notice(.weakLocation), .alert(.turns)]
        ),
        .init(
            id: "too-slow",
            group: .walking,
            title: "Too slow",
            summary: "You won’t reach the first tram, so another one is offered",
            trip: .tramAndBus,
            events: [
                .init(.walked(60), "You take your time", .walk(speed: 0.4)),
                .init(.problem(after: 2), "You won’t reach the tram in time"),
                .init(.next(after: 10), "You go on at a normal pace", .walk(speed: 1.4)),
                .init(.next(after: 30), "You are on your way to the next tram", .finish),
            ],
            expects: [
                .phase(.walking), .problem(.missedConnection), .offer(.missedConnection), .tap(.take),
                .turn(.right),
            ]
        ),
    ]

    fileprivate static let boarding: [SimulationScenario] = [
        .init(
            id: "late",
            group: .boarding,
            title: "Late, then “Board now”",
            summary: "The tram comes 4 minutes late",
            trip: .tramToCoque,
            events: [
                .init(.departure(in: 150), "The tram is 4 minutes late", .delay(.tram, 240)),
                .init(.departure(in: 60), "Here it comes"),
                .init(.phase(.riding, after: 20), "You are on board", .finish),
            ],
            expects: [.phase(.waiting), .late, .boardNow, .alert(.boarding), .phase(.riding)]
        ),
        .init(
            id: "platform-change",
            group: .boarding,
            title: "New platform while you wait",
            summary: "The tram leaves from platform 2 instead of 1",
            trip: .tramToCoque,
            events: [
                .init(.departure(in: 150), "The tram leaves from another platform", .platform(.tram, "2")),
                .init(.phase(.riding, after: 20), "You are on board", .finish),
            ],
            expects: [.phase(.waiting), .platformChange, .alert(.boarding), .boardNow, .phase(.riding)]
        ),
        .init(
            id: "cancelled-waiting",
            group: .boarding,
            title: "Cancelled while you wait",
            summary: "The tram won’t come, and the next one is offered",
            trip: .tramToCoque,
            events: [
                .init(.departure(in: 150), "The tram is cancelled", .cancel(.tram)),
                .init(.phase(.riding, after: 20), "You are on the next tram", .finish),
            ],
            expects: [
                .phase(.waiting), .problem(.cancelled), .alert(.problems), .offer(.cancelled), .tap(.take),
                .boardNow, .phase(.riding),
            ]
        ),
        .init(
            id: "missed-bus",
            group: .boarding,
            title: "It leaves without you",
            summary: "You miss the 211, and the 201 to the same stop is offered",
            trip: .busHome,
            events: [
                .init(.departure(in: 40), "The bus is here, but you don’t get on", .missRide),
                .init(.departure(in: -10), "The bus has left without you"),
                .init(.problem(after: 1), "Navigation notices that you missed it"),
                .init(.phase(.riding, after: 20), "You are on the 201", .finish),
            ],
            expects: [
                .phase(.waiting), .boardNow, .problem(.missedRide), .searching, .offer(.missedRide),
                .tap(.take), .boardNow, .phase(.riding),
            ]
        ),
        .init(
            id: "only-late",
            group: .boarding,
            title: "Reported gone, but only late",
            summary: "Live data says the bus has left. Then it learns that it is late",
            trip: .busHome,
            events: [
                .init(.departure(in: 50), "The bus is late, but live data doesn’t know", .hiddenDelay(.bus211, 300)),
                .init(.problem(after: 1), "For live data the bus has left"),
                .init(.problem(after: 14), "Live data finds the bus: 5 minutes late", .delay(.bus211, 300)),
                .init(.phase(.riding, after: 20), "You are on board", .finish),
            ],
            expects: [.phase(.waiting), .boardNow, .problem(.missedRide), .late, .boardNow, .phase(.riding)],
            takesOffers: false
        ),
        .init(
            id: "wrong-bus",
            group: .boarding,
            title: "On the wrong bus",
            summary: "You get on bus 7 instead of the 211. “Get off”, then the way back",
            trip: .wrongBus,
            events: [
                .init(.phase(.waiting, after: 10), "You will get on bus 7 instead of the 211", .boardWrong(.bus7)),
                .init(.departure(in: 35), "You are on the wrong bus"),
                .init(.problem(after: 1), "Navigation notices that this is not the 211"),
                .init(.next(after: 48), "You got off at the next stop"),
                .init(.phase(.walking, after: 5), "You walk back to the station"),
                .init(.phase(.riding, after: 20), "You are on the right bus", .finish),
            ],
            expects: [
                .phase(.waiting), .problem(.otherVehicle), .getOff, .alert(.problems), .searching,
                .offer(.otherVehicle), .tap(.take), .phase(.walking), .phase(.waiting), .boardNow, .phase(.riding),
            ],
            opensAt: .phase(.waiting)
        ),
    ]
}
#endif

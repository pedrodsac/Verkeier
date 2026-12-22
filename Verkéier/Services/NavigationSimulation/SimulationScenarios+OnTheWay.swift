#if DEBUG || targetEnvironment(simulator)
import Foundation

nonisolated extension SimulationScenario {
    static let riding: [SimulationScenario] = [
        .init(
            id: "tunnel",
            group: .riding,
            title: "No signal on board",
            summary: "As in a tunnel: the clock counts the stops",
            trip: .tramToCoque,
            events: [
                .init(.phase(.riding, after: 45), "Your phone loses its position", .signal(.none)),
                .init(.next(after: 90), "Still no position: the clock counts the stops"),
                .init(.phase(.walking, after: 1), "Off the tram, still no position. The path starts at your stop"),
                .init(.next(after: 20), "Your position is back", .signal(.good)),
                .init(.next(after: 25), "You are on your way", .finish),
            ],
            expects: [
                .phase(.riding), .countsByClock, .nextStop, .phase(.walking), .notice(.weakLocation), .turn(.left),
            ],
            opensAt: .phase(.waiting)
        ),
        .init(
            id: "number-change",
            group: .riding,
            title: "Bus 7 becomes bus 25",
            summary: "“Stay on” while the number changes",
            trip: .busWithTwoNumbers,
            expects: [
                .phase(.waiting), .phase(.riding), .staysOn, .nextStop, .phase(.walking), .phase(.arrived),
            ]
        ),
        .init(
            id: "off-early",
            group: .riding,
            title: "Off too early",
            summary: "You get off one stop before yours, and walk on",
            trip: .tramToCoque,
            events: [
                .init(.stopsLeft(2), "You will get off one stop too early", .getOffEarly(stops: 1)),
                .init(.next(after: 82), "You are off the tram, one stop too early"),
                .init(.problem(after: 1), "Navigation notices that you are on foot"),
            ],
            expects: [
                .phase(.riding), .problem(.leftEarly), .offer(.leftEarly), .tap(.take), .phase(.walking),
                .phase(.arrived),
            ],
            opensAt: .phase(.riding)
        ),
        .init(
            id: "past-stop",
            group: .riding,
            title: "Past your stop, and back",
            summary: "You stay on one stop too long and take the tram back",
            trip: .tramToCoque,
            events: [
                .init(.stopsLeft(1), "You don’t notice your stop", .stayOn(stops: 1)),
                .init(.problem(after: 1), "You are past your stop"),
                .init(.phase(.waiting, after: 5), "You wait for the tram back"),
            ],
            expects: [
                .phase(.riding), .nextStop, .problem(.passedStop), .offer(.passedStop), .tap(.take),
                .phase(.waiting), .phase(.riding), .nextStop, .phase(.walking), .phase(.arrived),
            ],
            opensAt: .phase(.waiting)
        ),
        .init(
            id: "not-on-tram",
            group: .riding,
            title: "“I’m not on this tram”",
            summary: "You got off, but your phone places you on the tram",
            trip: .tramToCoque,
            events: [
                .init(.stopsLeft(1), "You get off, but your phone stays on the tram", .stayOn(stops: 1)),
                .init(.problem(after: 7), "You say that you are not on the tram", .tap(.notOnBoard)),
            ],
            expects: [
                .phase(.riding), .problem(.passedStop), .tap(.notOnBoard), .phase(.walking), .phase(.arrived),
            ],
            opensAt: .phase(.waiting),
            takesOffers: false
        ),
    ]

    static let changing: [SimulationScenario] = [
        .init(
            id: "train-to-train",
            group: .changing,
            title: "Train to train, new platform",
            summary: "The platform changes while you change trains in Ettelbruck",
            trip: .trainAndTrain,
            events: [
                .init(.phase(.riding, after: 30), "You are on the train to Ettelbruck"),
                .init(
                    .phase(.waiting, after: 45),
                    "The train to Diekirch leaves from another platform",
                    .platform(.trainToDiekirch, "5")
                ),
            ],
            expects: [
                .phase(.riding), .nextStop, .phase(.waiting), .platformChange, .boardNow, .phase(.riding),
                .nextStop, .phase(.walking), .phase(.arrived),
            ],
            opensAt: .nextStop
        ),
        .init(
            id: "tight-change",
            group: .changing,
            title: "A tight change, just made",
            summary: "The tram is late, so there is no time to spare",
            trip: .tramAndBus,
            events: [
                .init(.phase(.riding, after: 60), "The tram gets 2½ minutes late", .delay(.tram, 150)),
                .init(.phase(.walking, after: 5), "You hurry to the bus", .walk(speed: 1.7)),
                .init(.phase(.riding, after: 20), "You made it", .finish),
            ],
            expects: [
                .phase(.riding), .tight, .nextStop, .phase(.walking), .phase(.waiting), .boardNow,
                .phase(.riding),
            ],
            opensAt: .phase(.riding)
        ),
        .init(
            id: "missed-change",
            group: .changing,
            title: "You’ll miss the bus",
            summary: "The tram gets later and later. The next bus is offered while you ride",
            trip: .tramAndEitherBus,
            events: [
                .init(.phase(.riding, after: 60), "The tram gets 6 minutes late", .delay(.tram, 360)),
                .init(.problem(after: 1), "You won’t reach your bus any more"),
                .init(.phase(.walking, after: 5), "You walk to the next bus"),
                .init(.phase(.riding, after: 20), "You are on the 201", .finish),
            ],
            expects: [
                .phase(.riding), .problem(.missedConnection), .searching, .offer(.missedConnection), .tap(.take),
                .nextStop, .phase(.walking), .phase(.waiting), .boardNow, .phase(.riding),
            ],
            opensAt: .phase(.riding)
        ),
        .init(
            id: "cancelled-riding",
            group: .changing,
            title: "Your next train is cancelled",
            summary: "You find out on the first train and take the bus from Ettelbruck",
            trip: .trainAndTrain,
            events: [
                .init(.phase(.riding, after: 90), "The train to Diekirch is cancelled", .cancel(.trainToDiekirch)),
                .init(.phase(.walking, after: 5), "You walk to the bus"),
                .init(.phase(.riding, after: 20), "You are on the 180", .finish),
            ],
            expects: [
                .phase(.riding), .problem(.cancelled), .offer(.cancelled), .tap(.take), .nextStop,
                .phase(.walking), .phase(.waiting), .phase(.riding),
            ],
            opensAt: .phase(.riding)
        ),
        .init(
            id: "keep-route",
            group: .changing,
            title: "Keep my route, then it gets worse",
            summary: "You keep your bus. When the tram gets even later, you are asked again",
            trip: .tramAndEitherBus,
            events: [
                .init(.phase(.riding, after: 40), "The tram gets 6 minutes late", .delay(.tram, 360)),
                .init(.problem(after: 5), "You keep your route", .tap(.keep)),
                .init(.next(after: 30), "The tram gets 11 minutes late", .delay(.tram, 660)),
                .init(.next(after: 70), "You go on with the new route", .finish),
            ],
            expects: [
                .phase(.riding), .problem(.missedConnection), .offer(.missedConnection), .tap(.keep),
                .problem(.missedConnection), .offer(.missedConnection), .tap(.take),
            ],
            opensAt: .phase(.riding)
        ),
        .init(
            id: "no-way-out",
            group: .changing,
            title: "No other route",
            summary: "The bus is cancelled and nothing else goes there",
            trip: .busHome,
            events: [
                .init(.departure(in: 110), "The bus is cancelled", .noWaysOut, .cancel(.bus211)),
                .init(.problem(after: 12), "Nothing else goes there"),
                .init(.next(after: 12), "You can only keep your route or look yourself", .finish),
            ],
            expects: [.phase(.waiting), .problem(.cancelled), .alert(.problems), .noOffer(.cancelled)]
        ),
    ]
}
#endif

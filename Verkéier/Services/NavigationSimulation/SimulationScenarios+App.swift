#if DEBUG || targetEnvironment(simulator)
import Foundation

nonisolated extension SimulationScenario {
    static let bikesAndFunicular: [SimulationScenario] = [
        .init(
            id: "full-station",
            group: .bikes,
            title: "vel’OH! station full",
            summary: "The last dock goes while you ride. Another station is offered",
            trip: .sharedBike,
            events: [
                .init(.phase(.takingBike, after: 12), "You tap “I have a bike”", .tap(.tookBike)),
                .init(.next(after: 40), "Your station fills up", .fillStation(.philharmonie)),
                .init(.problem(after: 1), "There is no dock left"),
                .init(.end(in: 3), "You tap “I returned it”", .tap(.returnedBike)),
            ],
            expects: [
                .phase(.walking), .phase(.takingBike), .tap(.tookBike), .phase(.biking), .problem(.stationFull),
                .offer(.stationFull), .tap(.take), .tap(.returnedBike), .phase(.walking), .phase(.arrived),
            ]
        ),
        .init(
            id: "funicular",
            group: .bikes,
            title: "Funicular without a timetable",
            summary: "Tram, funicular, then the train from Pfaffenthal",
            trip: .funicularAndTrain,
            expects: [
                .phase(.riding), .nextStop, .phase(.walking), .phase(.waiting), .funicular, .boardNow,
                .phase(.riding), .nextStop, .phase(.walking), .phase(.arrived),
            ],
            opensAt: .phase(.riding)
        ),
    ]

    static let app: [SimulationScenario] = [
        .init(
            id: "no-location",
            group: .app,
            title: "No location",
            summary: "You say with Back and Next where you are",
            trip: .tramToCoque,
            events: [
                .init(.phase(.walking, after: 20), "You tap Next too early", .tap(.next)),
                .init(.phase(.waiting, after: 15), "You tap Back", .tap(.back)),
                .init(.phase(.walking, after: 20), "You are at the stop and tap Next", .tap(.next)),
                .init(.phase(.riding, after: 3), "The app assumes you got on"),
                .init(.phase(.walking, after: 20), "You are there and tap Next", .tap(.next)),
            ],
            expects: [
                .notice(.noLocation), .tap(.next), .phase(.waiting), .tap(.back), .phase(.walking), .tap(.next),
                .phase(.waiting), .phase(.riding), .countsByClock, .nextStop, .phase(.walking), .tap(.next),
                .phase(.arrived),
            ],
            usesLocation: false
        ),
        .init(
            id: "offline",
            group: .app,
            title: "Offline",
            summary: "Times come from the timetable until the connection is back",
            trip: .tramToCoque,
            events: [
                .init(.walked(80), "You lose your connection", .offline(true)),
                .init(.phase(.riding, after: 60), "The connection is back", .offline(false)),
                .init(.next(after: 45), "Live times are back", .finish),
            ],
            expects: [.phase(.walking), .phase(.waiting), .notice(.offline), .boardNow, .phase(.riding)]
        ),
        .init(
            id: "every-screen",
            group: .app,
            title: "Every screen, and the app closed",
            summary: "All steps, the small bar, iOS closing the app, and the question at the end",
            trip: .tramToCoque,
            events: [
                .init(.walked(50), "You look at all steps", .show(.allSteps)),
                .init(.next(after: 25), "You close the list", .show(.navigation)),
                .init(.next(after: 20), "You use the rest of the app", .show(.bar)),
                .init(.next(after: 40), "You return to navigation", .show(.navigation)),
                .init(.phase(.riding, after: 40), "iOS closes the app", .closeApp(30)),
                .init(.next(after: 32), "The app is open again and goes on"),
                .init(.next(after: 30), "You tap End", .show(.endQuestion)),
                .init(.next(after: 16), "You change your mind", .show(.navigation)),
            ],
            expects: [
                .screen(.allSteps), .screen(.navigation), .screen(.bar), .screen(.navigation), .phase(.riding),
                .appClosed, .appReopened, .phase(.riding), .screen(.endQuestion), .screen(.navigation),
                .phase(.walking), .phase(.arrived),
            ]
        ),
    ]

    /// Navigation has no rule for these mistakes yet. This is what it does today.
    static let open: [SimulationScenario] = [
        .init(
            id: "mistakes",
            group: .open,
            title: "Off too early, and on the wrong bus",
            summary: "Navigation doesn’t notice either mistake at once",
            trip: .mistakes,
            events: [
                .init(.stopsLeft(3), "You are about to get off one stop too early", .getOffEarly(stops: 1)),
                .init(.stopsLeft(1), "You walk the rest. Nothing tells you that you got off too early"),
                .init(.phase(.walking, after: 3), "You reached the right stop on foot"),
                .init(.phase(.waiting, after: 10), "You will get on bus 7 instead of the 211", .boardWrong(.bus7)),
                .init(.departure(in: 0), "You are on the wrong bus. Nothing tells you"),
                .init(.problem(after: 1), "Navigation only knows that the 211 has left"),
                .init(.phase(.walking, after: 30), "You go back to the station", .finish),
            ],
            expects: [
                .phase(.riding), .nextStop, .phase(.walking), .phase(.waiting), .boardNow,
                .problem(.missedRide), .offer(.missedRide), .tap(.take), .phase(.walking),
            ],
            opensAt: .phase(.riding)
        )
    ]
}
#endif

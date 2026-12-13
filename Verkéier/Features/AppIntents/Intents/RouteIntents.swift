import AppIntents

/// Plans a route to a place given by name or address.
struct PlanRouteIntent: AppIntent {
    static let title: LocalizedStringResource = "Plan Route"
    static let description = IntentDescription(
        "Plans a route from where you are to a place or address.",
        categoryName: "Routes"
    )
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    // Before iOS 26.
    static let openAppWhenRun = true

    @Parameter(title: "Destination", requestValueDialog: "Where do you want to go?")
    var destinationName: String

    @Dependency private var service: TransitIntentService

    static var parameterSummary: some ParameterSummary {
        Summary("Plan a route to \(\.$destinationName)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        // "Work" is the favourite the rider gave that name, not a place to look up.
        if let favourite = service.favourite(named: destinationName) {
            TransitIntentHandoff.save(.planRouteToStop(stopId: favourite.stop.id))
        } else {
            TransitIntentHandoff.save(.planRoute(destinationName: destinationName))
        }
        return .result()
    }
}

/// Plans a route to a stop. Unlike ``PlanRouteIntent`` it takes a stop, so a
/// Siri phrase can name a favourite.
struct GetDirectionsToStopIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Directions to Stop"
    static let description = IntentDescription(
        "Plans a route from where you are to a stop.",
        categoryName: "Routes"
    )
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    // Before iOS 26.
    static let openAppWhenRun = true

    @Parameter(title: "Stop", requestValueDialog: "Where do you want to go?")
    var stop: FavouriteStopEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Get directions to \(\.$stop)")
    }

    func perform() async throws -> some IntentResult {
        TransitIntentHandoff.save(.planRouteToStop(stopId: stop.id))
        return .result()
    }
}

/// Shows routes for a commute the rider saved: the only one, unless one is given.
struct PlanCommuteIntent: ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Plan Commute"
    static let description = IntentDescription("Plans a route for a commute you saved.", categoryName: "Routes")
    // Opens the app once it is clear which commute to show.
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    // Optional so that a rider with no commutes hears that, instead of being
    // asked to choose from none.
    @Parameter(title: "Commute", requestValueDialog: "Which commute?")
    var commute: CommuteEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Plan \(\.$commute)")
    }

    init() {}

    init(commute: CommuteEntity) {
        self.commute = commute
    }

    func perform() async throws -> some IntentResult {
        let chosen = try await chosenCommute()
        TransitIntentHandoff.save(.openCommute(id: chosen.id))
        if #available(iOS 26.0, *) {
            try await continueInForeground(alwaysConfirm: false)
        } else {
            try await requestToContinueInForeground()
        }
        return .result()
    }

    private func chosenCommute() async throws -> CommuteEntity {
        if let commute { return commute }
        let commutes = try await CommuteEntity.defaultQuery.suggestedEntities()
        guard let first = commutes.first else { throw TransitIntentError.noCommutes }
        guard commutes.count > 1 else { return first }
        return try await $commute.requestDisambiguation(among: commutes, dialog: "Which commute?")
    }
}

import AppIntents
import Foundation
import SwiftUI

/// Answers "when is my next bus?" without opening the app.
struct GetNextDeparturesIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Next Departures"
    static let description = IntentDescription(
        "Gets the next departures from a stop, with live times when they are available.",
        categoryName: "Departures",
        resultValueName: "Departures"
    )

    @Parameter(title: "Stop", requestValueDialog: "Which stop?")
    var stop: FavouriteStopEntity

    @Parameter(title: "Line", description: "Only departures of this line, such as 16 or T1.")
    var line: String?

    @Dependency private var service: TransitIntentService

    static var parameterSummary: some ParameterSummary {
        Summary("Get next departures from \(\.$stop)") {
            \.$line
        }
    }

    @MainActor
    func perform() async throws
        -> some IntentResult & ReturnsValue<[DepartureEntity]> & ProvidesDialog & ShowsSnippetView
    {
        // A snippet intent, which refreshes after each button, needs iOS 26; the
        // result type cannot depend on the release, so the board is shown as a view.
        let now = Date.now
        let board = try await service.board(forStopWithID: stop.id).upcoming(at: now, line: line)
        return .result(
            value: board.departures.prefix(10).map(DepartureEntity.init),
            dialog: DepartureDialog.dialog(for: board, now: now),
            view: DeparturesSnippetView(
                board: board,
                stop: stop,
                trackedDepartureID: service.trackedDepartureID,
                now: now
            )
        )
    }
}

/// Starts a Live Activity for a stop's next departure, without opening the app.
struct TrackNextDepartureIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Track Next Departure"
    static let description = IntentDescription(
        "Follows the next departure from a stop on the Lock Screen and in the Dynamic Island.",
        categoryName: "Departures"
    )

    @Parameter(title: "Stop", requestValueDialog: "Which stop?")
    var stop: FavouriteStopEntity

    @Dependency private var service: TransitIntentService

    static var parameterSummary: some ParameterSummary {
        Summary("Track the next departure from \(\.$stop)")
    }

    init() {}

    init(stop: FavouriteStopEntity) {
        self.stop = stop
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let tracked = try await service.trackNextDeparture(fromStopWithID: stop.id)
        return .result(dialog: DepartureDialog.tracking(tracked.departure, from: tracked.stop, now: .now))
    }
}

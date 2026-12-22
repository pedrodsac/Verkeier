import Foundation

/// The same words, packed for the Live Activity and the screens' panel.
nonisolated extension NavigationInstructionComposer {
    func activity(for state: NavigationState, at now: Date) -> NavigationActivityAttributes.ContentState {
        let instruction = instruction(for: state, at: now)
        var card = card(instruction)
        var shown: NavigationProblemCard?
        if let problem = state.problem {
            let presentation = presentation(of: problem, in: state)
            // Getting on or off now matters more than a choice for later.
            if problem.kind == .passedStop || instruction.tone == .act || problem.search == .nothingFound {
                if card.tone != .act, problem.kind != .passedStop { card.place = presentation.title }
            } else {
                shown = problemCard(presentation)
            }
        }
        return .init(card: card, problem: shown, stale: stale(state, at: now))
    }

    func card(_ instruction: NavigationInstruction) -> NavigationCard {
        .init(
            glyph: instruction.symbol.glyph,
            value: instruction.value,
            isValueStruck: instruction.isValueStruck,
            sentence: instruction.sentence,
            place: instruction.notice == .weakLocation ? text(NavigationText.weakLocation) : instruction.place,
            // The Lock Screen shows only what changes the plan, never a countdown.
            detail: instruction.tone == .late ? instruction.detail : nil,
            tone: instruction.tone.card,
            short: instruction.short,
            summary: instruction.summary,
            spokenValue: instruction.spokenValue
        )
    }

    private func problemCard(_ problem: NavigationProblemPresentation) -> NavigationProblemCard {
        .init(
            problemID: problem.problemID,
            glyph: problem.kind == .cancelled ? .cancelled : .problem,
            title: problem.title,
            message: problem.option?.sentence ?? problem.status ?? problem.message,
            option: problem.option.map { .init(id: $0.id, arrival: $0.arrival, takeTitle: $0.takeTitle) },
            keepTitle: text(NavigationText.keep),
            short: problem.kind == .stationFull ? text(NavigationText.shortFull) : text(NavigationText.shortMissed)
        )
    }

    /// Clock times stay right when updates stop. Distances and countdowns do not.
    private func stale(_ state: NavigationState, at now: Date) -> NavigationCard {
        let open = text(NavigationText.openToContinue)
        if state.phase == .riding, let ride = state.step?.ride, let arrival = ride.arrival {
            return .init(
                glyph: NavigationInstruction.Symbol.line(name: ride.lineName, mode: ride.mode).glyph,
                value: format.clock(arrival),
                sentence: text(NavigationText.getOff(at: ride.alightingStop.name)),
                place: open,
                short: format.clock(arrival),
                summary: open
            )
        }
        if let ride = state.nextRide?.ride, !ride.isUnscheduled, let departure = ride.departure {
            return .init(
                glyph: NavigationInstruction.Symbol.line(name: ride.lineName, mode: ride.mode).glyph,
                value: format.clock(departure),
                sentence: stopLine(ride),
                place: open,
                short: format.clock(departure),
                summary: open
            )
        }
        let arrival = state.arrival(at: now).map(format.clock) ?? ""
        return .init(
            glyph: NavigationInstruction.Symbol.walk.glyph,
            value: arrival,
            sentence: destinationName(state) ?? text(NavigationText.yourDestination),
            place: open,
            short: arrival,
            summary: open
        )
    }

    /// The words of an alert: what to do, then where.
    func alert(for state: NavigationState, at now: Date) -> (title: String, body: String) {
        if let problem = state.problem, problem.kind != .passedStop {
            let presentation = presentation(of: problem, in: state)
            let body = presentation.option?.sentence ?? presentation.message ?? presentation.status ?? ""
            return (presentation.title, body)
        }
        let instruction = instruction(for: state, at: now)
        return (instruction.value, instruction.sentence)
    }
}

nonisolated extension NavigationInstruction.Symbol {
    var glyph: NavigationGlyph {
        switch self {
        case let .turn(kind): .symbol(kind.symbolName)
        case .straight: .symbol("arrow.up")
        case .walk: .symbol("figure.walk")
        case .destination: .symbol("flag.fill")
        case .turnBack: .symbol("arrow.uturn.down")
        case .arrived: .arrived
        case .bike: .bike
        case let .line(name, mode): .line(name, mode.navigationVehicle)
        }
    }
}

nonisolated extension TransportMode {
    var navigationVehicle: NavigationGlyph.Vehicle {
        switch self {
        case .tram: .tram
        case .train: .train
        case .funicular: .funicular
        case .bus, .bicycle, .walking, .unknown: .bus
        }
    }
}

nonisolated extension NavigationInstruction.Tone {
    var card: NavigationCard.Tone {
        switch self {
        case .normal: .normal
        case .onTime: .onTime
        case .late: .late
        case .cancelled: .cancelled
        case .act: .act
        }
    }
}

nonisolated extension WalkTurn.Kind {
    var symbolName: String {
        switch self {
        case .left: "arrow.turn.up.left"
        case .right: "arrow.turn.up.right"
        case .slightLeft: "arrow.up.left"
        case .slightRight: "arrow.up.right"
        case .sharpLeft: "arrow.turn.left.down"
        case .sharpRight: "arrow.turn.right.down"
        case .turnAround: "arrow.uturn.down"
        case .crossing: "figure.walk.diamond"
        case .stairs, .escalator: "figure.stairs"
        case .lift: "arrow.up.arrow.down.square"
        }
    }
}

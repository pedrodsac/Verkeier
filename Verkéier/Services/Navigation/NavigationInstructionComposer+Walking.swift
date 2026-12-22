import Foundation

/// Words for walking: the next turn, a long straight stretch, or the goal.
nonisolated extension NavigationInstructionComposer {
    /// Where a walk leads.
    enum Goal {
        case stop(NavigationRide)
        case station(NavigationBike)
        case destination(String?)
    }

    func goal(of state: NavigationState) -> Goal {
        for step in state.trip.steps.dropFirst(state.stepIndex + 1) {
            switch step {
            case let .ride(ride): return .stop(ride)
            case let .bike(bike): return .station(bike)
            case .walk: continue
            }
        }
        return .destination(destinationName(state))
    }

    private func name(of goal: Goal) -> String {
        switch goal {
        case let .stop(ride): ride.boardingStop.name
        case let .station(bike): bike.pickup.shortName
        case let .destination(name): name ?? text(NavigationText.yourDestination)
        }
    }

    func walking(_ state: NavigationState, at now: Date) -> NavigationInstruction {
        let goal = goal(of: state)
        guard let guidance = state.guide.guidance, state.location == .good || state.location == .weak else {
            return overview(goal, state: state, at: now)
        }
        if state.guide.isFacingAway, state.location == .good {
            let sentence = text(NavigationText.walkingAway(from: name(of: goal)))
            return make(
                .turnBack,
                value: text(NavigationText.turn(.turnAround)),
                sentence: sentence,
                short: text(NavigationText.shortNow),
                summary: sentence
            )
        }
        let along = state.guide.along
        var instruction: NavigationInstruction
        var distance: Double
        if let turn = guidance.nextTurn(after: along, tolerance: tuning.turnPassed) {
            distance = max(0, turn.distance - along)
            instruction =
                distance > tuning.straightDistance && state.location == .good
                ? straight(guidance, along: along, distance: distance, next: upcoming(turn))
                : self.turn(turn, distance: distance, guidance: guidance, goal: goal, state: state)
        } else {
            distance = guidance.remainingDistance(from: along)
            instruction =
                distance > tuning.straightDistance && state.location == .good
                ? straight(guidance, along: along, distance: distance, next: arriving(goal, guidance: guidance))
                : ahead(goal, distance: distance, guidance: guidance, state: state)
        }
        if state.location == .good { instruction.spokenValue = format.spokenDistance(distance) }
        if state.newPathUntil != nil {
            let line = (state.spareTime(at: now) ?? -1) >= 0 ? state.nextRide?.ride.lineName : nil
            instruction.next = .init(
                symbol: nil,
                text: text(line.map(NavigationText.newPath(stillMaking:)) ?? NavigationText.newPath)
            )
        }
        return instruction
    }

    // MARK: Turns

    private func turn(
        _ turn: WalkTurn,
        distance: Double,
        guidance: WalkGuidance,
        goal: Goal,
        state: NavigationState
    ) -> NavigationInstruction {
        let joined = guidance.joinedTurn(after: turn, within: tuning.joinedTurnDistance)
        let both = joined.flatMap { NavigationText.turns(turn.kind, $0.kind, onto: $0.street) }
        let single = turn.street.map { NavigationText.turn(turn.kind, onto: $0) } ?? NavigationText.turn(turn.kind)
        let sentence = text(both ?? single)
        let value = state.location == .good ? format.distance(distance) : nil
        let last = both == nil ? turn : joined ?? turn
        return make(
            .turn(turn.kind),
            value: value ?? text(NavigationText.turn(turn.kind)),
            // Without a distance the turn is the large value, so do not repeat it.
            sentence: value != nil || both != nil
                ? sentence
                : text(
                    turn.street.map(NavigationText.onto) ?? NavigationText.towards(name(of: goal))
                ),
            next: after(last, guidance: guidance, goal: goal),
            short: value ?? short(turn.kind),
            summary: both == nil ? turn.street ?? sentence : sentence
        )
    }

    private func short(_ kind: WalkTurn.Kind) -> String {
        if kind.isLeft { return text(NavigationText.shortLeft) }
        if kind.isRight { return text(NavigationText.shortRight) }
        return text(NavigationText.shortNow)
    }

    private func upcoming(_ turn: WalkTurn) -> NavigationInstruction.Next {
        .init(
            symbol: .turn(turn.kind),
            text: text(turn.street.map { NavigationText.turn(turn.kind, onto: $0) } ?? NavigationText.turn(turn.kind))
        )
    }

    private func after(_ turn: WalkTurn, guidance: WalkGuidance, goal: Goal) -> NavigationInstruction.Next? {
        guard let following = guidance.turns.first(where: { $0.id == turn.id + 1 }) else {
            let rest = guidance.path.length - turn.distance
            return rest > 100 ? goStraight(rest) : arriving(goal, guidance: guidance)
        }
        let gap = following.distance - turn.distance
        if gap < 60 {
            switch following.kind {
            case .crossing: return .init(symbol: .turn(.crossing), text: text(NavigationText.thenCrossing))
            case .stairs: return .init(symbol: .turn(.stairs), text: text(NavigationText.thenStairs))
            case .lift: return .init(symbol: .turn(.lift), text: text(NavigationText.thenLift))
            default: break
            }
        }
        return gap >= 20 ? goStraight(gap) : nil
    }

    private func goStraight(_ distance: Double) -> NavigationInstruction.Next {
        .init(symbol: .straight, text: text(NavigationText.thenStraight(format.length(distance))))
    }

    private func arriving(_ goal: Goal, guidance: WalkGuidance) -> NavigationInstruction.Next {
        switch goal {
        case let .stop(ride):
            .init(
                symbol: .line(name: ride.lineName, mode: ride.mode),
                text: text(NavigationText.thenAhead(ride.boardingStop.name))
            )
        case let .station(bike):
            .init(symbol: .bike, text: text(NavigationText.thenAhead(bike.pickup.shortName)))
        case .destination:
            .init(symbol: .destination, text: text(NavigationText.thenDestination(guidance.destinationSide)))
        }
    }

    // MARK: Straight on, and the goal

    private func straight(
        _ guidance: WalkGuidance,
        along: Double,
        distance: Double,
        next: NavigationInstruction.Next
    ) -> NavigationInstruction {
        let street = guidance.street(at: along)
        let sentence = text(street.map(NavigationText.continueOn) ?? NavigationText.continueStraight)
        let value = format.length(distance)
        return make(
            .straight,
            value: value,
            sentence: sentence,
            next: next,
            short: value,
            summary: street ?? sentence
        )
    }

    private func ahead(
        _ goal: Goal,
        distance: Double,
        guidance: WalkGuidance,
        state: NavigationState
    ) -> NavigationInstruction {
        let value = state.location == .good ? format.distance(distance) : nil
        let large = value ?? text(NavigationText.almostThere)
        let short = value ?? text(NavigationText.shortHere)
        switch goal {
        case let .stop(ride):
            let sentence = text(NavigationText.ahead(ride.boardingStop.name))
            return make(
                .line(name: ride.lineName, mode: ride.mode),
                value: large,
                sentence: sentence,
                place: platformLine(ride),
                short: short,
                summary: stopLine(ride)
            )
        case let .station(bike):
            let sentence = text(NavigationText.takeBike(at: bike.pickup.shortName))
            return make(
                .bike,
                value: large,
                sentence: sentence,
                place: text(NavigationText.bikesAvailable(bike.pickup.bikesAvailable)),
                short: short,
                summary: sentence
            )
        case let .destination(name):
            let sentence = text(NavigationText.destination(guidance.destinationSide))
            return make(.destination, value: large, sentence: sentence, place: name, short: short, summary: sentence)
        }
    }

    /// "Platform 1, towards Findel", or as much of it as is known.
    private func platformLine(_ ride: NavigationRide) -> String? {
        if ride.isUnscheduled { return text(NavigationText.funicular(to: ride.alightingStop.name)) }
        let platform = ride.firstLeg.platform.flatMap { $0.isEmpty ? nil : $0 }
        let direction = ride.firstLeg.navigationDirection
        return switch (platform, direction) {
        case let (platform?, direction?): text(NavigationText.platformTowards(platform, direction))
        case let (platform?, nil): text(NavigationText.platform(platform))
        case let (nil, direction?): text(NavigationText.towards(direction))
        case (nil, nil): nil
        }
    }

    /// The whole walk in one line, while no path or position is known.
    private func overview(_ goal: Goal, state: NavigationState, at now: Date) -> NavigationInstruction {
        let meters =
            state.guide.guidance?.path.length ?? state.step?.walk.map { PathGeometry($0.plannedPath).length } ?? 0
        let length = meters >= 20 ? format.length(meters) : nil
        let place = name(of: goal)
        guard case let .stop(ride) = goal, !ride.isUnscheduled, ride.departure != nil else {
            let value = format.duration(max(60, state.remainingDuration(at: now)))
            let sentence = text(NavigationText.walk(to: place))
            return make(.walk, value: value, sentence: sentence, place: length, short: value, summary: sentence)
        }
        let time = time(of: ride, at: now)
        let sentence = text(NavigationText.walk(to: place, for: ride.lineName))
        let platform = ride.firstLeg.platform.flatMap { $0.isEmpty ? nil : $0 }
        return make(
            .walk,
            value: time.clock,
            sentence: sentence,
            place: platform.map { platform in
                text(
                    length.map { NavigationText.platformDistance(platform, $0) } ?? NavigationText.platform(platform)
                )
            } ?? length,
            detail: time.detail,
            tone: time.tone,
            short: time.clock,
            summary: sentence
        )
    }
}

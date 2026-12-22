import Foundation

/// Words for the list of all steps, and for the ride card.
nonisolated extension NavigationInstructionComposer {
    func steps(of state: NavigationState, at now: Date) -> [NavigationStepRow] {
        var rows: [NavigationStepRow] = []
        for (index, step) in state.trip.steps.enumerated() {
            let position: NavigationStepRow.State =
                index < state.stepIndex ? .done : index == state.stepIndex ? .current : .ahead
            switch step {
            case let .walk(walk):
                rows += self.rows(of: walk, at: index, position: position, in: state)
            case let .ride(ride):
                rows += self.rows(of: ride, at: index, position: position, in: state)
            case let .bike(bike):
                rows += self.rows(of: bike, at: index, position: position, in: state)
            }
        }
        rows.append(
            .init(
                id: "destination",
                symbol: .destination,
                title: destinationName(state) ?? text(NavigationText.yourDestination),
                subtitle: nil,
                time: state.arrival(at: now).map(format.clock),
                state: state.phase == .arrived ? .current : .ahead
            )
        )
        return rows
    }

    private func rows(
        of walk: NavigationWalk,
        at index: Int,
        position: NavigationStepRow.State,
        in state: NavigationState
    ) -> [NavigationStepRow] {
        let length = PathGeometry(walk.plannedPath).length
        let row = NavigationStepRow(
            id: "walk-\(index)",
            symbol: .walk,
            title: text(NavigationText.walk(to: goalName(afterStep: index, in: state))),
            subtitle: "\(format.length(length)), \(format.duration(walk.plannedDuration))",
            time: nil,
            state: position
        )
        guard position == .current else { return length < 1 && walk.plannedDuration < 1 ? [] : [row] }
        guard state.location == .good, let guidance = state.guide.guidance else { return [row] }

        // The turns of the walk under way, each measured from the one before.
        var rows: [NavigationStepRow] = []
        var last = state.guide.along
        for turn in guidance.turns where turn.distance + tuning.turnPassed > state.guide.along {
            let distance = format.length(max(0, turn.distance - last))
            rows.append(
                .init(
                    id: "turn-\(state.guide.number)-\(turn.id)",
                    symbol: .turn(turn.kind),
                    title: text(
                        turn.street.map { NavigationText.turn(turn.kind, onto: $0) } ?? NavigationText.turn(turn.kind)
                    ),
                    subtitle: text(
                        rows.isEmpty ? NavigationText.inDistance(distance) : NavigationText.afterDistance(distance)
                    ),
                    time: nil,
                    state: rows.isEmpty ? .current : .ahead
                )
            )
            last = turn.distance
        }
        return rows.isEmpty ? [row] : rows
    }

    private func goalName(afterStep index: Int, in state: NavigationState) -> String {
        for step in state.trip.steps.dropFirst(index + 1) {
            switch step {
            case let .ride(ride): return ride.boardingStop.name
            case let .bike(bike): return bike.pickup.shortName
            case .walk: continue
            }
        }
        return destinationName(state) ?? text(NavigationText.yourDestination)
    }

    private func rows(
        of ride: NavigationRide,
        at index: Int,
        position: NavigationStepRow.State,
        in state: NavigationState
    ) -> [NavigationStepRow] {
        let symbol = NavigationInstruction.Symbol.line(name: ride.lineName, mode: ride.mode)
        let isOnBoard = position == .current && state.phase == .riding
        let platform = ride.firstLeg.platform.flatMap { $0.isEmpty ? nil : $0 }
        let direction = ride.firstLeg.navigationDirection
        let place: LocalizedStringResource? =
            switch (platform, direction) {
            case let (platform?, direction?): NavigationText.platformTowards(platform, direction)
            case let (platform?, nil): NavigationText.platform(platform)
            case let (nil, direction?): NavigationText.towards(direction)
            case (nil, nil): nil
            }
        let count = ride.stopsLeft(afterPassing: isOnBoard ? state.ride.passedStop : 0)
        return [
            .init(
                id: "board-\(index)",
                symbol: symbol,
                title: text(NavigationText.board(at: ride.boardingStop.name)),
                subtitle: place.map(text),
                time: ride.isUnscheduled ? nil : ride.departure.map(format.clock),
                state: isOnBoard ? .done : position
            ),
            .init(
                id: "off-\(index)",
                symbol: symbol,
                title: text(NavigationText.getOff(at: ride.alightingStop.name)),
                subtitle: text(NavigationText.stops(count)),
                time: ride.isUnscheduled ? nil : ride.arrival.map(format.clock),
                state: isOnBoard ? .current : position == .current ? .ahead : position
            ),
        ]
    }

    private func rows(
        of bike: NavigationBike,
        at index: Int,
        position: NavigationStepRow.State,
        in state: NavigationState
    ) -> [NavigationStepRow] {
        let isRiding = position == .current && state.phase == .biking
        return [
            .init(
                id: "bike-\(index)",
                symbol: .bike,
                title: text(NavigationText.takeBike(at: bike.pickup.shortName)),
                subtitle: text(NavigationText.bikesAvailable(bike.pickup.bikesAvailable)),
                time: nil,
                state: isRiding ? .done : position
            ),
            .init(
                id: "return-\(index)",
                symbol: .bike,
                title: text(NavigationText.returnBike(at: bike.dropoff.shortName)),
                subtitle: text(NavigationText.docksFree(bike.dropoff.docksAvailable)),
                time: nil,
                state: isRiding ? .current : position == .current ? .ahead : position
            ),
        ]
    }

    // MARK: Time to spare

    enum Margin: Hashable, Sendable { case comfortable, tight, lost }

    /// "4 min to spare" before the next ride leaves.
    func margin(_ spare: TimeInterval) -> (text: String, margin: Margin) {
        let minutes = Int(spare / 60)
        if spare < -tuning.missMargin { return (text(NavigationText.leavesTooEarly), .lost) }
        if minutes < 1 { return (text(NavigationText.noTimeToSpare), .tight) }
        if minutes >= 60 {
            return (text(NavigationText.toSpare(format.duration(TimeInterval(minutes * 60)))), .comfortable)
        }
        return (text(NavigationText.minutesToSpare(minutes)), spare < tuning.tightMargin ? .tight : .comfortable)
    }
}

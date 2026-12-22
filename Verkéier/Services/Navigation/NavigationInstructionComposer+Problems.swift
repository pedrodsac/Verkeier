import Foundation

/// Words for a broken route and the way out.
nonisolated extension NavigationInstructionComposer {
    func presentation(of problem: NavigationProblem, in state: NavigationState) -> NavigationProblemPresentation {
        let isStation = problem.kind == .stationFull
        let option = problem.alternative.map { option($0, for: problem) }
        let status: LocalizedStringResource? =
            switch problem.search {
            case .searching: isStation ? NavigationText.searchingStation : NavigationText.searchingRoute
            case .nothingFound: isStation ? NavigationText.noStation : NavigationText.noRoute
            case .postponed, .found: nil
            }
        let keep: LocalizedStringResource =
            switch problem.kind {
            case .passedStop: NavigationText.notOn(problem.subjectMode)
            case .leftEarly, .otherVehicle: NavigationText.isOn(problem.subject, mode: problem.subjectMode)
            case .stationFull: NavigationText.keep(problem.place)
            case .missedConnection, .cancelled, .missedRide: NavigationText.keepRoute
            }
        return .init(
            problemID: problem.id,
            kind: problem.kind,
            title: text(title(of: problem)),
            message: message(of: problem, in: state).map(text),
            option: option,
            status: status.map(text),
            isSearching: problem.search == .searching,
            keepTitle: text(keep)
        )
    }

    private func title(of problem: NavigationProblem) -> LocalizedStringResource {
        switch problem.kind {
        case .missedConnection: NavigationText.willMiss(problem.subject, mode: problem.subjectMode)
        case .cancelled:
            NavigationText.cancelled(
                problem.subject,
                mode: problem.subjectMode,
                at: problem.subjectTime.map(format.clock) ?? ""
            )
        case .missedRide: NavigationText.hasLeft(problem.subject, mode: problem.subjectMode)
        case .passedStop: NavigationText.passed(problem.place)
        case .leftEarly: NavigationText.leftEarly
        case .otherVehicle: NavigationText.isNotOn(problem.subject, mode: problem.subjectMode)
        case .stationFull: NavigationText.isFull(problem.place)
        }
    }

    private func message(of problem: NavigationProblem, in state: NavigationState) -> LocalizedStringResource? {
        switch problem.kind {
        case .missedConnection:
            guard let reached = problem.reachedAt, let leaves = problem.subjectTime else { return nil }
            return NavigationText.reachedTooLate(
                problem.place,
                reached: format.clock(reached),
                leaves: format.clock(leaves)
            )
        case .missedRide:
            return problem.subjectTime.map { NavigationText.left(problem.place, at: format.clock($0)) }
        case .passedStop:
            return state.step?.ride.map { NavigationText.getOffNext($0.alightingStop.name) }
        case .leftEarly:
            return NavigationText.yourStop(problem.place)
        case .otherVehicle:
            return problem.search == .postponed ? NavigationText.getOffNext : nil
        case .stationFull:
            return NavigationText.noDocksLeft
        case .cancelled:
            return nil
        }
    }

    // MARK: Not on the ride

    /// The rider got off too early, or sits in another vehicle.
    func offRide(_ ride: NavigationRide, state: NavigationState, at now: Date) -> NavigationInstruction {
        guard let problem = state.problem else { return riding(ride, state: state, at: now) }
        if problem.search == .postponed {
            let sentence = text(NavigationText.isNot(problem.subject, mode: problem.subjectMode))
            return make(
                .turnBack,
                value: text(NavigationText.getOff),
                sentence: sentence,
                tone: .act,
                short: text(NavigationText.shortNow),
                summary: sentence
            )
        }
        let isRiding = state.phase == .riding
        let value =
            isRiding
            ? text(NavigationText.stops(ride.stopsLeft(afterPassing: state.ride.passedStop)))
            : time(of: ride, at: now).clock
        let sentence = text(title(of: problem))
        var instruction = make(
            .line(name: problem.subject, mode: problem.subjectMode),
            value: value,
            sentence: sentence,
            tone: .cancelled,
            short: value,
            summary: sentence
        )
        instruction.isValueStruck = true
        return instruction
    }

    // MARK: The way out

    private func option(
        _ alternative: NavigationAlternative,
        for problem: NavigationProblem
    ) -> NavigationProblemPresentation.Option {
        let arrival = format.clock(alternative.arrival)
        let minutes = Int((alternative.delay / 60).rounded())
        let change =
            minutes == 0
            ? NavigationText.sameArrival
            : minutes > 0 ? NavigationText.minutesLater(minutes) : NavigationText.minutesEarlier(-minutes)

        var lines: [NavigationProblemPresentation.Line] = []
        let title: String
        var subtitle: String?
        let sentence: LocalizedStringResource
        let take: LocalizedStringResource
        switch alternative.change {
        case let .station(station, path, _):
            lines = [.init(name: "vel’OH!", mode: .bicycle)]
            title = station.shortName
            subtitle = station.docksAvailable.map { text(NavigationText.docksFree($0)) } ?? format.length(path.length)
            sentence =
                station.docksAvailable.map { NavigationText.hasDocks(station.shortName, $0) }
                ?? NavigationText.getsYouThere(at: arrival)
            take = NavigationText.go(to: station.shortName)
        case let .route(route, _):
            let rides = NavigationTrip.steps(from: route.plan.legs).compactMap(\.ride)
            lines = rides.map { .init(name: $0.lineName, mode: $0.mode) }
            if let first = rides.first {
                let departure = first.departure.map(format.clock)
                title = departure ?? first.lineName
                subtitle = first.boardingStop.name
                let isSameLine = first.lineName == problem.subject && first.mode == problem.subjectMode
                take =
                    isSameLine && departure != nil
                    ? NavigationText.take(at: departure ?? "")
                    : NavigationText.take(first.lineName, mode: first.mode)
                sentence =
                    isSameLine
                    ? NavigationText.getsYouThere(at: arrival)
                    : NavigationText.getsYouThere(first.lineName, mode: first.mode, at: arrival)
            } else {
                let isBike = route.plan.legs.contains { $0.transportKind == .bikeShare }
                take = isBike ? NavigationText.takeBike : NavigationText.walkInstead
                title = text(take)
                subtitle = route.plan.distanceMeters.map(format.length)
                sentence = NavigationText.getsYouThere(at: arrival)
                lines = [.init(name: "", mode: isBike ? .bicycle : .walking)]
            }
        }
        return .init(
            id: alternative.id,
            lines: lines,
            title: title,
            subtitle: subtitle,
            arrival: arrival,
            change: text(change),
            isLater: minutes > 0,
            sentence: text(sentence),
            takeTitle: text(take)
        )
    }
}

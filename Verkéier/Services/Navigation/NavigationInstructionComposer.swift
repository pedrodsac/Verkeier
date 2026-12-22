import Foundation

/// Puts the current state into words.
nonisolated struct NavigationInstructionComposer: Sendable {
    var format = NavigationFormat()
    var tuning = NavigationTuning.standard

    func instruction(for state: NavigationState, at now: Date) -> NavigationInstruction {
        var instruction =
            switch state.step {
            case .walk: walking(state, at: now)
            case let .ride(ride) where state.problem?.kind.isOffRide == true: offRide(ride, state: state, at: now)
            case let .ride(ride):
                state.phase == .riding ? riding(ride, state: state, at: now) : waiting(ride, state: state, at: now)
            case let .bike(bike): biking(bike, state: state, at: now)
            case nil: arrived(state)
            }
        if let notice = notice(for: state, at: now) {
            instruction.notice = notice
            instruction.noticeText = noticeText(notice, for: state)
        }
        instruction.spoken = [
            instruction.spokenValue ?? instruction.value,
            instruction.sentence, instruction.place, instruction.detail, instruction.next?.text,
            instruction.noticeText,
        ]
        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
        return instruction
    }

    func text(_ resource: LocalizedStringResource) -> String { format.text(resource) }

    // MARK: Limits

    func isOffline(_ state: NavigationState, at now: Date) -> Bool {
        state.isLiveFailing && now.timeIntervalSince(state.liveDate ?? state.trip.startedAt) > tuning.offlineAfter
    }

    private func notice(for state: NavigationState, at now: Date) -> NavigationInstruction.Notice? {
        switch state.phase {
        case .arrived: return nil
        case .walking where state.location == .weak, .biking where state.location == .weak: return .weakLocation
        default: break
        }
        if state.location == .off { return .noLocation }
        let showsTimes = state.phase == .waiting || state.phase == .riding
        return showsTimes && isOffline(state, at: now) ? .offline : nil
    }

    private func noticeText(_ notice: NavigationInstruction.Notice, for state: NavigationState) -> String {
        switch notice {
        case .weakLocation:
            state.guide.guidance?.nextTurn(after: state.guide.along, tolerance: tuning.turnPassed)?.street == nil
                ? text(NavigationText.weakLocation) : text(NavigationText.weakLocationStreet)
        case .noLocation: text(NavigationText.noLocation)
        case .offline: text(NavigationText.offline)
        }
    }

    // MARK: Waiting

    private func waiting(_ ride: NavigationRide, state: NavigationState, at now: Date) -> NavigationInstruction {
        let line = NavigationInstruction.Symbol.line(name: ride.lineName, mode: ride.mode)
        let place = stopLine(ride)
        if ride.isUnscheduled {
            let sentence = text(NavigationText.funicular(to: ride.alightingStop.name))
            return make(
                line,
                value: text(NavigationText.boardNow),
                sentence: sentence,
                place: place,
                tone: .act,
                short: text(NavigationText.shortNow),
                summary: sentence
            )
        }
        let direction = ride.firstLeg.navigationDirection
        let board = direction.map(NavigationText.board(towards:)) ?? NavigationText.board(line: ride.lineName)
        let time = time(of: ride, at: now)
        if let change = state.platformChange, change.legID == ride.firstLeg.id {
            return make(
                line,
                value: text(NavigationText.platform(change.new)),
                sentence: text(
                    NavigationText.platformChanged(line: ride.lineName, mode: ride.mode, platform: change.new)
                ),
                place: text(NavigationText.formerPlatform(change.old, time: time.clock)),
                tone: .late,
                short: change.new,
                summary: text(
                    NavigationText.platformChanged(line: ride.lineName, mode: ride.mode, platform: change.new)
                )
            )
        }
        let summary =
            ride.firstLeg.platform.flatMap { platform in
                direction.map { text(NavigationText.platformTowards(platform, $0)) }
            } ?? text(board)
        let hasLeft = state.problem?.kind == .missedRide
        if !ride.isCancelled, !hasLeft, let departure = ride.departure,
            departure.timeIntervalSince(now) <= tuning.boardNowLead
        {
            return make(
                line,
                value: text(NavigationText.boardNow),
                sentence: text(direction.map(NavigationText.towards) ?? board),
                place: place,
                tone: .act,
                short: text(NavigationText.shortNow),
                summary: summary
            )
        }
        var instruction = make(
            line,
            value: time.clock,
            sentence: ride.isCancelled
                ? text(NavigationText.cancelled)
                : text(hasLeft ? NavigationText.hasLeft(ride.lineName, mode: ride.mode) : board),
            place: place,
            detail: hasLeft ? nil : time.detail,
            tone: hasLeft ? .cancelled : time.tone,
            short: time.clock,
            summary: summary
        )
        instruction.isValueStruck = ride.isCancelled || hasLeft
        return instruction
    }

    /// The clock time, how the ride is doing, and the same in words.
    func time(
        of ride: NavigationRide,
        at now: Date
    ) -> (clock: String, detail: String?, tone: NavigationInstruction.Tone) {
        guard let departure = ride.departure else { return ("", nil, .normal) }
        let clock = format.clock(departure)
        if ride.isCancelled { return (clock, text(NavigationText.cancelled), .cancelled) }
        if ride.hasLiveDeparture, ride.delayMinutes > 0 {
            return (clock, text(NavigationText.minutesLate(ride.delayMinutes)), .late)
        }
        let minutes = Int(departure.timeIntervalSince(now) / 60)
        return (
            clock,
            minutes >= 60
                ? text(NavigationText.leaves(in: format.duration(TimeInterval(minutes * 60))))
                : minutes > 0 ? text(NavigationText.minutesAhead(minutes)) : nil,
            ride.hasLiveDeparture ? .onTime : .normal
        )
    }

    /// "Place de Metz, Platform 1"
    func stopLine(_ ride: NavigationRide) -> String {
        guard let platform = ride.firstLeg.platform, !platform.isEmpty else { return ride.boardingStop.name }
        return text(NavigationText.platform(platform, at: ride.boardingStop.name))
    }

    // MARK: Riding

    func riding(_ ride: NavigationRide, state: NavigationState, at now: Date) -> NavigationInstruction {
        let passed = state.ride.passedStop
        let current = ride.leg(afterPassing: passed)
        let getOff = text(NavigationText.getOff(at: ride.alightingStop.name))
        let arrival = ride.arrival.map { text(NavigationText.arrives(format.clock($0))) }
        let left = ride.arrival.flatMap { DurationDisplay.minutes($0.timeIntervalSince(now), rounding: .up) }
        let detail = left.map { text(NavigationText.minutes($0)) }
        let line = NavigationInstruction.Symbol.line(name: current.navigationLineName, mode: ride.mode)

        if state.ride.isStopNear {
            return make(
                state.ride.hasStayedOn ? .turnBack : line,
                value: text(NavigationText.nextStop),
                sentence: getOff,
                place: arrival,
                detail: detail,
                tone: state.ride.hasStayedOn ? .late : .act,
                short: text(NavigationText.shortNext),
                summary: getOff
            )
        }
        if let change = ride.numberChange(after: passed), change.stopIndex == passed + 1 {
            let sentence = text(
                NavigationText.continues(
                    current.navigationLineName,
                    as: change.leg.navigationLineName,
                    mode: ride.mode
                )
            )
            return make(
                .line(name: change.leg.navigationLineName, mode: ride.mode),
                value: text(NavigationText.stayOn),
                sentence: sentence,
                place: getOff,
                detail: detail,
                short: text(NavigationText.shortStay),
                summary: sentence
            )
        }
        let stops = text(NavigationText.stops(ride.stopsLeft(afterPassing: passed)))
        return make(
            line,
            value: stops,
            sentence: getOff,
            place: arrival,
            detail: detail,
            short: stops,
            summary: getOff
        )
    }

    // MARK: Bikes

    private func biking(_ bike: NavigationBike, state: NavigationState, at now: Date) -> NavigationInstruction {
        guard state.phase == .biking else {
            let sentence = text(NavigationText.takeBike(at: bike.pickup.shortName))
            let value = bike.pickup.bikesAvailable.map { text(NavigationText.bikes($0)) } ?? "vel’OH!"
            return make(
                .bike,
                value: value,
                sentence: sentence,
                place: bike.pickup.bikesAvailable == nil ? text(NavigationText.bikesAvailable(nil)) : nil,
                tone: bike.pickup.bikesAvailable == 0 ? .late : .normal,
                short: bike.pickup.bikesAvailable.map(String.init) ?? "vel’OH!",
                summary: sentence
            )
        }
        let left = state.guide.guidance?.remainingDistance(from: state.guide.along) ?? bike.path.length
        let isKnown = state.location == .good
        let sentence = text(NavigationText.rideBike(to: bike.dropoff.shortName))
        let distance = isKnown ? format.distance(left) : nil
        var instruction = make(
            .bike,
            value: distance ?? bike.dropoff.shortName,
            sentence: distance == nil ? text(NavigationText.returnBike(at: bike.dropoff.shortName)) : sentence,
            place: text(NavigationText.docksFree(bike.dropoff.docksAvailable)),
            detail: isKnown ? format.duration(state.remainingDuration(at: now)) : nil,
            short: distance ?? "vel’OH!",
            summary: sentence
        )
        if isKnown { instruction.spokenValue = format.spokenDistance(left) }
        return instruction
    }

    // MARK: Arrived

    private func arrived(_ state: NavigationState) -> NavigationInstruction {
        let name = destinationName(state) ?? ""
        return make(
            .arrived,
            value: text(NavigationText.arrived),
            sentence: name,
            short: text(NavigationText.shortHere),
            summary: name
        )
    }

    func destinationName(_ state: NavigationState) -> String? {
        let name = state.trip.destination.name ?? state.trip.steps.last?.walk?.destination.name
        return name.flatMap { $0.isEmpty ? nil : $0 }
    }

    // MARK: Making

    func make(
        _ symbol: NavigationInstruction.Symbol,
        value: String,
        sentence: String,
        place: String? = nil,
        detail: String? = nil,
        next: NavigationInstruction.Next? = nil,
        tone: NavigationInstruction.Tone = .normal,
        short: String,
        summary: String
    ) -> NavigationInstruction {
        .init(
            symbol: symbol,
            value: value,
            sentence: sentence,
            place: place,
            detail: detail,
            next: next,
            tone: tone,
            short: short,
            summary: summary,
            spoken: ""
        )
    }
}

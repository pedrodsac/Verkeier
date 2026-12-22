#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Something the rider can see or feel during a trip, in no language, so tests
/// can say which ones a scenario must show.
nonisolated enum SimulationMoment: Hashable, Sendable {
    case phase(NavigationState.Phase)
    // Walking
    case turn(WalkTurn.Kind)
    /// Two turns in one sentence.
    case twoTurns
    case straight
    case turnAround
    case newPath
    // Waiting
    case late
    case platformChange
    case boardNow
    case funicular
    /// The next connection is close.
    case tight
    // Riding
    case nextStop
    case staysOn
    /// No position: stops are counted by the clock.
    case countsByClock
    case notice(NavigationInstruction.Notice)
    // Problems
    case problem(NavigationProblem.Kind)
    case searching
    case offer(NavigationProblem.Kind)
    case noOffer(NavigationProblem.Kind)
    /// In another vehicle. The way out is looked for afterwards.
    case getOff
    // Around the screen
    case alert(NavigationAlert.Kind)
    case tap(SimulationTap)
    case screen(SimulationScreen)
    case appClosed, appReopened

    /// Worth stopping for when the viewer jumps ahead. Turns come too often.
    var isMajor: Bool {
        switch self {
        case .turn, .twoTurns, .straight, .searching, .alert, .screen: false
        default: true
        }
    }
}

nonisolated extension SimulationMoment {
    /// What the screen shows now, and which alerts have been given so far.
    static func moments(in state: NavigationState, at now: Date) -> Set<SimulationMoment> {
        var moments: Set<SimulationMoment> = [.phase(state.phase)]
        let instruction = NavigationInstructionComposer().instruction(for: state, at: now)
        if let notice = instruction.notice { moments.insert(.notice(notice)) }
        switch state.phase {
        case .walking: moments.formUnion(walking(state, showing: instruction))
        case .waiting: moments.formUnion(waiting(state, showing: instruction))
        case .riding: moments.formUnion(riding(state))
        case .takingBike, .biking, .arrived: break
        }
        if state.phase != .arrived, let spare = state.spareTime(at: now), spare >= 0,
            spare < NavigationTuning.standard.tightMargin, state.phase == .riding
        {
            moments.insert(.tight)
        }
        if let problem = state.problem {
            moments.insert(.problem(problem.kind))
            switch problem.search {
            case .postponed: moments.insert(.getOff)
            case .searching: moments.insert(.searching)
            case .nothingFound: moments.insert(.noOffer(problem.kind))
            case .found: moments.insert(.offer(problem.kind))
            }
        }
        return moments
    }

    private static func walking(
        _ state: NavigationState,
        showing instruction: NavigationInstruction
    ) -> Set<SimulationMoment> {
        var moments: Set<SimulationMoment> = []
        switch instruction.symbol {
        case .turnBack: moments.insert(.turnAround)
        case .straight: moments.insert(.straight)
        case let .turn(kind):
            moments.insert(.turn(kind))
            let tuning = NavigationTuning.standard
            if let guidance = state.guide.guidance,
                let turn = guidance.nextTurn(after: state.guide.along, tolerance: tuning.turnPassed),
                guidance.joinedTurn(after: turn, within: tuning.joinedTurnDistance) != nil
            {
                moments.insert(.twoTurns)
            }
        case .walk, .destination, .arrived, .bike, .line: break
        }
        if state.newPathUntil != nil { moments.insert(.newPath) }
        return moments
    }

    private static func waiting(
        _ state: NavigationState,
        showing instruction: NavigationInstruction
    ) -> Set<SimulationMoment> {
        guard let ride = state.step?.ride, state.problem?.kind.isOffRide != true else { return [] }
        if ride.isUnscheduled { return [.funicular] }
        if state.platformChange != nil { return [.platformChange] }
        if instruction.tone == .act { return [.boardNow] }
        return ride.hasLiveDeparture && ride.delayMinutes > 0 ? [.late] : []
    }

    private static func riding(_ state: NavigationState) -> Set<SimulationMoment> {
        guard let ride = state.step?.ride, state.problem?.kind.isOffRide != true else { return [] }
        if state.ride.isStopNear { return [.nextStop] }
        var moments: Set<SimulationMoment> = []
        if ride.numberChange(after: state.ride.passedStop)?.stopIndex == state.ride.passedStop + 1 {
            moments.insert(.staysOn)
        }
        if state.ride.along == nil, state.ride.passedStop > 0 { moments.insert(.countsByClock) }
        return moments
    }

    /// The engine names every alert after what it is about.
    static func alert(id: String) -> SimulationMoment {
        switch id.prefix(while: { $0 != "-" }) {
        case "turn": .alert(.turns)
        case "board", "platform": .alert(.boarding)
        case "off": .alert(.yourStop)
        default: .alert(.problems)
        }
    }
}
#endif

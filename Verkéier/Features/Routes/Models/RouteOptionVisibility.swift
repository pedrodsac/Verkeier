import Foundation
import MobiliteitKit

/// Applies route comparisons to presentation without discarding the
/// underlying results needed by paging and subsequent timing refinements.
nonisolated enum RouteOptionVisibility {
    /// Publish every useful choice; paging state is maintained independently.
    static func presentedOptions(
        primary: [RouteOption],
        supplemental: [RouteOption],
        at now: Date
    ) -> (primary: [RouteOption], supplemental: [RouteOption]) {
        visibleOptions(primary: primary, supplemental: supplemental, at: now)
    }

    static func visibleOptions(
        primary: [RouteOption],
        supplemental: [RouteOption],
        at now: Date
    ) -> (primary: [RouteOption], supplemental: [RouteOption]) {
        // Compare bikes first: a ride can remove the walk they are compared with.
        let supplemental = bikesQuickerThanWalking(primary: primary, supplemental: supplemental, at: now)
        let all = primary + supplemental
        let candidates = all.filter { $0.status(at: now).isSelectable }
        let dominatedIDs = Set(
            all.filter { option in
                candidates.contains { other in
                    // Bike share is a separate mode choice, even when transit is faster.
                    guard other.usesBikeShare == option.usesBikeShare,
                        other.id != option.id,
                        let departure = option.departureTime, let arrival = option.arrivalTime,
                        let otherDeparture = other.departureTime, let otherArrival = other.arrivalTime
                    else { return false }
                    guard !other.hasTightTransfer || option.hasTightTransfer else { return false }
                    return otherDeparture >= departure && otherArrival <= arrival
                        && (otherDeparture > departure || otherArrival < arrival)
                }
            }.map(\.id)
        )
        return walkingVisibleOptions(
            primary: primary.filter { !dominatedIDs.contains($0.id) },
            supplemental: supplemental.filter { !dominatedIDs.contains($0.id) },
            at: now
        )
    }

    /// Hides bike share that is no quicker than walking the whole way, whether
    /// or not the walk itself ends up listed. A quicker bike never hides the
    /// walk, because not everyone can or wants to cycle.
    private static func bikesQuickerThanWalking(
        primary: [RouteOption],
        supplemental: [RouteOption],
        at now: Date
    ) -> [RouteOption] {
        let options = (primary + supplemental).filter { $0.status(at: now).isSelectable }
        guard let walk = quickestWalk(in: options) else { return supplemental }
        return supplemental.filter { !$0.isVelohOnly || isQuicker($0, than: walk) }
    }

    /// Decides whether to show walking the whole way next to public transport:
    ///
    /// 1. No ride is quicker than walking: show the walk instead of the rides.
    /// 2. A ride is quicker, but walking still gets there before every ride,
    ///    for example because the next bus is a long wait away: show both.
    /// 3. Otherwise, hide the walk.
    private static func walkingVisibleOptions(
        primary: [RouteOption],
        supplemental: [RouteOption],
        at now: Date
    ) -> (primary: [RouteOption], supplemental: [RouteOption]) {
        let all = (primary + supplemental).filter { $0.status(at: now).isSelectable }
        let rides = all.filter { !$0.transitLegs.isEmpty }
        guard !rides.isEmpty else { return (primary, supplemental) }

        if let walk = quickestWalk(in: all), rides.allSatisfy({ !isQuicker($0, than: walk) }) {
            return ([walk], supplemental.filter(\.isVelohOnly))
        }

        let visibleWalkIDs = Set(
            all.filter { $0.isWalkingOnly && beatsEveryRide($0, rides: rides) }.map(\.id)
        )
        return (
            primary.filter { !$0.isWalkingOnly || visibleWalkIDs.contains($0.id) },
            supplemental.filter { !$0.isWalkingOnly || visibleWalkIDs.contains($0.id) }
        )
    }

    private static func quickestWalk(in options: [RouteOption]) -> RouteOption? {
        options.filter(\.isWalkingOnly)
            .min { (duration($0) ?? .infinity) < (duration($1) ?? .infinity) }
    }

    /// Compares durations only, because a walk can start at any time. An
    /// arrive-by walk ends at the deadline, so a slower ride may arrive first.
    /// An option without known times counts as quicker, so it is never hidden.
    private static func isQuicker(_ option: RouteOption, than walk: RouteOption) -> Bool {
        guard let optionDuration = duration(option), let walkDuration = duration(walk) else { return true }
        return optionDuration < walkDuration
    }

    /// Whether the walk arrives before every ride or, for an arrive-by search,
    /// leaves after every ride and still arrives in time.
    private static func beatsEveryRide(_ walk: RouteOption, rides: [RouteOption]) -> Bool {
        guard let departure = walk.departureTime, let arrival = walk.arrivalTime else { return false }
        let arrivesFirst = rides.allSatisfy { ride in ride.arrivalTime.map { arrival < $0 } ?? false }
        let leavesLast = rides.allSatisfy { ride in ride.departureTime.map { departure > $0 } ?? false }
        return arrivesFirst || leavesLast
    }

    private static func duration(_ option: RouteOption) -> TimeInterval? {
        guard let departure = option.departureTime, let arrival = option.arrivalTime else { return nil }
        return arrival.timeIntervalSince(departure)
    }
}

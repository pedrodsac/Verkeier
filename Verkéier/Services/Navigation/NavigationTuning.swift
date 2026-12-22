import Foundation

/// Every number navigation decides with. They are starting points, to be
/// corrected with recorded trips (see `docs/navigation/FIELD_TEST.md`).
/// Distances are metres, times are seconds and speeds are metres per second.
nonisolated struct NavigationTuning: Hashable, Sendable {
    static let standard = NavigationTuning()

    // Location
    /// How long the first position may take before the clock decides.
    var searchTime: TimeInterval = 20

    // Walking
    var pathTolerance = 30.0
    var pathBacktrack = 20.0
    var offPathDistance = 40.0
    var offPathFixes = 3
    var offPathTime: TimeInterval = 8
    var newPathNotice: TimeInterval = 8
    var wrongWayAngle = 120.0
    var wrongWayFixes = 3
    /// Keeps a loop or a parallel street from pulling the rider ahead.
    var pathJumpPenalty = 0.15
    var stopRadius = 35.0
    var stopPathLeft = 25.0
    var weakAccuracy = 65.0
    var walkSilence: TimeInterval = 15
    var joinedTurnDistance = 35.0
    var turnPassed = 5.0
    var turnAlertDistance = 25.0
    /// Beyond this, "Continue" is more useful than a turn that is far away.
    var straightDistance = 250.0

    // Boarding
    var boardNowLead: TimeInterval = 60
    var boardedDistance = 120.0
    var lineTolerance = 60.0
    var boardedSpeed = 15 / 3.6
    var boardedFixes = 2
    /// A vehicle in traffic never gets fast. This far along its line, a rider who
    /// got there quicker than anyone walks is on board too.
    var slowBoardedDistance = 300.0
    var slowBoardedSpeed = 8.5 / 3.6
    var boardingWindow: TimeInterval = 90
    var missedAfterReport: TimeInterval = 120
    var missedWithoutReport: TimeInterval = 300
    var assumedBoarding: TimeInterval = 30

    // Riding
    var stopPassed = 30.0
    var rideWeakAccuracy = 100.0
    var rideSilence: TimeInterval = 90
    /// A vehicle that stands still sends no new positions.
    var standingSilence: TimeInterval = 5 * 60
    var lineBacktrack = 150.0
    var lineJumpPenalty = 0.02
    var clockMargin: TimeInterval = 20
    var getOffDistance = 1_200.0
    var getOffTime: TimeInterval = 90
    /// Close enough to announce the stop even if live times say it is minutes away.
    var getOffCertainDistance = 500.0
    var offVehicleRadius = 80.0
    var offVehicleCloseRadius = 40.0
    var offVehicleSpeed = 7 / 3.6
    var offVehicleTime: TimeInterval = 10
    var offLineDistance = 40.0
    var assumedArrival: TimeInterval = 60
    var passedStopDistance = 150.0
    /// How long after getting off a fast move along the line still means "stayed on".
    var stayedOnWindow: TimeInterval = 180

    // Not on the ride
    /// Farther from the line than a detour through the next street.
    var otherVehicleDistance = 200.0
    var otherVehicleTime: TimeInterval = 15
    var leftEarlyDistance = 100.0
    var leftEarlyTime: TimeInterval = 60
    /// Slower than this, the vehicle is in a traffic jam.
    var leftEarlyPace = 0.5

    // Bikes
    var bikeTakenDistance = 100.0
    var bikeTakenSpeed = 9 / 3.6
    var bikeReturnRadius = 40.0
    var bikeReturnTime: TimeInterval = 20
    var bikeStillSpeed = 1.0

    // End
    var arrivedRadius = 30.0
    var arrivedPathLeft = 20.0
    var arrivedScreenTime: TimeInterval = 5 * 60
    var abandonedAfter: TimeInterval = 60 * 60

    // Problems
    var missMargin: TimeInterval = 60
    /// Longer than one live refresh, so a single odd time does not count.
    var missTime: TimeInterval = 45
    var tightMargin: TimeInterval = 120
    var problemReturns: TimeInterval = 3 * 60
    var platformNotice: TimeInterval = 60
    var offlineAfter: TimeInterval = 90
}

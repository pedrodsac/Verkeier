import Foundation
import Observation

/// Holds the background-task assertion while the optimisation runs. The expiry
/// handler only releases the assertion: the run is never cancelled, so iOS may
/// suspend it and it resumes in the foreground.
@MainActor
protocol BackgroundActivityAsserting {
    func begin()
    func end()
}

nonisolated struct NoBackgroundActivity: BackgroundActivityAsserting {
    func begin() {}
    func end() {}
}

/// Decides what the root screen shows while the timetable is downloaded on first
/// launch and while stored transfer walks are prepared.
@Observable @MainActor
final class RootModel {
    enum Phase: Equatable {
        case idle
        /// No usable timetable is installed yet; the app can't show stops or plan journeys until it is.
        case downloadingTimetable(GTFSRefreshProgress)
        /// The timetable download failed; waits for the rider to retry or continue without it.
        case timetableFailed
        /// The very first optimisation, before a timetable exists. The map stays usable.
        case waitingForTimetable
        case optimising(RoutingOptimisationProgress)
        case failed
    }

    enum Presentation: Equatable {
        /// Matches the launch screen, so a run that is over almost at once never flashes.
        case placeholder
        case map
        case timetableDownload(GTFSRefreshProgress)
        case timetableFailure
        case optimisation(RoutingOptimisationProgress)
        case failure
    }

    private(set) var phase: Phase
    private(set) var delayElapsed = false
    private(set) var onboardingDismissed: Bool
    /// True when the run was already needed at launch, rather than after the first timetable install.
    let isLaunchRun: Bool
    /// True when launch found no usable timetable, so it must be downloaded before the app is useful.
    let needsTimetable: Bool

    private let initialRequirement: RoutingOptimisationRequirement
    private let presentationDelay: Duration
    private let background: any BackgroundActivityAsserting
    private let handoffStore: TransitIntentHandoffStore
    private var didStart = false
    private var delayTask: Task<Void, Never>?
    @ObservationIgnored private var timetableChoice: CheckedContinuation<TimetableChoice, Never>?

    private enum TimetableChoice { case retry, continueWithout }

    init(
        initialRequirement: RoutingOptimisationRequirement,
        needsTimetable: Bool = false,
        onboardingCompleted: Bool,
        presentationDelay: Duration = .milliseconds(400),
        background: any BackgroundActivityAsserting = NoBackgroundActivity(),
        handoffStore: TransitIntentHandoffStore = .shared
    ) {
        self.initialRequirement = initialRequirement
        self.onboardingDismissed = onboardingCompleted
        self.presentationDelay = presentationDelay
        self.background = background
        self.handoffStore = handoffStore
        self.needsTimetable = needsTimetable
        isLaunchRun = initialRequirement.needsWork
        switch initialRequirement {
        case _ where needsTimetable: phase = .downloadingTimetable(.checking)
        case .notNeeded: phase = .idle
        case .waitingForTimetable: phase = .waitingForTimetable
        case .needsFull, .needsIncremental: phase = .optimising(.start)
        }
        if isLaunchRun { startDelay() }
    }

    // MARK: Presentation

    func presentation() -> Presentation {
        switch phase {
        case .idle, .waitingForTimetable:
            return .map
        case .downloadingTimetable(let progress):
            return onboardingDismissed ? .timetableDownload(progress) : .map
        case .timetableFailed:
            return onboardingDismissed ? .timetableFailure : .map
        case .optimising(let progress):
            // Never interrupt onboarding. A run that finishes meanwhile is never seen.
            guard onboardingDismissed else { return .map }
            return delayElapsed || !isLaunchRun ? .optimisation(progress) : .placeholder
        case .failed:
            return onboardingDismissed ? .failure : .map
        }
    }

    /// Sent when the onboarding cover has finished dismissing, never earlier,
    /// so the map is not torn down in the middle of its own dismissal.
    func onboardingDidFinish() { onboardingDismissed = true }

    func dismissFailure() { phase = .idle }

    func retryTimetableDownload() { resolveTimetableChoice(.retry) }

    /// Lets the rider into the app without a timetable. Live departures may still work.
    func continueWithoutTimetable() { resolveTimetableChoice(.continueWithout) }

    // MARK: Run

    func run(using service: any RoutingOptimisationService, timetable: any GTFSService) async {
        guard !didStart else { return }
        didStart = true
        if needsTimetable {
            let installed = await installTimetable(using: timetable)
            guard !Task.isCancelled else { return }
            // Without a timetable the first optimisation keeps waiting behind the map, as before.
            if !installed { phase = initialRequirement == .waitingForTimetable ? .waitingForTimetable : .idle }
        }
        switch initialRequirement {
        case .notNeeded:
            phase = .idle
        case .needsFull, .needsIncremental:
            await optimise(using: service)
        case .waitingForTimetable:
            phase = .waitingForTimetable
            await service.waitForTimetable()
            guard !Task.isCancelled else { return }
            await optimise(using: service)
        }
    }

    /// Downloads the timetable, asking the rider what to do after each failure.
    /// Returns false when they continue without one.
    private func installTimetable(using timetable: any GTFSService) async -> Bool {
        while !Task.isCancelled {
            phase = .downloadingTimetable(.checking)
            // Joins a refresh another surface has already started.
            let status = await timetable.refreshIfNeeded(force: false) { [weak self] progress in
                Task { @MainActor [weak self] in self?.applyTimetable(progress) }
            }
            if status.isReady { return true }
            guard !Task.isCancelled else { return false }
            phase = .timetableFailed
            guard await nextTimetableChoice() == .retry else { return false }
        }
        return false
    }

    private func applyTimetable(_ progress: GTFSRefreshProgress) {
        // Callbacks hop threads; a late one must never step backwards.
        guard case .downloadingTimetable(let current) = phase, Self.order(progress) >= Self.order(current) else {
            return
        }
        phase = .downloadingTimetable(progress)
    }

    private static func order(_ progress: GTFSRefreshProgress) -> Double {
        switch progress {
        case .checking: 0
        case .downloading(let fraction): 1 + (fraction ?? 0)
        case .installing: 3
        }
    }

    private func nextTimetableChoice() async -> TimetableChoice {
        await withTaskCancellationHandler {
            await withCheckedContinuation { timetableChoice = $0 }
        } onCancel: {
            Task { @MainActor [weak self] in self?.resolveTimetableChoice(.continueWithout) }
        }
    }

    private func resolveTimetableChoice(_ choice: TimetableChoice) {
        guard let continuation = timetableChoice else { return }
        timetableChoice = nil
        continuation.resume(returning: choice)
    }

    private func optimise(using service: any RoutingOptimisationService) async {
        phase = .optimising(.start)
        startDelay()
        background.begin()
        defer { background.end() }
        do {
            try await service.optimise { [weak self] progress in
                Task { @MainActor [weak self] in self?.apply(progress) }
            }
            phase = .idle
        } catch is CancellationError {
            // Retried on the next launch.
            phase = .idle
        } catch {
            phase = .failed
        }
    }

    private func apply(_ progress: RoutingOptimisationProgress) {
        // Progress callbacks hop threads; a late one must never move the bar backwards.
        guard case .optimising(let current) = phase, progress.fraction >= current.fraction else { return }
        phase = .optimising(progress)
    }

    private func startDelay() {
        delayTask?.cancel()
        delayElapsed = false
        let delay = presentationDelay
        delayTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.delayElapsed = true
        }
    }

    // MARK: Links that arrive while the map is not mounted

    /// Stores the link as an intent handoff, which the map replays when it appears.
    func forward(_ url: URL) {
        guard let handoff = TransitIntentHandoff(url: url) else { return }
        TransitIntentHandoff.save(handoff, store: handoffStore)
    }

    func forwardSpotlight(_ activity: NSUserActivity) {
        guard let handoff = TransitIntentHandoff(spotlightActivity: activity) else { return }
        TransitIntentHandoff.save(handoff, store: handoffStore)
    }

    func forwardStop(_ activity: NSUserActivity) {
        guard let handoff = StopUserActivity.handoff(from: activity) else { return }
        TransitIntentHandoff.save(handoff, store: handoffStore)
    }
}

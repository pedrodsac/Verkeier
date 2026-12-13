import Foundation
import Observation

/// One stop's live departures, kept current while its screen is shown.
@MainActor @Observable
final class StopBoardModel {
    enum State: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    /// How often the board refreshes while it is on screen.
    static let refreshInterval: Duration = .seconds(30)
    /// Rows shown at most: a wrist needs the next half hour or so, not the day.
    static let maximumRows = 12

    let stop: WatchStop
    private(set) var state: State = .loading
    private(set) var board: SharedDepartureBoard?

    init(stop: WatchStop, board: SharedDepartureBoard? = nil) {
        self.stop = stop
        self.board = board
        if board != nil { state = .loaded }
    }

    /// The departures still to come at `now`.
    func departures(at now: Date) -> [SharedWidgetDeparture] {
        let upcoming = (board?.departures ?? []).filter { departure in
            guard let date = departure.displayDepartureDate else { return false }
            return SharedDepartureTiming.isVisible(date, at: now)
        }
        return Array(upcoming.prefix(Self.maximumRows))
    }

    func refresh(using service: any WatchDepartureService) async {
        do {
            board = try await service.departures(for: stop)
            state = .loaded
        } catch is CancellationError {
            return
        } catch {
            // Keep the last board on screen and try again on the next refresh.
            if board == nil {
                state = .failed((error as? LocalizedError)?.errorDescription ?? "Departures could not be loaded.")
            }
        }
    }

    /// Refreshes now and then on an interval, until the task is cancelled.
    func keepCurrent(using service: any WatchDepartureService) async {
        while !Task.isCancelled {
            await refresh(using: service)
            do { try await Task.sleep(for: Self.refreshInterval) } catch { return }
        }
    }
}

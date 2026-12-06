import Foundation
import OSLog

nonisolated let routeRealtimeLog = Logger(subsystem: "dev.pedrocordeiro.Verkeier", category: "route-realtime")

extension RoutePlannerModel {
    var routeRealtimeRequest: RouteRealtimeRequest? {
        guard !isCalculatingRoute, !isLoadingEarlierRoutes, !isLoadingLaterRoutes,
            let origin = routeRequestOrigin,
            let destination = routeDestination?.location,
            let option = selectedRouteOption, !option.transitLegs.isEmpty
        else { return nil }
        return .init(
            optionID: option.id,
            generation: routeCalculationGeneration,
            origin: origin,
            destination: destination
        )
    }

    /// When the route detail's times were last confirmed, by a search or a refresh.
    var routeTimesUpdatedAt: Date? {
        [routeRealtimeUpdatedAt, routeLastCalculatedAt].compactMap(\.self).max()
    }

    /// A single user-requested refresh of the journey shown in route detail.
    ///
    /// The search session first re-checks the journey, which can also find it
    /// cancelled. Each run of the journey is then read again directly, so the
    /// times stay current even when the session had nothing newer or was
    /// replaced by a later search.
    func refreshSelectedRouteRealtime(
        using service: any RouteService,
        runRefresher: any ActiveRouteRealtimeService = UnavailableActiveRouteRealtimeService()
    ) async {
        guard let request = routeRealtimeRequest else {
            routeRealtimeLog.debug(
                "Skipped detail refresh: calculating=\(self.isCalculatingRoute) paging=\(self.isLoadingEarlierRoutes || self.isLoadingLaterRoutes)"
            )
            return
        }
        routeStatusMessage = nil
        var outcome = RouteRealtimeRefreshOutcome.unavailable
        if let refresher = service as? any RouteRealtimeRefreshing {
            outcome = await refreshRouteRealtime(using: refresher, request: request)
        }
        guard routeRealtimeRequest == request, runRefresher.isAvailable else {
            if outcome == .failed, routeRealtimeRequest == request {
                routeStatusMessage = Self.realtimeRefreshFailureMessage
            }
            return
        }
        let runOutcome = await refreshRunsOfSelectedRoute(using: runRefresher, request: request)
        if outcome != .updated, runOutcome == .failed, routeRealtimeRequest == request {
            routeStatusMessage = Self.realtimeRefreshFailureMessage
        }
    }

    /// Re-checks the selected journey with the search session.
    @discardableResult
    func refreshRouteRealtime(
        using service: any RouteRealtimeRefreshing,
        request: RouteRealtimeRequest
    ) async -> RouteRealtimeRefreshOutcome {
        do {
            guard
                let calculation = try await service.refreshRouteRealtime(
                    optionID: request.optionID,
                    from: request.origin,
                    to: request.destination,
                    refreshPolicy: .forceRefresh
                )
            else {
                routeRealtimeLog.debug("Session had no journey to refresh for \(request.optionID, privacy: .public)")
                return .unavailable
            }
            guard !Task.isCancelled, routeRealtimeRequest == request else { return .superseded }
            let invalidated = calculation.invalidatedOptionIDs.contains(request.optionID)
            let updated = calculation.allOptions.first { $0.id == request.optionID }
            guard invalidated || updated != nil else { return .unavailable }
            routeRealtimeLog.debug(
                "Session refresh: invalidated=\(invalidated) changed=\(self.selectedRouteOption != updated)"
            )
            replaceRouteOption(request.optionID, with: invalidated ? nil : updated)
            if invalidated {
                invalidatedRouteOptionIDs.insert(request.optionID)
                applyRouteOptions(preferredID: nil, announceFallback: true)
            }
            routeRealtimeUpdatedAt = now()
            return .updated
        } catch is CancellationError {
            // A newer calculation or selection owns the displayed route now.
            return .superseded
        } catch {
            guard routeRealtimeRequest == request else { return .superseded }
            routeStatusMessage = Self.realtimeRefreshFailureMessage
            return .failed
        }
    }

    /// Reads every upcoming run of the selected journey and applies its times.
    @discardableResult
    func refreshRunsOfSelectedRoute(
        using refresher: any ActiveRouteRealtimeService,
        request: RouteRealtimeRequest
    ) async -> RouteRealtimeRefreshOutcome {
        guard let option = selectedRouteOption, option.id == request.optionID else { return .superseded }
        do {
            let refreshed = try await refresher.refreshedOption(option)
            guard !Task.isCancelled, routeRealtimeRequest == request else { return .superseded }
            routeRealtimeLog.debug(
                "Run refresh: changed=\(refreshed.plan.legs != option.plan.legs) departures=\(refreshed.transitLegs.map { $0.departureTime?.formatted(date: .omitted, time: .standard) ?? "-" }, privacy: .public)"
            )
            replaceRouteOption(request.optionID, with: refreshed)
            routeRealtimeUpdatedAt = now()
            routeStatusMessage = nil
            return .updated
        } catch is CancellationError {
            return .superseded
        } catch {
            routeRealtimeLog.debug("Run refresh failed: \(String(describing: error), privacy: .public)")
            return routeRealtimeRequest == request ? .failed : .superseded
        }
    }

    /// Merges one refreshed journey. Paging, ranking and other alternatives
    /// belong to the last route search and must not change on a detail refresh.
    private func replaceRouteOption(_ id: String, with updated: RouteOption?) {
        func replacing(in options: [RouteOption]) -> [RouteOption] {
            options.compactMap { $0.id == id ? updated : $0 }
        }
        unfilteredRouteOptions = replacing(in: unfilteredRouteOptions)
        unfilteredSupplementalRouteOptions = replacing(in: unfilteredSupplementalRouteOptions)
        routeOptions = replacing(in: routeOptions)
        supplementalRouteOptions = replacing(in: supplementalRouteOptions)
        routePagingBaseline = routePagingBaseline?.replacing(id, with: updated)
    }

    static let realtimeRefreshFailureMessage =
        "Live data could not be refreshed. Showing the last available information."
}

nonisolated enum RouteRealtimeRefreshOutcome: Equatable, Sendable {
    case updated
    /// No live source covered the journey.
    case unavailable
    case failed
    /// A newer search, selection or refresh owns the route now.
    case superseded
}

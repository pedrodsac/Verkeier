import MapKit
import SwiftUI

/// Keeps map-only Observation reads out of the screen's presentation boundary.
/// Search text, departure refreshes, and sheet detents do not alter map content.
struct StopsMap: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(MapModel.self) private var map
    @Environment(StopDetailModel.self) private var stopDetail
    @Environment(LineDetailModel.self) private var lineDetail
    @Environment(TripDetailModel.self) private var tripDetail
    @Environment(RoutePlannerModel.self) private var routePlanner
    @Environment(AlertsModel.self) private var alerts
    @Environment(FavouritesModel.self) private var favourites
    @Environment(NavigationModel.self) private var navigation
    @Environment(SheetRouter.self) private var router
    @Environment(\.gtfsService) private var gtfsService

    var body: some View {
        StopsMapView(
            state: StopsMapState(
                region: map.cameraRegion,
                cameraUpdateToken: map.cameraUpdateToken,
                liveStops: mapLiveStops,
                gtfsStops: mapGTFSStops,
                selectedStopId: stopDetail.selectedStop?.id,
                favouriteStopIds: favourites.favouriteStopIDs,
                alertStopIds: Set(alerts.alerts.flatMap(\.affectedStopIds)),
                bikeShareStations: mapBikeShareStations,
                routeOverlay: mapRouteOverlay,
                hideMapPins: shouldHideMapPins,
                networkLines: map.networkLines,
                networkLineModes: preferences.networkLineModes,
                navigation: navigationMap,
                navigationInsets: navigationInsets
            ),
            selectStop: { router.show([.stopDetail($0)]) },
            selectStopGroup: { router.openStopGroup($0, bikeShareStations: $1) },
            regionDidChange: { map.regionDidChange($0, using: gtfsService) },
            riderDidMoveMap: { navigation.camera = .free }
        )
        .ignoresSafeArea()
        .accessibilityLabel("Luxembourg transit map")
    }

    var selectedBikeShareStations: [BikeShareStation] {
        guard let option = routePlanner.selectedRouteOption else { return [] }
        var seen = Set<String>()
        return option.plan.legs.compactMap { $0.bikeShareDetails }
            .flatMap { [$0.pickupStation, $0.returnStation] }
            .filter { seen.insert($0.id).inserted }
    }

    var mapBikeShareStations: [BikeShareStation] {
        guard preferences.showBikeShareStations, !shouldHideMapPins else { return [] }

        var stations = map.bikeShareStations
        var indexByID = Dictionary(uniqueKeysWithValues: stations.enumerated().map { ($1.id, $0) })

        for station in selectedBikeShareStations {
            if let index = indexByID[station.id] {
                stations[index] = station
            } else {
                indexByID[station.id] = stations.endIndex
                stations.append(station)
            }
        }

        return stations
    }

    var mapLiveStops: [Stop] {
        guard !shouldHideMapPins else { return [] }
        return map.nearbyStops
            .filter(shouldShowMapStop)
            .deduplicatedByExactName()
    }

    var mapGTFSStops: [Stop] {
        guard !shouldHideMapPins else { return [] }
        let liveStopNames = Set(mapLiveStops.map(\.name))
        return map.gtfsOnlyMapStops
            .filter(shouldShowMapStop)
            .filter { !liveStopNames.contains($0.name) }
            .deduplicatedByExactName()
    }

    private func shouldShowMapStop(_ stop: Stop) -> Bool {
        let hasConfigurableMode = stop.modes.contains {
            $0 == .bus || $0 == .tram || $0 == .train
        }
        guard hasConfigurableMode else { return true }

        return (stop.modes.contains(.bus) && preferences.showBusStops)
            || (stop.modes.contains(.tram) && preferences.showTramStops)
            || (stop.modes.contains(.train) && preferences.showTrainStations)
    }

    var shouldHideMapPins: Bool {
        navigation.isOnScreen || isShowingRouteDetail || mapRouteOverlay != nil
    }

    /// The trip under way. In the bar it stays on the map until the rider opens
    /// another route or line.
    private var navigationMap: NavigationMapState? {
        navigation.isOnScreen || openedRouteOverlay == nil ? navigation.map : nil
    }

    private var navigationInsets: UIEdgeInsets {
        guard navigation.isOnScreen else { return .zero }
        let insets = navigation.visibleInsets
        return .init(top: insets.top, left: insets.leading, bottom: insets.bottom, right: 0)
    }

    var mapRouteOverlay: RouteMapOverlay? {
        navigation.isOnScreen ? navigation.map?.rest : openedRouteOverlay
    }

    private var openedRouteOverlay: RouteMapOverlay? {
        switch router.activePath.last {
        case .routeTimeline:
            return routePlanner.routeMapOverlay
        case let .tripDetail(selection):
            return tripDetail.snapshot?.instance == selection.instance ? tripDetail.snapshot?.mapOverlay : nil
        case .lineDetail:
            return lineDetail.selectedLineDetail?.mapOverlay
        default:
            return nil
        }
    }

    private var isShowingRouteDetail: Bool {
        if case .routeTimeline = router.activePath.last { return true }
        return false
    }
}

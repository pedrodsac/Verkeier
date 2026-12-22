import MapKit

/// The data the map renders from, bundled so the call site passes one value
/// instead of eight positional arguments.
struct StopsMapState: Equatable {
    let region: MKCoordinateRegion
    let cameraUpdateToken: Int
    let liveStops: [Stop]
    let gtfsStops: [Stop]
    let selectedStopId: String?
    let favouriteStopIds: Set<String>
    let alertStopIds: Set<String>
    let bikeShareStations: [BikeShareStation]
    let routeOverlay: RouteMapOverlay?
    let hideMapPins: Bool
    /// Train and tram lines drawn under everything else, filtered by `networkLineModes`.
    var networkLines = TransitNetworkLines.empty
    var networkLineModes: Set<TransportMode> = []
    /// The trip under way, with its own camera.
    var navigation: NavigationMapState?
    var navigationInsets = UIEdgeInsets.zero

    /// The token owns camera commands. Reading a viewport must not recenter it.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.cameraUpdateToken == rhs.cameraUpdateToken
            && lhs.liveStops == rhs.liveStops
            && lhs.gtfsStops == rhs.gtfsStops
            && lhs.selectedStopId == rhs.selectedStopId
            && lhs.favouriteStopIds == rhs.favouriteStopIds
            && lhs.alertStopIds == rhs.alertStopIds
            && lhs.bikeShareStations == rhs.bikeShareStations
            && lhs.routeOverlay == rhs.routeOverlay
            && lhs.hideMapPins == rhs.hideMapPins
            && lhs.networkLines == rhs.networkLines
            && lhs.networkLineModes == rhs.networkLineModes
            && lhs.navigation == rhs.navigation
            && lhs.navigationInsets == rhs.navigationInsets
    }
}

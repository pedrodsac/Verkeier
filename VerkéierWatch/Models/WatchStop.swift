import Foundation

/// A stop the watch can show departures for: a favourite from iPhone or a
/// stop near the wrist.
nonisolated struct WatchStop: Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let locality: String?
    /// The ATP station the departure board is requested with. Stops without
    /// one cannot show live departures.
    let liveStationID: String?
    let isTramStop: Bool
    /// Metres from the wrist, for nearby stops.
    var distanceMeters: Int? = nil

    /// The name without a locality the row already shows separately. Nearby
    /// stops are in the rider's own town, so their row shows it beside the
    /// distance instead.
    var displayName: String {
        name.stationDisplayName(hidingLocality: isTramStop || distanceMeters != nil)
    }

    /// The town the stop is in: the given locality, or the part of the feed
    /// name before its comma.
    var localityName: String? {
        if let locality, !locality.isEmpty { return locality }
        guard let comma = name.firstIndex(of: ",") else { return nil }
        let prefix = name[..<comma].trimmingCharacters(in: .whitespaces)
        return prefix.isEmpty ? nil : prefix
    }

    init(
        id: String,
        name: String,
        locality: String?,
        liveStationID: String?,
        isTramStop: Bool,
        distanceMeters: Int? = nil
    ) {
        self.id = id
        self.name = name.stationDisplayName
        self.locality = locality
        self.liveStationID = liveStationID
        self.isTramStop = isTramStop
        self.distanceMeters = distanceMeters
    }

    init(favourite: SharedFavouriteStop) {
        self.init(
            id: favourite.id,
            name: favourite.displayName,
            locality: favourite.locality,
            liveStationID: favourite.liveStationID,
            isTramStop: favourite.isTramStop ?? false
        )
    }
}

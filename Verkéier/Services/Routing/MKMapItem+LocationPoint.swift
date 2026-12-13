import MapKit

extension MKMapItem {
    /// A map item at `point`, named after it.
    nonisolated convenience init(point: LocationPoint) {
        if #available(iOS 26.0, *) {
            self.init(
                location: CLLocation(latitude: point.latitude, longitude: point.longitude),
                address: nil
            )
        } else {
            self.init(placemark: MKPlacemark(coordinate: point.coordinate))
        }
        name = point.name
    }

    /// The item's coordinate, from `location` on iOS 26 and its placemark before.
    nonisolated var coordinate: CLLocationCoordinate2D {
        if #available(iOS 26.0, *) {
            location.coordinate
        } else {
            placemark.coordinate
        }
    }
}

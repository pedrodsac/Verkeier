#if DEBUG || targetEnvironment(simulator)
import MapKit

/// Shows the simulated rider in place of the phone's own position. MapKit
/// always draws the real one, so it is switched off meanwhile.
@MainActor
final class SimulatedRiderContent {
    final class Annotation: NSObject, MKAnnotation {
        @objc dynamic var coordinate: CLLocationCoordinate2D
        init(_ coordinate: CLLocationCoordinate2D) { self.coordinate = coordinate }
    }

    private var annotation: Annotation?
    private var isActive = false

    /// Returns whether a simulated rider takes the place of the real one.
    func sync(_ state: NavigationMapState?, in mapView: MKMapView) -> Bool {
        let rider = state?.simulatedRider
        if isActive != (rider != nil) {
            isActive = rider != nil
            mapView.showsUserLocation = !isActive
        }
        guard let coordinate = rider?.coordinate?.coordinate else {
            if let annotation { mapView.removeAnnotation(annotation) }
            annotation = nil
            return isActive
        }
        if let annotation {
            move(annotation, to: coordinate)
        } else {
            let annotation = Annotation(coordinate)
            self.annotation = annotation
            mapView.addAnnotation(annotation)
        }
        if let annotation, let view = mapView.view(for: annotation) as? NavigationRiderView {
            view.show(course: state?.course, on: mapView.camera.heading)
        }
        return true
    }

    /// As long as the camera glides, so the dot keeps its place on the screen.
    private func move(_ annotation: Annotation, to coordinate: CLLocationCoordinate2D) {
        guard
            annotation.coordinate.latitude != coordinate.latitude
                || annotation.coordinate.longitude != coordinate.longitude
        else { return }
        UIView.animate(
            withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 1,
            delay: 0,
            options: [.curveLinear, .allowUserInteraction, .beginFromCurrentState]
        ) {
            annotation.coordinate = coordinate
        }
    }

    func view(for annotation: any MKAnnotation) -> MKAnnotationView? {
        guard annotation is Annotation else { return nil }
        let view = NavigationRiderView(annotation: annotation, reuseIdentifier: nil)
        // The view brings a callout, which needs a title this annotation has not.
        view.canShowCallout = false
        view.isEnabled = false
        return view
    }
}
#endif

import MapKit

/// Moves the map with the rider.
@MainActor
final class NavigationMapCamera {
    private var applied: NavigationMapState.Camera?
    private var insets = UIEdgeInsets.zero
    private var size = CGSize.zero
    private(set) var isFollowing = false

    /// `insets` is the part of the map covered by the panel and the card.
    func apply(_ camera: NavigationMapState.Camera?, insets: UIEdgeInsets, in mapView: MKMapView) {
        let size = mapView.bounds.size
        guard camera != applied || insets != self.insets || size != self.size else { return }
        let previous = size == self.size ? applied : nil
        applied = camera
        self.insets = insets
        self.size = size
        switch camera {
        case nil, .free:
            // Nothing covers the map any more once navigation has left the screen.
            if isFollowing, insets == .zero { faceNorth(mapView) }
            isFollowing = false
        case let .follow(rider, heading, metersPerPoint):
            let wasFollowing = isFollowing
            isFollowing = true
            if wasFollowing, case let .follow(oldRider, oldHeading, oldScale)? = previous,
                oldScale == metersPerPoint, PathGeometry.angle(between: heading, and: oldHeading) < 4,
                PathGeometry.meters(from: oldRider, to: rider) < 1
            {
                // Too little to see. Redrawing the map for it costs battery.
                applied = previous
                return
            }
            follow(rider, heading: heading, metersPerPoint: metersPerPoint, glides: wasFollowing, in: mapView)
        case let .fit(coordinates):
            isFollowing = true
            fit(coordinates, in: mapView)
        }
    }

    private func faceNorth(_ mapView: MKMapView) {
        guard mapView.camera.heading != 0, let camera = mapView.camera.copy() as? MKMapCamera else { return }
        camera.heading = 0
        mapView.setCamera(camera, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    private func follow(
        _ rider: RouteMapCoordinate,
        heading: Double,
        metersPerPoint: Double,
        glides: Bool,
        in mapView: MKMapView
    ) {
        let bounds = mapView.bounds
        let free = bounds.inset(by: insets)
        guard free.height > 40 else { return }
        // Two thirds down, so more of the way ahead fits on the screen.
        let target = CGPoint(x: free.midX, y: free.minY + free.height * (heading == 0 ? 0.5 : 0.7))
        let forward = (target.y - bounds.midY) * metersPerPoint
        let sideways = (bounds.midX - target.x) * metersPerPoint
        let angle = heading * .pi / 180
        let north = forward * cos(angle) - sideways * sin(angle)
        let east = forward * sin(angle) + sideways * cos(angle)
        let center = CLLocationCoordinate2D(
            latitude: rider.latitude + north / 111_195,
            longitude: rider.longitude + east / (111_320 * cos(rider.latitude * .pi / 180))
        )
        let camera = MKMapCamera(
            lookingAtCenter: center,
            fromDistance: distance(for: metersPerPoint, in: mapView),
            pitch: 0,
            heading: heading
        )
        guard !UIAccessibility.isReduceMotionEnabled else {
            mapView.setCamera(camera, animated: false)
            return
        }
        guard glides else {
            mapView.setCamera(camera, animated: true)
            return
        }
        // As long as the time to the next position, so the map glides.
        UIView.animate(
            withDuration: 1,
            delay: 0,
            options: [.curveLinear, .allowUserInteraction, .beginFromCurrentState]
        ) {
            mapView.camera = camera
        }
    }

    /// MapKit has no public scale for a camera, but both grow together.
    private func distance(for metersPerPoint: Double, in mapView: MKMapView) -> Double {
        let left = mapView.convert(
            CGPoint(x: mapView.bounds.midX - 50, y: mapView.bounds.midY),
            toCoordinateFrom: mapView
        )
        let right = mapView.convert(
            CGPoint(x: mapView.bounds.midX + 50, y: mapView.bounds.midY),
            toCoordinateFrom: mapView
        )
        let current = MKMapPoint(left).distance(to: MKMapPoint(right)) / 100
        guard current > 0, current.isFinite else { return metersPerPoint * 1_500 }
        return mapView.camera.centerCoordinateDistance * metersPerPoint / current
    }

    private func fit(_ coordinates: [RouteMapCoordinate], in mapView: MKMapView) {
        guard let first = coordinates.first else { return }
        let rect = coordinates.dropFirst().reduce(MKMapRect(origin: MKMapPoint(first.coordinate), size: .init())) {
            $0.union(MKMapRect(origin: MKMapPoint($1.coordinate), size: .init()))
        }
        let least = 400 * MKMapPointsPerMeterAtLatitude(first.latitude)
        let grown = rect.insetBy(
            dx: min(0, (rect.width - least) / 2),
            dy: min(0, (rect.height - least) / 2)
        )
        if mapView.camera.heading != 0 { mapView.camera.heading = 0 }
        // A fixed margin would leave nothing between a tall panel and card.
        let free = mapView.bounds.inset(by: insets)
        let covered = min(free.width, free.height) < 60 ? .zero : insets
        let margin = min(40, max(0, min(free.width, free.height)) * 0.14)
        mapView.setVisibleMapRect(
            grown,
            edgePadding: .init(
                top: covered.top + margin,
                left: covered.left + margin,
                bottom: covered.bottom + margin,
                right: covered.right + margin
            ),
            animated: !UIAccessibility.isReduceMotionEnabled
        )
    }
}

import MapKit
import SwiftUI

/// Draws the part of the route being travelled: grey behind the rider, the
/// mode's colour ahead, a white arrow at the next turn and a marker at the end.
///
/// Progress only moves where the strokes begin and end. The lines themselves
/// stay on the map, so nothing flickers while the rider moves.
@MainActor
final class NavigationMapContent {
    private enum Role { case casing, travelled, ahead, turn }

    private var path: NavigationMapState.Path?
    private var progress = 0.0
    private var turn: [RouteMapCoordinate] = []
    private var goal: NavigationMapState.Goal?

    private var roles: [ObjectIdentifier: Role] = [:]
    private var lines: [MKPolyline] = []
    private var turnLine: MKPolyline?
    private var goalAnnotation: NavigationGoalAnnotation?
    #if DEBUG || targetEnvironment(simulator)
    private let simulatedRider = SimulatedRiderContent()
    #endif

    func sync(_ state: NavigationMapState?, in mapView: MKMapView) {
        if path != state?.path {
            path = state?.path
            replaceLines(in: mapView)
        }
        let progress = state?.progress ?? 0
        if self.progress != progress {
            self.progress = progress
            for line in lines {
                (mapView.renderer(for: line) as? MKPolylineRenderer).map { applyProgress(to: $0, line) }
            }
        }
        if turn != state?.turn ?? [] {
            turn = state?.turn ?? []
            replaceTurn(in: mapView)
        }
        if goal != state?.goal {
            goal = state?.goal
            replaceGoal(in: mapView)
        }
        #if DEBUG || targetEnvironment(simulator)
        if simulatedRider.sync(state, in: mapView) { return }
        #endif
        (mapView.view(for: mapView.userLocation) as? NavigationRiderView)?
            .show(course: state?.course, on: mapView.camera.heading)
    }

    private func replaceLines(in mapView: MKMapView) {
        remove(lines, from: mapView)
        lines = []
        guard let path else { return }
        let coordinates = path.coordinates.map(\.coordinate)
        for role in [Role.casing, .travelled, .ahead] {
            let line = MKPolyline(coordinates: coordinates, count: coordinates.count)
            roles[ObjectIdentifier(line)] = role
            lines.append(line)
        }
        mapView.addOverlays(lines, level: .aboveRoads)
        // The arrow belongs above the new line.
        if turnLine != nil { replaceTurn(in: mapView) }
    }

    private func replaceTurn(in mapView: MKMapView) {
        if let turnLine { remove([turnLine], from: mapView) }
        turnLine = nil
        let shape = Self.arrow(turn)
        guard shape.count >= 2 else { return }
        let line = MKPolyline(coordinates: shape.map(\.coordinate), count: shape.count)
        roles[ObjectIdentifier(line)] = .turn
        turnLine = line
        mapView.addOverlay(line, level: .aboveRoads)
    }

    private func remove(_ overlays: [MKPolyline], from mapView: MKMapView) {
        mapView.removeOverlays(overlays)
        for overlay in overlays { roles.removeValue(forKey: ObjectIdentifier(overlay)) }
    }

    private func replaceGoal(in mapView: MKMapView) {
        if let goalAnnotation { mapView.removeAnnotation(goalAnnotation) }
        goalAnnotation = goal.map(NavigationGoalAnnotation.init)
        if let goalAnnotation { mapView.addAnnotation(goalAnnotation) }
    }

    /// The line with two short strokes at its end, drawn in one go.
    static func arrow(_ line: [RouteMapCoordinate]) -> [RouteMapCoordinate] {
        guard let tip = line.last, let bearing = PathGeometry(line).bearing(at: PathGeometry(line).length, over: 8)
        else { return line }
        func wing(_ angle: Double) -> RouteMapCoordinate {
            let direction = (bearing + 180 + angle) * .pi / 180
            let length = 8.0
            return .init(
                latitude: tip.latitude + cos(direction) * length / 111_195,
                longitude: tip.longitude + sin(direction) * length / (111_320 * cos(tip.latitude * .pi / 180))
            )
        }
        return line + [wing(38), tip, wing(-38)]
    }

    // MARK: - MapKit

    func renderer(for line: MKPolyline, traits: UITraitCollection) -> MKOverlayRenderer? {
        guard let role = roles[ObjectIdentifier(line)] else { return nil }
        let renderer = MKPolylineRenderer(polyline: line)
        renderer.lineCap = .round
        renderer.lineJoin = .round
        renderer.shouldRasterize = false
        switch role {
        case .casing:
            renderer.strokeColor = UIColor.systemBackground.resolvedColor(with: traits)
            renderer.lineWidth = 12
        case .travelled:
            renderer.strokeColor = .systemGray
            renderer.lineWidth = 8
        case .ahead:
            renderer.strokeColor = path.map { Self.color(for: $0.mode) }
            renderer.lineWidth = 8
        case .turn:
            renderer.strokeColor = .white
            renderer.lineWidth = 4
        }
        applyProgress(to: renderer, line)
        return renderer
    }

    private func applyProgress(to renderer: MKPolylineRenderer, _ line: MKPolyline) {
        switch roles[ObjectIdentifier(line)] {
        case .travelled: renderer.strokeEnd = progress
        case .ahead: renderer.strokeStart = progress
        case .casing, .turn, nil: return
        }
        renderer.setNeedsDisplay()
    }

    func refreshAppearance(in mapView: MKMapView) {
        guard !lines.isEmpty else { return }
        let all = lines + (turnLine.map { [$0] } ?? [])
        mapView.removeOverlays(all)
        mapView.addOverlays(all, level: .aboveRoads)
    }

    private static func color(for mode: TransportMode) -> UIColor {
        switch mode {
        case .walking, .unknown: UIColor(NavigationStyle.walk)
        case .bicycle: UIColor(NavigationStyle.bike)
        default: UIColor(NavigationStyle.color(mode.navigationVehicle))
        }
    }

    func view(for annotation: any MKAnnotation, in mapView: MKMapView) -> MKAnnotationView? {
        if annotation is MKUserLocation {
            let view =
                mapView.dequeueReusableAnnotationView(withIdentifier: NavigationRiderView.reuseID)
                ?? NavigationRiderView(annotation: annotation, reuseIdentifier: NavigationRiderView.reuseID)
            view.annotation = annotation
            return view
        }
        #if DEBUG || targetEnvironment(simulator)
        if let view = simulatedRider.view(for: annotation) { return view }
        #endif
        guard let annotation = annotation as? NavigationGoalAnnotation else { return nil }
        let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
        let mode = annotation.goal.mode
        view.glyphImage = UIImage(systemName: mode == nil ? "flag.fill" : mode?.symbolName ?? "mappin")
        view.markerTintColor = mode.map(Self.color) ?? .black
        view.glyphTintColor = .white
        view.displayPriority = .required
        view.titleVisibility = .visible
        return view
    }
}

final class NavigationGoalAnnotation: NSObject, MKAnnotation {
    let goal: NavigationMapState.Goal
    let coordinate: CLLocationCoordinate2D
    var title: String? { goal.title }

    init(goal: NavigationMapState.Goal) {
        self.goal = goal
        coordinate = goal.coordinate.coordinate
    }
}

/// The system's blue dot, with a beam in the direction the rider moves.
final class NavigationRiderView: MKUserLocationView {
    static let reuseID = "NavigationRider"
    private let beam = CAGradientLayer()

    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        let size = 116.0
        beam.type = .radial
        beam.startPoint = .init(x: 0.5, y: 0.5)
        beam.endPoint = .init(x: 1, y: 1)
        beam.colors = [
            UIColor.systemBlue.withAlphaComponent(0.5).cgColor, UIColor.systemBlue.withAlphaComponent(0).cgColor,
        ]
        beam.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        let shape = UIBezierPath()
        let center = CGPoint(x: size / 2, y: size / 2)
        shape.move(to: center)
        shape.addArc(
            withCenter: center,
            radius: size / 2,
            startAngle: -.pi / 2 - .pi / 7,
            endAngle: -.pi / 2 + .pi / 7,
            clockwise: true
        )
        shape.close()
        let mask = CAShapeLayer()
        mask.path = shape.cgPath
        beam.mask = mask
        beam.isHidden = true
        layer.insertSublayer(beam, at: 0)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        beam.position = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    func show(course: Double?, on mapHeading: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        beam.isHidden = course == nil
        if let course {
            beam.setAffineTransform(.init(rotationAngle: (course - mapHeading) * .pi / 180))
        }
        CATransaction.commit()
    }
}

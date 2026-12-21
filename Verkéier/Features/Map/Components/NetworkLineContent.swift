import MapKit

/// Owns the train and tram network drawn under stops and route traces.
///
/// Each mode is one casing and one foreground multi-polyline, so hundreds of
/// shapes cost four overlays, and every casing lies below every foreground
/// where lines cross or share track.
@MainActor
final class NetworkLineContent {
    private struct Style {
        let mode: TransportMode
        let isCasing: Bool
    }

    /// Trams draw over trains where they meet.
    private static let drawingOrder: [TransportMode] = [.train, .tram]

    private var appliedGeneration: Int?
    private var appliedModes: Set<TransportMode> = []
    private var isDimmed = false
    private var overlays: [MKMultiPolyline] = []
    private var styles: [ObjectIdentifier: Style] = [:]

    func sync(
        _ lines: TransitNetworkLines,
        modes: Set<TransportMode>,
        isDimmed: Bool,
        in mapView: MKMapView
    ) {
        if appliedGeneration != lines.generation || appliedModes != modes {
            appliedGeneration = lines.generation
            appliedModes = modes
            self.isDimmed = isDimmed
            rebuild(lines.lines.filter { modes.contains($0.mode) }, in: mapView)
        } else if self.isDimmed != isDimmed {
            self.isDimmed = isDimmed
            refreshAppearance(in: mapView)
        }
    }

    func renderer(for overlay: MKMultiPolyline, traits: UITraitCollection) -> MKOverlayRenderer? {
        guard let style = styles[ObjectIdentifier(overlay)] else { return nil }
        return NetworkLineRenderer(
            multiPolyline: overlay,
            mode: style.mode,
            isCasing: style.isCasing,
            isDimmed: isDimmed,
            traits: traits
        )
    }

    /// Recreates renderers with resolved colors, keeping the geometry.
    func refreshAppearance(in mapView: MKMapView) {
        guard !overlays.isEmpty else { return }
        mapView.removeOverlays(overlays)
        insert(overlays, in: mapView)
    }

    private func rebuild(_ lines: [TransitNetworkLine], in mapView: MKMapView) {
        mapView.removeOverlays(overlays)
        overlays = []
        styles = [:]

        var casings: [MKMultiPolyline] = []
        var foregrounds: [MKMultiPolyline] = []
        for mode in Self.drawingOrder {
            let polylines = lines.filter { $0.mode == mode }.map { line in
                let coordinates = line.coordinates.map(\.coordinate)
                return MKPolyline(coordinates: coordinates, count: coordinates.count)
            }
            guard !polylines.isEmpty else { continue }
            let casing = MKMultiPolyline(polylines)
            let foreground = MKMultiPolyline(polylines)
            styles[ObjectIdentifier(casing)] = Style(mode: mode, isCasing: true)
            styles[ObjectIdentifier(foreground)] = Style(mode: mode, isCasing: false)
            casings.append(casing)
            foregrounds.append(foreground)
        }
        overlays = casings + foregrounds
        insert(overlays, in: mapView)
    }

    /// Inserts at the bottom of the level so route traces and the walk ring stay on top.
    private func insert(_ overlays: [MKMultiPolyline], in mapView: MKMapView) {
        for (index, overlay) in overlays.enumerated() {
            mapView.insertOverlay(overlay, at: index, level: .aboveRoads)
        }
    }
}

/// Styled like a trip's route trace, without line shields. Dimmed like a
/// route's context while a journey, line or trip trace is shown on top.
final class NetworkLineRenderer: MKMultiPolylineRenderer {
    init(
        multiPolyline: MKMultiPolyline,
        mode: TransportMode,
        isCasing: Bool,
        isDimmed: Bool,
        traits: UITraitCollection
    ) {
        super.init(overlay: multiPolyline)
        if isCasing {
            strokeColor = UIColor.systemBackground.resolvedColor(with: traits)
                .withAlphaComponent(isDimmed ? 0.45 : 0.85)
        } else {
            strokeColor = RouteTraceStyle.color(for: mode).resolvedColor(with: traits)
                .withAlphaComponent(isDimmed ? 0.55 : 1.0)
        }
        lineWidth = 5 + (isCasing ? 2 : 0)
        lineCap = .round
        lineJoin = .round
        shouldRasterize = false
        createPath()
    }
}

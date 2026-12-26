import MapKit
import SwiftUI

/// One route line for the map: the directions polyline plus whether it is
/// the selected route (drawn last, in the accent) or an alternative.
struct MapRouteLine: Identifiable {
    let id: Int
    let polyline: MKPolyline
    let isSelected: Bool
    var revision: Int = 0
}

/// The Beckify neon the route and pins are drawn in (DriveTheme's dark
/// accent). The map itself is always dark — see `makeUIView` — so the
/// neon reads the same in both system appearances.
private let beckifyNeon = UIColor(red: 0.22, green: 0.98, blue: 0.84, alpha: 1)
private let beckifyInk = UIColor(red: 0.015, green: 0.03, blue: 0.028, alpha: 0.96)

/// MKMapView host for Beckify Map. SwiftUI's `Map` cannot yet give guidance
/// the control it needs (route overlay styling, tracking modes, pan
/// detection), so the map is UIKit behind this wrapper, configured
/// declaratively from the map model.
///
/// The reskin (Trevor, Dec 24): MapKit stays the map. The base uses the
/// most muted configuration MapKit offers and is pinned dark so the
/// Beckify layer carries the look; everything drawn over it — route,
/// pins, user beacon — is custom Beckify chrome. MapKit cannot recolor
/// its own tiles, roads, or labels beyond the muted emphasis style.
struct MapSurfaceView: UIViewRepresentable {
    var routeLines: [MapRouteLine]
    var destination: CLLocationCoordinate2D?
    /// When true the map tracks the driver (heading up while guiding).
    var followsUser: Bool
    /// The driver dragged the map: follow turns off until re-centered.
    var onUserPan: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onUserPan: onUserPan)
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        // The most desaturated base MapKit offers, pinned to the dark
        // variant: green-on-black Beckify, whatever the system appearance.
        map.preferredConfiguration = MKStandardMapConfiguration(emphasisStyle: .muted)
        map.overrideUserInterfaceStyle = .dark
        map.showsUserLocation = true
        map.showsCompass = true
        map.userTrackingMode = followsUser ? .followWithHeading : .none
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.userDidPan))
        pan.delegate = context.coordinator
        map.addGestureRecognizer(pan)
        context.coordinator.mapView = map
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.onUserPan = onUserPan
        let desiredTracking: MKUserTrackingMode = followsUser ? .followWithHeading : .none
        if map.userTrackingMode != desiredTracking {
            map.userTrackingMode = desiredTracking
        }
        context.coordinator.syncOverlays(on: map, routeLines: routeLines, destination: destination, framesRoute: !followsUser)
    }

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var onUserPan: () -> Void
        weak var mapView: MKMapView?
        private var syncedSignature = ""
        private var destinationAnnotation: MKPointAnnotation?
        private var selectedPolyline: MKPolyline?

        init(onUserPan: @escaping () -> Void) {
            self.onUserPan = onUserPan
        }

        @objc func userDidPan() {
            onUserPan()
        }

        /// Let the pan detector observe drags without stealing them from the map.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        func syncOverlays(on map: MKMapView, routeLines: [MapRouteLine], destination: CLLocationCoordinate2D?, framesRoute: Bool) {
            let signature = routeLines.map {
                "\($0.id):\($0.isSelected):\($0.revision):\($0.polyline.pointCount):\($0.polyline.boundingMapRect.origin.x):\($0.polyline.boundingMapRect.origin.y)"
            }.joined(separator: ",")
                + "|" + (destination.map { "\($0.latitude),\($0.longitude)" } ?? "none")
            guard signature != syncedSignature else { return }
            syncedSignature = signature

            let oldLines = map.overlays.compactMap { $0 as? MKPolyline }
            if !oldLines.isEmpty { map.removeOverlays(oldLines) }
            selectedPolyline = routeLines.first(where: { $0.isSelected })?.polyline
            // Alternatives first so the selected route draws on top.
            for line in routeLines where !line.isSelected { map.addOverlay(line.polyline, level: .aboveRoads) }
            for line in routeLines where line.isSelected { map.addOverlay(line.polyline, level: .aboveRoads) }

            if let destinationAnnotation {
                map.removeAnnotation(destinationAnnotation)
                self.destinationAnnotation = nil
            }
            if let destination {
                let pin = MKPointAnnotation()
                pin.coordinate = destination
                map.addAnnotation(pin)
                destinationAnnotation = pin
            }

            // Frame the selected route (or the only route) when routes change,
            // but not while guiding: a re-route must not zoom out mid-drive.
            if framesRoute, let selected = routeLines.first(where: { $0.isSelected }) ?? routeLines.first {
                // Keep the route above the panel, which grows with each route.
                let panelInset = min(245 + 79 * CGFloat(routeLines.count), map.bounds.height * 0.6)
                map.setVisibleMapRect(
                    selected.polyline.boundingMapRect,
                    edgePadding: UIEdgeInsets(top: 90, left: 40, bottom: panelInset, right: 40),
                    animated: true
                )
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let polyline = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            return BeckifyRouteRenderer(polyline: polyline, isSelected: polyline === selectedPolyline)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: BeckifyUserLocationView.reuseID)
                    ?? BeckifyUserLocationView(annotation: annotation, reuseIdentifier: BeckifyUserLocationView.reuseID)
                view.annotation = annotation
                return view
            }
            if let destinationAnnotation, annotation === destinationAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: BeckifyPinView.reuseID)
                    ?? BeckifyPinView(annotation: annotation, reuseIdentifier: BeckifyPinView.reuseID)
                view.annotation = annotation
                return view
            }
            return nil
        }
    }
}

/// The Beckify route line: for the selected route, three strokes of the
/// same path — a wide soft neon glow, a dark casing that lifts the line
/// off the muted base, and the neon core. Alternatives get a quiet
/// casing + gray core so the choice reads at a glance.
final class BeckifyRouteRenderer: MKOverlayRenderer {
    private let isSelected: Bool

    init(polyline: MKPolyline, isSelected: Bool) {
        self.isSelected = isSelected
        super.init(overlay: polyline)
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let polyline = overlay as? MKPolyline, polyline.pointCount > 1 else { return }
        let path = CGMutablePath()
        let points = polyline.points()
        for index in 0..<polyline.pointCount {
            let p = point(for: points[index])
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        context.setLineCap(.round)
        context.setLineJoin(.round)

        func stroke(width: CGFloat, color: UIColor) {
            context.addPath(path)
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(width / zoomScale)
            context.strokePath()
        }

        if isSelected {
            stroke(width: 17, color: beckifyNeon.withAlphaComponent(0.20))
            stroke(width: 10.5, color: UIColor.black.withAlphaComponent(0.55))
            stroke(width: 6.5, color: beckifyNeon)
        } else {
            stroke(width: 7.5, color: UIColor.black.withAlphaComponent(0.35))
            stroke(width: 4.5, color: UIColor(white: 0.62, alpha: 0.9))
        }
    }
}

/// Destination plaque: black glass, chunky neon border and glow, checkered
/// flag — the same plaque language as the CarPlay tiles.
final class BeckifyPinView: MKAnnotationView {
    static let reuseID = "beckify-destination"

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 40, height: 52)
        centerOffset = CGPoint(x: 0, y: -22)
        backgroundColor = .clear

        let plaque = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        plaque.backgroundColor = beckifyInk
        plaque.layer.cornerRadius = 9
        plaque.layer.borderWidth = 2
        plaque.layer.borderColor = beckifyNeon.cgColor
        plaque.layer.shadowColor = beckifyNeon.cgColor
        plaque.layer.shadowOpacity = 0.55
        plaque.layer.shadowRadius = 7
        plaque.layer.shadowOffset = .zero
        let flag = UIImageView(image: UIImage(
            systemName: "flag.checkered",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .bold)
        ))
        flag.tintColor = beckifyNeon
        flag.contentMode = .scaleAspectFit
        flag.frame = plaque.bounds.insetBy(dx: 8, dy: 8)
        plaque.addSubview(flag)
        addSubview(plaque)

        let stem = UIView(frame: CGRect(x: 19, y: 40, width: 2, height: 12))
        stem.backgroundColor = beckifyNeon
        addSubview(stem)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// The driver beacon in place of the stock blue dot: neon ring and core
/// over a soft glow. (MapKit's accuracy circle and heading cone belong to
/// the stock view and go away with it — the trade for the look.)
final class BeckifyUserLocationView: MKAnnotationView {
    static let reuseID = "beckify-user"

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        image = Self.beaconImage()
        centerOffset = .zero
        zPriority = .max
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func beaconImage() -> UIImage {
        let size: CGFloat = 46
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { context in
            let cg = context.cgContext
            let center = CGPoint(x: size / 2, y: size / 2)
            // Glow.
            cg.setFillColor(beckifyNeon.withAlphaComponent(0.16).cgColor)
            cg.fillEllipse(in: CGRect(x: center.x - 21, y: center.y - 21, width: 42, height: 42))
            // Ring: dark body, neon edge.
            cg.setFillColor(beckifyInk.cgColor)
            cg.fillEllipse(in: CGRect(x: center.x - 11, y: center.y - 11, width: 22, height: 22))
            cg.setStrokeColor(beckifyNeon.cgColor)
            cg.setLineWidth(3)
            cg.strokeEllipse(in: CGRect(x: center.x - 11, y: center.y - 11, width: 22, height: 22))
            // Core.
            cg.setFillColor(beckifyNeon.cgColor)
            cg.fillEllipse(in: CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9))
        }
    }
}

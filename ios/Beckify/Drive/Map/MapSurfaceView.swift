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

/// MKMapView host for Beckify Map. SwiftUI's `Map` cannot yet give guidance
/// the control it needs (route overlay styling, tracking modes, pan
/// detection), so the map is UIKit behind this wrapper, configured
/// declaratively from the map model.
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
        context.coordinator.syncOverlays(on: map, routeLines: routeLines, destination: destination)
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

        func syncOverlays(on map: MKMapView, routeLines: [MapRouteLine], destination: CLLocationCoordinate2D?) {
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
            for line in routeLines where !line.isSelected { map.addOverlay(line.polyline) }
            for line in routeLines where line.isSelected { map.addOverlay(line.polyline) }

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

            // Frame the selected route (or the only route) when routes change.
            if let selected = routeLines.first(where: { $0.isSelected }) ?? routeLines.first {
                map.setVisibleMapRect(
                    selected.polyline.boundingMapRect,
                    edgePadding: UIEdgeInsets(top: 90, left: 40, bottom: 190, right: 40),
                    animated: true
                )
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let polyline = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKPolylineRenderer(polyline: polyline)
            if polyline === selectedPolyline {
                renderer.strokeColor = UIColor(red: 0.22, green: 0.98, blue: 0.84, alpha: 1)
                renderer.lineWidth = 7
            } else {
                renderer.strokeColor = UIColor(white: 0.65, alpha: 0.85)
                renderer.lineWidth = 5
            }
            renderer.lineJoin = .round
            renderer.lineCap = .round
            return renderer
        }
    }
}

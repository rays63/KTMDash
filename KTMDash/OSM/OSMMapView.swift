import MapKit
import SwiftUI

/// MapKit view drawing OpenStreetMap raster tiles plus the active route.
///
/// Built to the OSMF tile usage policy:
/// https://operations.osmfoundation.org/policies/tiles/
/// - Only the tiles needed for the current viewport are requested; there is no
///   prefetch and no offline mode. The policy forbids both, and explicitly
///   forbids "Any 'download for offline' button".
/// - The URL template is exactly `https://tile.openstreetmap.org/{z}/{x}/{y}.png`,
///   as the policy requires.
/// - A distinct, stable User-Agent naming the app is set; the policy blocks
///   library defaults.
/// - "© OpenStreetMap contributors" is shown on the map and is never hidden
///   behind other UI or a toggle.
struct OSMMapView: UIViewRepresentable {

    var route: Route?
    var followsUser: Bool = true

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.pointOfInterestFilter = .excludingAll
        map.overrideUserInterfaceStyle = .dark

        // Replace Apple's basemap with OSM tiles. Apple Maps has no directions
        // in Nepal, but more to the point the route here is OSM-derived, so the
        // basemap must be OSM too.
        let overlay = OSMTileOverlay()
        overlay.canReplaceMapContent = true
        map.addOverlay(overlay, level: .aboveLabels)

        if let user = map.userLocation.location?.coordinate {
            map.setRegion(MKCoordinateRegion(center: user,
                                             latitudinalMeters: 1200,
                                             longitudinalMeters: 1200), animated: false)
        }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        // Redraw the route only when it actually changed.
        let existing = map.overlays.compactMap { $0 as? MKPolyline }
        if context.coordinator.drawnRoute != route {
            existing.forEach { map.removeOverlay($0) }
            if let route, route.polyline.count > 1 {
                var coords = route.polyline
                let line = MKPolyline(coordinates: &coords, count: coords.count)
                map.addOverlay(line, level: .aboveLabels)
            }
            context.coordinator.drawnRoute = route
        }

        if followsUser, map.userTrackingMode != .follow {
            map.setUserTrackingMode(.follow, animated: true)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var drawnRoute: Route?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? MKTileOverlay {
                return MKTileOverlayRenderer(tileOverlay: tiles)
            }
            if let line = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: line)
                renderer.strokeColor = UIColor(Theme.accent)
                renderer.lineWidth = 6
                renderer.lineCap = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}

/// Tile source honouring the OSMF policy's User-Agent requirement.
final class OSMTileOverlay: MKTileOverlay {

    private static let userAgent = "KTMDash/0.1 (personal motorcycle nav)"

    init() {
        super.init(urlTemplate: "https://tile.openstreetmap.org/{z}/{x}/{y}.png")
        maximumZ = 19
        minimumZ = 3
        // Policy: no prefetching, no bulk download. MapKit requests only the
        // visible viewport, which is the permitted "normal interactive viewing".
    }

    override func loadTile(at path: MKTileOverlayPath,
                           result: @escaping (Data?, Error?) -> Void) {
        var request = URLRequest(url: url(forTilePath: path))
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        // Honour the server's caching headers; the policy asks for at least
        // 7 days when headers cannot be read, which URLCache handles.
        request.cachePolicy = .useProtocolCachePolicy
        URLSession.shared.dataTask(with: request) { data, _, error in
            result(data, error)
        }.resume()
    }
}

/// Attribution required by the OSMF tile policy: shown on the map, bottom-right,
/// never hidden behind other UI.
struct OSMAttribution: View {
    var body: some View {
        Text("© OpenStreetMap contributors")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.black.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .padding(6)
    }
}

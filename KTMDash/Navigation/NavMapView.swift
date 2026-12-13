import CoreLocation
import GoogleMaps
import GoogleNavigation
import SwiftUI

/// SwiftUI wrapper around `GMSMapView`, attached to an existing navigation session.
///
/// The map is optional by design: the session runs guidance whether or not this
/// view exists. Toggling it off during a ride is how the Phase 1 log demonstrates
/// that a visible map is not required.
///
/// Google attribution is rendered by GMSMapView itself and must stay visible, so
/// nothing here covers the bottom-left corner of the map.
struct NavMapView: UIViewRepresentable {

    let session: GMSNavigationSession?
    /// Where to point the camera before guidance starts.
    ///
    /// Without this the map opens on its default world view — Ray saw Europe
    /// from Kathmandu. `cameraMode = .following` only takes effect once a
    /// session is attached, which is not true while picking a destination.
    var center: CLLocationCoordinate2D?

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        /// Centre once. Re-centring on every location update would fight the
        /// rider whenever they panned the map.
        var hasCentered = false
    }

    func makeUIView(context: Context) -> GMSMapView {
        let mapView = GMSMapView()
        mapView.isMyLocationEnabled = true
        mapView.settings.compassButton = true

        // Dark map to match the app and reduce glare at night.
        mapView.mapType = .normal
        mapView.overrideUserInterfaceStyle = .dark

        attach(session, to: mapView)
        return mapView
    }

    func updateUIView(_ mapView: GMSMapView, context: Context) {
        attach(session, to: mapView)
        if !mapView.isNavigationEnabled, !context.coordinator.hasCentered, let center {
            mapView.camera = GMSCameraPosition(target: center, zoom: 14)
            context.coordinator.hasCentered = true
        }
    }

    private func attach(_ session: GMSNavigationSession?, to mapView: GMSMapView) {
        guard let session, !mapView.isNavigationEnabled else { return }
        let ok = mapView.enableNavigation(with: session)
        RideLog.shared.log(.nav, "map_attached", ["ok": String(ok)])
        if ok {
            mapView.cameraMode = .following
            mapView.travelMode = .driving
        }
    }
}

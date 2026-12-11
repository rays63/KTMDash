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

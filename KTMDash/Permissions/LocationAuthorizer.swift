import CoreLocation
import Foundation

/// Owns location authorisation and reports live GPS accuracy for the debug panel.
///
/// Apple requires the two-step escalation: "To obtain Always authorization, your
/// app must first request When In Use permission followed by requesting Always
/// authorization."
/// https://developer.apple.com/documentation/corelocation/cllocationmanager/requestalwaysauthorization()
///
/// "Always" matters here because the phone rides locked in a pocket.
@MainActor
final class LocationAuthorizer: NSObject, ObservableObject {

    enum Status: Equatable {
        case notDetermined
        case whenInUse
        case always
        case denied
        case restricted

        var isUsable: Bool { self == .whenInUse || self == .always }

        /// Plain explanation shown when something is missing.
        var explanation: String? {
            switch self {
            case .notDetermined:
                return "KTMDash needs your location to work out which turn is next."
            case .whenInUse:
                return "Only \"While Using\" is granted. Guidance may stop when your phone locks in your pocket. Set Location to \"Always\" in Settings."
            case .always:
                return nil
            case .denied:
                return "Location is denied. Open Settings › KTMDash › Location and choose \"Always\"."
            case .restricted:
                return "Location is restricted on this device and cannot be enabled by KTMDash."
            }
        }
    }

    @Published private(set) var status: Status = .notDetermined
    @Published private(set) var accuracyMeters: Double?
    @Published private(set) var lastFix: Date?
    /// True when location services are switched off device-wide.
    @Published private(set) var servicesDisabled = false

    /// Each accepted fix. The OSM guidance engine runs off this; the Google
    /// path has its own road-snapped provider inside the SDK.
    var onLocation: ((CLLocation) -> Void)?

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        syncStatus()
    }

    /// Current coordinate, used to bias Places Autocomplete towards the rider.
    var currentCoordinate: CLLocationCoordinate2D? {
        manager.location?.coordinate
    }

    /// Step 1 of the escalation, or step 2 when When-In-Use is already granted.
    func request() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        default:
            break
        }
    }

    /// Starts the accuracy readout. The Navigation SDK drives its own location
    /// internally; this is purely for the debug panel and the ride log.
    func startMonitoring() {
        manager.startUpdatingLocation()
    }

    func stopMonitoring() {
        manager.stopUpdatingLocation()
    }

    private func syncStatus() {
        let new: Status
        switch manager.authorizationStatus {
        case .notDetermined:                   new = .notDetermined
        case .authorizedWhenInUse:             new = .whenInUse
        case .authorizedAlways:                new = .always
        case .denied:                          new = .denied
        case .restricted:                      new = .restricted
        @unknown default:                      new = .notDetermined
        }
        if new != status {
            status = new
            RideLog.shared.log(.gps, "authorization_changed", ["status": String(describing: new)])
        }
    }
}

extension LocationAuthorizer: CLLocationManagerDelegate {

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            syncStatus()
            // Escalate automatically once When-In-Use has been granted.
            if manager.authorizationStatus == .authorizedWhenInUse {
                manager.requestAlwaysAuthorization()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in
            accuracyMeters = last.horizontalAccuracy >= 0 ? last.horizontalAccuracy : nil
            lastFix = last.timestamp
            onLocation?(last)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if let clError = error as? CLError, clError.code == .denied {
                servicesDisabled = true
            }
            RideLog.shared.logError("location_failed", error.localizedDescription)
        }
    }
}

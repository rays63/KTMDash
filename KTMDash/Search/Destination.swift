import CoreLocation
import Foundation
import GoogleNavigation

/// A place the rider can navigate to.
///
/// Caching note: Google's terms allow Place IDs to be stored indefinitely, so
/// recents keep the Place ID plus a label the rider typed — never Google's own
/// name or address text.
struct Destination: Identifiable, Equatable, Codable {

    enum Source: String, Codable {
        case placeID      // chosen from Places Autocomplete
        case coordinate   // pasted "lat,lng" or extracted from a Maps link
    }

    var id: String
    /// Rider-facing label. For `.placeID` this is what the rider typed or edited.
    var label: String
    var placeID: String?
    var latitude: Double?
    var longitude: Double?
    var source: Source
    var lastUsed: Date

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    // MARK: Builders

    static func place(id placeID: String, label: String) -> Destination {
        Destination(id: placeID, label: label, placeID: placeID,
                    latitude: nil, longitude: nil, source: .placeID, lastUsed: .now)
    }

    static func point(_ coordinate: CLLocationCoordinate2D, label: String) -> Destination {
        Destination(id: String(format: "%.6f,%.6f", coordinate.latitude, coordinate.longitude),
                    label: label, placeID: nil,
                    latitude: coordinate.latitude, longitude: coordinate.longitude,
                    source: .coordinate, lastUsed: .now)
    }

    /// Converts to the SDK waypoint. Both initialisers are failable: the Place ID
    /// one returns nil "if the Place ID string is nil or empty".
    func waypoint() -> GMSNavigationWaypoint? {
        if let placeID, !placeID.isEmpty {
            return GMSNavigationWaypoint(placeID: placeID, title: label)
        }
        if let coordinate {
            return GMSNavigationWaypoint(location: coordinate, title: label)
        }
        return nil
    }
}

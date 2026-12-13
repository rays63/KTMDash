import Foundation
import SwiftUI

/// User-adjustable settings, persisted in UserDefaults.
///
/// Defaults are set for Kathmandu: metric units, left-hand traffic.
@MainActor
final class AppSettings: ObservableObject {

    enum Units: String, CaseIterable, Identifiable {
        case metric, imperial
        var id: String { rawValue }
        var label: String { self == .metric ? "Kilometres" : "Miles" }
    }

    /// Which navigation stack to use.
    ///
    /// They are kept strictly separate: Google's terms require that Google
    /// content is only shown with Google maps, so a Place ID from the Places
    /// SDK is never routed or drawn by the OSM stack, and vice versa.
    enum Provider: String, CaseIterable, Identifiable {
        case google, osm
        var id: String { rawValue }
        var label: String { self == .google ? "Google" : "OpenStreetMap" }
        var detail: String {
            switch self {
            case .google:
                return "Google Navigation SDK. Live re-routing and the turn feed come from Google. Needs an API key and billing."
            case .osm:
                return "Nominatim search and OSRM routing. Free, no key. Guidance is computed on the phone, so re-routing is ours, not Google's."
            }
        }
    }

    @AppStorage("provider") var provider: Provider = .google

    @AppStorage("units") var units: Units = .metric

    /// Nepal drives on the left. Used by the Phase 2 roundabout icon mapping.
    @AppStorage("leftHandTraffic") var leftHandTraffic: Bool = true

    /// Google voice guidance through the phone / helmet intercom.
    @AppStorage("voiceGuidance") var voiceGuidance: Bool = false

    /// Phase 1 diagnostic: lets the ride log prove whether guidance needs a visible map.
    @AppStorage("showMap") var showMap: Bool = true

    /// Show the engineering readouts on the Ride screen.
    ///
    /// Off by default. They were the whole point of Phase 1 and are still how a
    /// dash problem gets diagnosed at the roadside, but they are not what a
    /// rider wants to see when picking a destination, so they live behind a
    /// toggle rather than on the screen.
    @AppStorage("showDebug") var showDebug: Bool = false
}

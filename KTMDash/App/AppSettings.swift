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

    @AppStorage("units") var units: Units = .metric

    /// Nepal drives on the left. Used by the Phase 2 roundabout icon mapping.
    @AppStorage("leftHandTraffic") var leftHandTraffic: Bool = true

    /// Google voice guidance through the phone / helmet intercom.
    @AppStorage("voiceGuidance") var voiceGuidance: Bool = false

    /// Phase 1 diagnostic: lets the ride log prove whether guidance needs a visible map.
    @AppStorage("showMap") var showMap: Bool = true
}

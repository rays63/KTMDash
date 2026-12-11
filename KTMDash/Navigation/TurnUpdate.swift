import Foundation

/// KTMDash's own turn model — deliberately independent of the Google SDK types.
///
/// Phase 2's DashBridge consumes this, so it must stay free of `GMS*` types:
/// that keeps the dash mapping unit-testable without constructing SDK objects
/// (`GMSNavigationNavInfo.init` is `NS_UNAVAILABLE`, so they cannot be faked).
struct TurnUpdate: Equatable, Codable {

    /// Mirrors `GMSNavigationNavState`.
    /// https://developers.google.com/maps/documentation/navigation/ios-sdk/reference/objc/Enums/GMSNavigationNavState
    enum NavState: Int, Codable, CaseIterable {
        case unknown = 0
        case enroute = 1
        case rerouting = 2
        case stopped = 3

        var label: String {
            switch self {
            case .unknown:   return "UNKNOWN"
            case .enroute:   return "ENROUTE"
            case .rerouting: return "REROUTING"
            case .stopped:   return "STOPPED"
            }
        }
    }

    /// Mirrors `GMSNavigationDrivingSide`. Nepal is `.left`.
    enum DrivingSide: Int, Codable {
        case none = 0, left = 1, right = 2
    }

    // MARK: Fields

    var state: NavState

    /// Raw `GMSNavigationManeuver` value (0...65) plus its name, so the debug
    /// panel and the ride log record exactly what Google sent — important for
    /// building the Phase 2 maneuver → dash icon table from real rides.
    var maneuverRaw: Int
    var maneuverName: String

    /// `GMSNavigationStepInfo.fullRoadName` / `.simpleRoadName`.
    var roadName: String
    var simpleRoadName: String
    /// `GMSNavigationStepInfo.fullInstructionText`, e.g. "Turn left onto Lazimpat Rd".
    var instruction: String

    /// `GMSNavigationStepInfo.roundaboutTurnNumber`: the exit to take,
    /// or -1 when this step is not a roundabout.
    var roundaboutExit: Int
    var drivingSide: DrivingSide
    var exitNumber: String?
    var stepNumber: Int

    /// `GMSNavigationNavInfo.distanceToCurrentStepMeters` / `.timeToCurrentStepSeconds`.
    var distanceToStepMeters: Double
    var timeToStepSec: Double

    /// `GMSNavigationNavInfo.distanceToFinalDestinationMeters` / `.timeToFinalDestinationSeconds`.
    var remainingMeters: Double
    var remainingSec: Double

    /// True when the SDK reports the route changed (reroute, traffic, waypoint).
    var routeChanged: Bool

    /// When this update was received.
    var timestamp: Date

    // MARK: Derived

    /// Arrival time, computed — the SDK supplies a duration, not a clock time.
    var eta: Date { timestamp.addingTimeInterval(remainingSec) }

    var isRoundabout: Bool { roundaboutExit > 0 }

    /// A step is only meaningful while enroute; the SDK nils `currentStep` otherwise.
    var hasStep: Bool { state == .enroute }

    // MARK: Placeholder

    static func idle(at date: Date = .now) -> TurnUpdate {
        TurnUpdate(
            state: .stopped,
            maneuverRaw: 0,
            maneuverName: "unknown",
            roadName: "",
            simpleRoadName: "",
            instruction: "",
            roundaboutExit: -1,
            drivingSide: .none,
            exitNumber: nil,
            stepNumber: -1,
            distanceToStepMeters: 0,
            timeToStepSec: 0,
            remainingMeters: 0,
            remainingSec: 0,
            routeChanged: false,
            timestamp: date
        )
    }
}

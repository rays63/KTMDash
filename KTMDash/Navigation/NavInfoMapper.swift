import Foundation
import GoogleNavigation

/// Converts the SDK's `GMSNavigationNavInfo` into KTMDash's own `TurnUpdate`.
///
/// This is the only file that knows both vocabularies. Keeping it this thin
/// matters because `GMSNavigationNavInfo.init` and `GMSNavigationStepInfo.init`
/// are `NS_UNAVAILABLE` — SDK objects cannot be constructed in tests, so
/// everything downstream of here is tested against plain `TurnUpdate` values.
///
/// https://developers.google.com/maps/documentation/navigation/ios-sdk/reference/objc/Classes/GMSNavigationNavInfo
/// https://developers.google.com/maps/documentation/navigation/ios-sdk/reference/objc/Classes/GMSNavigationStepInfo
enum NavInfoMapper {

    static func turnUpdate(from navInfo: GMSNavigationNavInfo, at date: Date = .now) -> TurnUpdate {
        let state = TurnUpdate.NavState(rawValue: Int(navInfo.navState.rawValue)) ?? .unknown

        // currentStep "is only set if the navState is GMSNavigationNavStateEnroute
        // and will be null otherwise".
        let step = navInfo.currentStep

        let maneuverRaw = step.map { Int($0.maneuver.rawValue) } ?? 0

        return TurnUpdate(
            state: state,
            maneuverRaw: maneuverRaw,
            maneuverName: ManeuverName.name(for: maneuverRaw),
            roadName: step?.fullRoadName ?? "",
            simpleRoadName: step?.simpleRoadName ?? "",
            instruction: step?.fullInstructionText ?? "",
            // "Only set for roundabouts, otherwise -1."
            roundaboutExit: step.map { $0.roundaboutTurnNumber } ?? -1,
            drivingSide: TurnUpdate.DrivingSide(
                rawValue: Int(step?.drivingSide.rawValue ?? 0)) ?? .none,
            exitNumber: step?.exitNumber,
            stepNumber: step.map { $0.stepNumber } ?? -1,
            distanceToStepMeters: navInfo.distanceToCurrentStepMeters,
            timeToStepSec: navInfo.timeToCurrentStepSeconds,
            remainingMeters: navInfo.distanceToFinalDestinationMeters,
            remainingSec: navInfo.timeToFinalDestinationSeconds,
            routeChanged: navInfo.routeChanged,
            timestamp: date
        )
    }
}

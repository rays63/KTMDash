import Foundation

/// Maps a turn from either routing provider onto a dash turn icon.
///
/// Both providers already speak the same 0...65 numbering: the Google
/// Navigation SDK's `GMSNavigationManeuver` natively, and OSRM through
/// `OSRMManeuverMapper`. So one table serves both, and `TurnUpdate` is the only
/// input — no `GMS*` type appears here, which is what keeps this testable.
///
/// Left-hand traffic is not a cosmetic detail here. Kathmandu roundabouts run
/// clockwise, and the dash has two entirely separate icon ranges for the two
/// traffic sides (26...41 right-hand, 42...57 left-hand). Picking the wrong
/// range puts an arrow on the screen that leaves the roundabout on the side
/// the rider must not take.
enum ManeuverMapper {

    typealias Icon = BccuProtocol.TurnIcon

    /// Dash icon for a turn update.
    ///
    /// - Parameter leftHandTraffic: Nepal is `true`. Drives the roundabout icon
    ///   range and the side an unspecified ramp is assumed to be on.
    static func icon(for turn: TurnUpdate, leftHandTraffic: Bool) -> UInt8 {
        // A roundabout with a known exit number is the one case the dash draws
        // precisely: sector artwork for exits 1...16. Prefer it whenever Google
        // or OSRM tells us which exit to take.
        if ManeuverName.isRoundabout(turn.maneuverRaw), turn.roundaboutExit > 0 {
            return Icon.roundabout(exit: turn.roundaboutExit, leftHandTraffic: leftHandTraffic)
        }
        return fallbackIcon(turn.maneuverRaw, leftHandTraffic: leftHandTraffic)
    }

    /// Direction-only icon, used when there is no usable roundabout exit number
    /// and for every non-roundabout maneuver.
    static func fallbackIcon(_ raw: Int, leftHandTraffic: Bool) -> UInt8 {
        // The side an "unspecified" ramp is taken on follows the traffic side:
        // in left-hand traffic you join and leave on the left.
        let rampOn: Icon = leftHandTraffic ? .enterHighwayLeftLane : .enterHighwayRightLane
        let offRampOn: Icon = leftHandTraffic ? .leaveHighwayLeftLane : .leaveHighwayRightLane

        switch raw {
        case 0:  return Icon.unknown.rawValue           // unknown
        case 1:  return Icon.start.rawValue             // depart
        case 2, 3, 4: return Icon.end.rawValue          // destination (+ left/right)
        case 5:  return Icon.goStraight.rawValue        // straight
        case 6:  return Icon.quiteLeft.rawValue         // turnLeft
        case 7:  return Icon.quiteRight.rawValue        // turnRight
        case 8:  return Icon.keepLeft.rawValue          // turnKeepLeft
        case 9:  return Icon.keepRight.rawValue         // turnKeepRight
        case 10: return Icon.lightLeft.rawValue         // turnSlightLeft
        case 11: return Icon.lightRight.rawValue        // turnSlightRight
        case 12: return Icon.heavyLeft.rawValue         // turnSharpLeft
        case 13: return Icon.heavyRight.rawValue        // turnSharpRight

        // A clockwise U-turn begins by turning right, whichever side the
        // country drives on — the SDK is describing the geometry, not the
        // convention, so this needs no leftHandTraffic branch.
        case 14: return Icon.uturnRight.rawValue        // turnUTurnClockwise
        case 15: return Icon.uturnLeft.rawValue         // turnUTurnCounterClockwise

        case 16: return Icon.keepMiddle.rawValue        // mergeUnspecified
        case 17: return Icon.keepLeft.rawValue          // mergeLeft
        case 18: return Icon.keepRight.rawValue         // mergeRight
        case 19: return Icon.keepLeft.rawValue          // forkLeft
        case 20: return Icon.keepRight.rawValue         // forkRight

        // On-ramps: joining a highway.
        case 21: return rampOn.rawValue                             // onRampUnspecified
        case 22, 24, 26, 28: return Icon.enterHighwayLeftLane.rawValue
        case 23, 25, 27, 29: return Icon.enterHighwayRightLane.rawValue
        case 30: return Icon.uturnRight.rawValue                    // onRampUTurnClockwise
        case 31: return Icon.uturnLeft.rawValue                     // onRampUTurnCounterClockwise

        // Off-ramps: leaving a highway.
        case 32: return offRampOn.rawValue                          // offRampUnspecified
        case 33, 35, 37, 39: return Icon.leaveHighwayLeftLane.rawValue
        case 34, 36, 38, 40: return Icon.leaveHighwayRightLane.rawValue
        case 41: return Icon.uturnRight.rawValue                    // offRampUTurnClockwise
        case 42: return Icon.uturnLeft.rawValue                     // offRampUTurnCounterClockwise

        // Roundabouts without a usable exit number: show the direction taken
        // through the roundabout rather than a sector arrow we cannot justify.
        case 43, 44: return Icon.goStraight.rawValue                // roundabout, direction unstated
        case 45, 46: return Icon.goStraight.rawValue                // roundaboutStraight
        case 47, 48: return Icon.quiteLeft.rawValue                 // roundaboutLeft
        case 49, 50: return Icon.quiteRight.rawValue                // roundaboutRight
        case 51, 52: return Icon.lightLeft.rawValue                 // roundaboutSlightLeft
        case 53, 54: return Icon.lightRight.rawValue                // roundaboutSlightRight
        case 55, 56: return Icon.heavyLeft.rawValue                 // roundaboutSharpLeft
        case 57, 58: return Icon.heavyRight.rawValue                // roundaboutSharpRight
        case 59: return Icon.uturnRight.rawValue                    // roundaboutUTurnClockwise
        case 60: return Icon.uturnLeft.rawValue                     // roundaboutUTurnCounterClockwise
        case 61, 62: return Icon.goStraight.rawValue                // roundaboutExit

        case 63, 64: return Icon.ferry.rawValue                     // ferryBoat / ferryTrain
        case 65: return Icon.goStraight.rawValue                    // nameChange

        default: return Icon.unknown.rawValue
        }
    }
}

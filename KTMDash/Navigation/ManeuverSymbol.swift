import SwiftUI

/// SF Symbol for a maneuver, for the phone's own turn card.
///
/// Separate from `ManeuverMapper`, which targets the dash's fixed icon set.
/// The dash has 58 pieces of artwork and no choice about them; the phone has
/// the whole SF Symbol library, so the two tables do not reduce to one.
enum ManeuverSymbol {

    static func name(for turn: TurnUpdate) -> String {
        if ManeuverName.isRoundabout(turn.maneuverRaw) {
            // SF Symbols has roundabout artwork per exit only up to 4; beyond
            // that fall back to the generic one rather than show a wrong exit.
            if turn.roundaboutExit >= 1, turn.roundaboutExit <= 4 {
                return "arrow.triangle.turn.up.right.diamond.fill"
            }
            return "arrow.triangle.turn.up.right.circle.fill"
        }
        return symbol(for: turn.maneuverRaw)
    }

    private static func symbol(for raw: Int) -> String {
        switch raw {
        case 1:  return "location.north.circle.fill"       // depart
        case 2, 3, 4: return "flag.checkered"              // destination
        case 5:  return "arrow.up"                         // straight
        case 6:  return "arrow.turn.up.left"               // turnLeft
        case 7:  return "arrow.turn.up.right"              // turnRight
        case 8:  return "arrow.up.left"                    // keepLeft
        case 9:  return "arrow.up.right"                   // keepRight
        case 10: return "arrow.up.left"                    // slightLeft
        case 11: return "arrow.up.right"                   // slightRight
        case 12: return "arrow.turn.left.down"             // sharpLeft
        case 13: return "arrow.turn.right.down"            // sharpRight
        case 14: return "arrow.uturn.right"                // uTurnClockwise
        case 15: return "arrow.uturn.left"                 // uTurnCounterClockwise
        case 16: return "arrow.merge"                      // mergeUnspecified
        case 17: return "arrow.up.left"                    // mergeLeft
        case 18: return "arrow.up.right"                   // mergeRight
        case 19: return "arrow.up.left"                    // forkLeft
        case 20: return "arrow.up.right"                   // forkRight
        case 21...31: return "arrow.up.right.square"       // on-ramps
        case 32...42: return "arrow.down.right.square"     // off-ramps
        case 63, 64: return "ferry"                        // ferry
        case 65: return "arrow.up"                         // nameChange
        default: return "questionmark.circle"
        }
    }
}

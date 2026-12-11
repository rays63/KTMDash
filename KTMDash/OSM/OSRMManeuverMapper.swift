import Foundation

/// Maps OSRM's (type, modifier) pair onto the same maneuver numbering the
/// Google path uses, so `TurnUpdate` means one thing regardless of provider.
///
/// That matters for Phase 2: the dash icon table is built against this
/// numbering, so it keeps working whichever provider produced the turn.
///
/// OSRM types (from the API docs): turn, new name, depart, arrive, merge,
/// on ramp, off ramp, fork, end of road, continue, roundabout, rotary,
/// roundabout turn, notification, exit roundabout, exit rotary.
/// Modifiers: uturn, sharp right, right, slight right, straight, slight left,
/// left, sharp left.
/// "Types unknown to the client should be handled like the `turn` type."
/// https://project-osrm.org/docs/v5.24.0/api/
enum OSRMManeuverMapper {

    /// Returns the raw maneuver value in the shared numbering.
    static func maneuverRaw(type: String, modifier: String?, leftHandTraffic: Bool) -> Int {
        let m = modifier?.lowercased()

        switch type.lowercased() {
        case "depart":
            return 1                                    // depart
        case "arrive":
            switch m {
            case "left":  return 3                      // destinationLeft
            case "right": return 4                      // destinationRight
            default:      return 2                      // destination
            }
        case "roundabout", "rotary", "roundabout turn":
            // In left-hand traffic roundabouts run clockwise.
            return leftHandTraffic ? 43 : 44
        case "exit roundabout", "exit rotary":
            return leftHandTraffic ? 61 : 62
        case "merge":
            switch m {
            case "left":  return 17
            case "right": return 18
            default:      return 16
            }
        case "on ramp":
            switch m {
            case "left":        return 22
            case "right":       return 23
            case "slight left": return 26
            case "slight right":return 27
            default:            return 21
            }
        case "off ramp":
            switch m {
            case "left":        return 33
            case "right":       return 34
            case "slight left": return 37
            case "slight right":return 38
            default:            return 32
            }
        case "fork":
            switch m {
            case "left", "slight left":   return 19    // forkLeft
            case "right", "slight right": return 20    // forkRight
            default:                      return 5     // straight
            }
        case "continue", "new name", "notification":
            return turnValue(for: m) ?? 5
        default:
            // "turn", "end of road", and anything unknown.
            return turnValue(for: m) ?? 5
        }
    }

    /// Plain turns, shared by several OSRM types.
    private static func turnValue(for modifier: String?) -> Int? {
        switch modifier {
        case "left":         return 6      // turnLeft
        case "right":        return 7      // turnRight
        case "slight left":  return 10     // turnSlightLeft
        case "slight right": return 11     // turnSlightRight
        case "sharp left":   return 12     // turnSharpLeft
        case "sharp right":  return 13     // turnSharpRight
        case "uturn":        return 14     // turnUTurnClockwise
        case "straight":     return 5      // straight
        default:             return nil
        }
    }

    static func isRoundabout(type: String) -> Bool {
        ["roundabout", "rotary", "roundabout turn", "exit roundabout", "exit rotary"]
            .contains(type.lowercased())
    }
}

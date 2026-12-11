import Foundation

/// Names for the 66 `GMSNavigationManeuver` cases (0...65).
///
/// Kept as a plain Int → String table rather than a Swift mirror of the SDK enum
/// so the ride log and the debug panel stay readable, and so this is testable
/// without linking the SDK. Phase 2's dash-icon mapper is a separate table.
///
/// Source of the ordering and spelling:
/// https://developers.google.com/maps/documentation/navigation/ios-sdk/reference/objc/Enums/GMSNavigationManeuver
enum ManeuverName {

    /// Index == raw enum value. Order is load-bearing: do not re-sort.
    static let all: [String] = [
        "unknown",                              // 0
        "depart",                               // 1
        "destination",                          // 2
        "destinationLeft",                      // 3
        "destinationRight",                     // 4
        "straight",                             // 5
        "turnLeft",                             // 6
        "turnRight",                            // 7
        "turnKeepLeft",                         // 8
        "turnKeepRight",                        // 9
        "turnSlightLeft",                       // 10
        "turnSlightRight",                      // 11
        "turnSharpLeft",                        // 12
        "turnSharpRight",                       // 13
        "turnUTurnClockwise",                   // 14
        "turnUTurnCounterClockwise",            // 15
        "mergeUnspecified",                     // 16
        "mergeLeft",                            // 17
        "mergeRight",                           // 18
        "forkLeft",                             // 19
        "forkRight",                            // 20
        "onRampUnspecified",                    // 21
        "onRampLeft",                           // 22
        "onRampRight",                          // 23
        "onRampKeepLeft",                       // 24
        "onRampKeepRight",                      // 25
        "onRampSlightLeft",                     // 26
        "onRampSlightRight",                    // 27
        "onRampSharpLeft",                      // 28
        "onRampSharpRight",                     // 29
        "onRampUTurnClockwise",                 // 30
        "onRampUTurnCounterClockwise",          // 31
        "offRampUnspecified",                   // 32
        "offRampLeft",                          // 33
        "offRampRight",                         // 34
        "offRampKeepLeft",                      // 35
        "offRampKeepRight",                     // 36
        "offRampSlightLeft",                    // 37
        "offRampSlightRight",                   // 38
        "offRampSharpLeft",                     // 39
        "offRampSharpRight",                    // 40
        "offRampUTurnClockwise",                // 41
        "offRampUTurnCounterClockwise",         // 42
        "roundaboutClockwise",                  // 43
        "roundaboutCounterClockwise",           // 44
        "roundaboutStraightClockwise",          // 45
        "roundaboutStraightCounterClockwise",   // 46
        "roundaboutLeftClockwise",              // 47
        "roundaboutLeftCounterClockwise",       // 48
        "roundaboutRightClockwise",             // 49
        "roundaboutRightCounterClockwise",      // 50
        "roundaboutSlightLeftClockwise",        // 51
        "roundaboutSlightLeftCounterClockwise", // 52
        "roundaboutSlightRightClockwise",       // 53
        "roundaboutSlightRightCounterClockwise",// 54
        "roundaboutSharpLeftClockwise",         // 55
        "roundaboutSharpLeftCounterClockwise",  // 56
        "roundaboutSharpRightClockwise",        // 57
        "roundaboutSharpRightCounterClockwise", // 58
        "roundaboutUTurnClockwise",             // 59
        "roundaboutUTurnCounterClockwise",      // 60
        "roundaboutExitClockwise",              // 61
        "roundaboutExitCounterClockwise",       // 62
        "ferryBoat",                            // 63
        "ferryTrain",                           // 64
        "nameChange",                           // 65
    ]

    static func name(for raw: Int) -> String {
        guard all.indices.contains(raw) else { return "unmapped(\(raw))" }
        return all[raw]
    }

    /// True for the 20 roundabout maneuvers (43...62).
    ///
    /// Note for Phase 2: in left-hand traffic (Nepal) roundabouts run *clockwise*,
    /// so Google will emit the `...Clockwise` variants here.
    static func isRoundabout(_ raw: Int) -> Bool { (43...62).contains(raw) }
}

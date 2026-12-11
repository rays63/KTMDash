import XCTest
@testable import KTMDash

final class TurnUpdateTests: XCTestCase {

    // MARK: Model

    func testIdleIsStopped() {
        let turn = TurnUpdate.idle()
        XCTAssertEqual(turn.state, .stopped)
        XCTAssertFalse(turn.hasStep)
        XCTAssertFalse(turn.isRoundabout)
        XCTAssertEqual(turn.roundaboutExit, -1)
    }

    func testEtaIsTimestampPlusRemainingTime() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var turn = TurnUpdate.idle(at: start)
        turn.remainingSec = 600
        XCTAssertEqual(turn.eta.timeIntervalSince1970, start.timeIntervalSince1970 + 600, accuracy: 0.001)
    }

    func testRoundaboutDetectionUsesExitNumber() {
        var turn = TurnUpdate.idle()
        turn.roundaboutExit = -1
        XCTAssertFalse(turn.isRoundabout)
        turn.roundaboutExit = 2
        XCTAssertTrue(turn.isRoundabout)
    }

    func testHasStepOnlyWhenEnroute() {
        var turn = TurnUpdate.idle()
        for state in TurnUpdate.NavState.allCases {
            turn.state = state
            XCTAssertEqual(turn.hasStep, state == .enroute, "\(state)")
        }
    }

    func testNavStateRawValuesMatchSDK() {
        // Must match GMSNavigationNavState exactly, or the mapper silently lies.
        XCTAssertEqual(TurnUpdate.NavState.unknown.rawValue, 0)
        XCTAssertEqual(TurnUpdate.NavState.enroute.rawValue, 1)
        XCTAssertEqual(TurnUpdate.NavState.rerouting.rawValue, 2)
        XCTAssertEqual(TurnUpdate.NavState.stopped.rawValue, 3)
    }

    func testDrivingSideRawValuesMatchSDK() {
        XCTAssertEqual(TurnUpdate.DrivingSide.none.rawValue, 0)
        XCTAssertEqual(TurnUpdate.DrivingSide.left.rawValue, 1)
        XCTAssertEqual(TurnUpdate.DrivingSide.right.rawValue, 2)
    }

    func testRoundTripsThroughJSON() throws {
        var turn = TurnUpdate.idle()
        turn.state = .enroute
        turn.maneuverRaw = 6
        turn.maneuverName = "turnLeft"
        turn.roadName = "Lazimpat Road"
        turn.distanceToStepMeters = 180

        let data = try JSONEncoder().encode(turn)
        let decoded = try JSONDecoder().decode(TurnUpdate.self, from: data)
        XCTAssertEqual(decoded, turn)
    }

    // MARK: Maneuver names

    func testManeuverTableHasAll66Cases() {
        XCTAssertEqual(ManeuverName.all.count, 66, "GMSNavigationManeuver has cases 0...65")
    }

    func testKnownManeuverIndices() {
        XCTAssertEqual(ManeuverName.name(for: 0), "unknown")
        XCTAssertEqual(ManeuverName.name(for: 1), "depart")
        XCTAssertEqual(ManeuverName.name(for: 6), "turnLeft")
        XCTAssertEqual(ManeuverName.name(for: 7), "turnRight")
        XCTAssertEqual(ManeuverName.name(for: 43), "roundaboutClockwise")
        XCTAssertEqual(ManeuverName.name(for: 65), "nameChange")
    }

    func testOutOfRangeManeuverIsLabelledNotCrashing() {
        XCTAssertEqual(ManeuverName.name(for: 999), "unmapped(999)")
        XCTAssertEqual(ManeuverName.name(for: -1), "unmapped(-1)")
    }

    func testRoundaboutRangeIs43To62() {
        for raw in 0..<66 {
            XCTAssertEqual(ManeuverName.isRoundabout(raw), (43...62).contains(raw), "raw \(raw)")
        }
    }

    func testManeuverNamesAreUnique() {
        XCTAssertEqual(Set(ManeuverName.all).count, ManeuverName.all.count)
    }

    // MARK: Formatting

    func testDistanceFormatting() {
        XCTAssertEqual(Format.distance(0), "0 m")
        XCTAssertEqual(Format.distance(180), "180 m")
        XCTAssertEqual(Format.distance(999), "999 m")
        XCTAssertEqual(Format.distance(1500), "1.50 km")
    }

    func testNegativeAndInfiniteDistanceAreSafe() {
        XCTAssertEqual(Format.distance(-1), "—")
        XCTAssertEqual(Format.distance(.infinity), "—")
        XCTAssertEqual(Format.duration(-5), "—")
    }

    func testDurationFormatting() {
        XCTAssertEqual(Format.duration(45), "45s")
        XCTAssertEqual(Format.duration(90), "1m 30s")
        XCTAssertEqual(Format.duration(3700), "1h 1m")
    }
}

import XCTest
@testable import KTMDash

/// Covers the layer where a mistake puts a wrong arrow in front of a rider at
/// a junction. Left-hand traffic is the recurring risk: Kathmandu roundabouts
/// run clockwise and the dash keeps separate icon artwork per traffic side.
final class ManeuverMapperTests: XCTestCase {

    private func turn(_ raw: Int,
                      roundaboutExit: Int = -1,
                      distance: Double = 200,
                      remaining: Double = 3400,
                      road: String = "Test Road") -> TurnUpdate {
        TurnUpdate(state: .enroute,
                   maneuverRaw: raw,
                   maneuverName: ManeuverName.name(for: raw),
                   roadName: road,
                   simpleRoadName: road,
                   instruction: "Instruction",
                   roundaboutExit: roundaboutExit,
                   drivingSide: .left,
                   exitNumber: nil,
                   stepNumber: 1,
                   distanceToStepMeters: distance,
                   timeToStepSec: 20,
                   remainingMeters: remaining,
                   remainingSec: 600,
                   routeChanged: false,
                   timestamp: Date(timeIntervalSince1970: 1_765_000_000))
    }

    // MARK: Every maneuver maps somewhere

    func testEveryManeuverProducesAKnownIcon() {
        for raw in 0..<ManeuverName.all.count {
            let icon = ManeuverMapper.icon(for: turn(raw), leftHandTraffic: true)
            XCTAssertLessThanOrEqual(icon, 57, "maneuver \(raw) produced out-of-range icon \(icon)")
        }
    }

    func testUnmappedManeuverFallsBackToUnknownRatherThanCrashing() {
        XCTAssertEqual(ManeuverMapper.icon(for: turn(999), leftHandTraffic: true),
                       BccuProtocol.TurnIcon.unknown.rawValue)
    }

    // MARK: Plain turns

    func testBasicTurnsPointTheRightWay() {
        let cases: [(Int, BccuProtocol.TurnIcon)] = [
            (1, .start), (2, .end), (5, .goStraight),
            (6, .quiteLeft), (7, .quiteRight),
            (8, .keepLeft), (9, .keepRight),
            (10, .lightLeft), (11, .lightRight),
            (12, .heavyLeft), (13, .heavyRight),
            (63, .ferry), (65, .goStraight),
        ]
        for (raw, expected) in cases {
            XCTAssertEqual(ManeuverMapper.icon(for: turn(raw), leftHandTraffic: true),
                           expected.rawValue,
                           "\(ManeuverName.name(for: raw)) should map to \(expected)")
        }
    }

    func testClockwiseUTurnGoesRightOnBothTrafficSides() {
        // The SDK describes the geometry, not the local convention, so this
        // must not flip with the traffic side.
        for lht in [true, false] {
            XCTAssertEqual(ManeuverMapper.icon(for: turn(14), leftHandTraffic: lht),
                           BccuProtocol.TurnIcon.uturnRight.rawValue)
            XCTAssertEqual(ManeuverMapper.icon(for: turn(15), leftHandTraffic: lht),
                           BccuProtocol.TurnIcon.uturnLeft.rawValue)
        }
    }

    // MARK: Roundabouts — the left-hand-traffic risk

    func testRoundaboutWithExitUsesTheLeftHandTrafficRange() {
        // Left-hand traffic artwork is 42...57 for exits 1...16.
        for exit in 1...8 {
            let icon = ManeuverMapper.icon(for: turn(43, roundaboutExit: exit), leftHandTraffic: true)
            XCTAssertEqual(icon, UInt8(41 + exit))
            XCTAssertTrue((42...57).contains(icon), "exit \(exit) gave \(icon), outside the LHT range")
        }
    }

    func testRoundaboutWithExitUsesTheRightHandTrafficRangeWhenAsked() {
        for exit in 1...8 {
            let icon = ManeuverMapper.icon(for: turn(44, roundaboutExit: exit), leftHandTraffic: false)
            XCTAssertEqual(icon, UInt8(25 + exit))
            XCTAssertTrue((26...41).contains(icon), "exit \(exit) gave \(icon), outside the RHT range")
        }
    }

    func testTheTwoTrafficSidesNeverShareARoundaboutIcon() {
        for exit in 1...16 {
            let left = ManeuverMapper.icon(for: turn(43, roundaboutExit: exit), leftHandTraffic: true)
            let right = ManeuverMapper.icon(for: turn(43, roundaboutExit: exit), leftHandTraffic: false)
            XCTAssertNotEqual(left, right, "exit \(exit) produced the same icon for both traffic sides")
        }
    }

    func testRoundaboutExitIsClampedToTheArtworkThatExists() {
        // The dash has 16 sectors. An exit beyond that must still land in range
        // rather than run off the end of the icon table.
        let icon = ManeuverMapper.icon(for: turn(43, roundaboutExit: 40), leftHandTraffic: true)
        XCTAssertTrue((42...57).contains(icon), "clamped exit gave \(icon)")
    }

    func testRoundaboutWithoutAnExitFallsBackToADirection() {
        // No exit number: a sector arrow would be invented, so show direction.
        XCTAssertEqual(ManeuverMapper.icon(for: turn(47, roundaboutExit: -1), leftHandTraffic: true),
                       BccuProtocol.TurnIcon.quiteLeft.rawValue)
        XCTAssertEqual(ManeuverMapper.icon(for: turn(49, roundaboutExit: 0), leftHandTraffic: true),
                       BccuProtocol.TurnIcon.quiteRight.rawValue)
        XCTAssertEqual(ManeuverMapper.icon(for: turn(45, roundaboutExit: -1), leftHandTraffic: true),
                       BccuProtocol.TurnIcon.goStraight.rawValue)
    }

    // MARK: Ramps follow the traffic side only when unspecified

    func testUnspecifiedRampFollowsTheTrafficSide() {
        XCTAssertEqual(ManeuverMapper.icon(for: turn(21), leftHandTraffic: true),
                       BccuProtocol.TurnIcon.enterHighwayLeftLane.rawValue)
        XCTAssertEqual(ManeuverMapper.icon(for: turn(21), leftHandTraffic: false),
                       BccuProtocol.TurnIcon.enterHighwayRightLane.rawValue)
        XCTAssertEqual(ManeuverMapper.icon(for: turn(32), leftHandTraffic: true),
                       BccuProtocol.TurnIcon.leaveHighwayLeftLane.rawValue)
    }

    func testExplicitRampSideIgnoresTheTrafficSide() {
        // Google said left; left it stays, whatever side the country drives on.
        for lht in [true, false] {
            XCTAssertEqual(ManeuverMapper.icon(for: turn(22), leftHandTraffic: lht),
                           BccuProtocol.TurnIcon.enterHighwayLeftLane.rawValue)
            XCTAssertEqual(ManeuverMapper.icon(for: turn(34), leftHandTraffic: lht),
                           BccuProtocol.TurnIcon.leaveHighwayRightLane.rawValue)
        }
    }
}

/// The slot strings have hard width limits, and the limit is bytes.
final class DashFormatterTests: XCTestCase {

    func testStepDistanceRoundsIntoReadableSteps() {
        XCTAssertEqual(DashFormatter.stepDistance(5), "NOW")
        XCTAssertEqual(DashFormatter.stepDistance(47), "50 m")
        XCTAssertEqual(DashFormatter.stepDistance(212), "200 m")
        XCTAssertEqual(DashFormatter.stepDistance(980), "1000 m")
        XCTAssertEqual(DashFormatter.stepDistance(3440), "3.4 km")
        XCTAssertEqual(DashFormatter.stepDistance(42_000), "42 km")
    }

    func testNegativeAndNonFiniteDistancesDoNotProduceGarbage() {
        XCTAssertEqual(DashFormatter.stepDistance(-1), "--")
        XCTAssertEqual(DashFormatter.stepDistance(.nan), "--")
        XCTAssertEqual(DashFormatter.stepDistance(.infinity), "--")
        XCTAssertEqual(DashFormatter.remainingDistance(-5), "--")
    }

    func testEveryDistanceStringFitsItsSlot() {
        // Walk the whole plausible range rather than spot-check: a slot
        // overflow is rejected by the dash outright.
        for metres in stride(from: 0.0, through: 200_000.0, by: 37.0) {
            let step = DashFormatter.stepDistance(metres)
            XCTAssertLessThanOrEqual(step.utf8.count, BccuProtocol.turnDistanceMax,
                                     "stepDistance(\(metres)) = \(step)")
            let rem = DashFormatter.remainingDistance(metres)
            XCTAssertLessThanOrEqual(rem.utf8.count, BccuProtocol.remainingDistanceMax,
                                     "remainingDistance(\(metres)) = \(rem)")
        }
    }

    func testEtaIsAlways24HourAndFitsTheSlot() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kathmandu")!
        let afternoon = Date(timeIntervalSince1970: 1_765_000_000)
        let eta = DashFormatter.eta(afternoon, calendar: cal)
        XCTAssertEqual(eta.count, 5)
        XCTAssertLessThanOrEqual(eta.utf8.count, BccuProtocol.etaMax)
        XCTAssertTrue(eta.contains(":"))
    }

    func testRoadNameFallsBackRatherThanGoingBlank() {
        var t = TurnUpdate(state: .enroute, maneuverRaw: 6, maneuverName: "turnLeft",
                           roadName: "", simpleRoadName: "",
                           instruction: "Turn left onto the main road",
                           roundaboutExit: -1, drivingSide: .left, exitNumber: nil,
                           stepNumber: 1, distanceToStepMeters: 100, timeToStepSec: 10,
                           remainingMeters: 1000, remainingSec: 120, routeChanged: false,
                           timestamp: Date())
        XCTAssertEqual(DashFormatter.road(t), "Turn left onto the main road")

        // ठमेल — a Devanagari name must romanise, not vanish.
        t.roadName = "\u{0920}\u{092E}\u{0947}\u{0932}"
        XCTAssertEqual(DashFormatter.road(t), "Thamel")
    }
}

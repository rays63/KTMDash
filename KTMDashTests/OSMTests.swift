import CoreLocation
import XCTest
@testable import KTMDash

final class OSMTests: XCTestCase {

    // MARK: Polyline decoding

    /// The canonical example from Google's encoded-polyline documentation,
    /// which OSRM's `polyline` format matches at 1e5 precision.
    func testDecodesReferencePolyline() {
        let points = Polyline.decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@", precision: 1e5)
        XCTAssertEqual(points.count, 3)
        XCTAssertEqual(points[0].latitude, 38.5, accuracy: 0.0001)
        XCTAssertEqual(points[0].longitude, -120.2, accuracy: 0.0001)
        XCTAssertEqual(points[1].latitude, 40.7, accuracy: 0.0001)
        XCTAssertEqual(points[1].longitude, -120.95, accuracy: 0.0001)
        XCTAssertEqual(points[2].latitude, 43.252, accuracy: 0.0001)
        XCTAssertEqual(points[2].longitude, -126.453, accuracy: 0.0001)
    }

    func testEmptyPolylineDecodesToNothing() {
        XCTAssertTrue(Polyline.decode("", precision: 1e6).isEmpty)
    }

    // MARK: Geometry

    func testDistanceIsRoughlyCorrectForAShortHop() {
        // Two points ~1 km apart in Kathmandu.
        let a = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3240)
        let b = CLLocationCoordinate2D(latitude: 27.7262, longitude: 85.3240)
        let d = Geo.distance(a, b)
        XCTAssertEqual(d, 1000, accuracy: 20)
    }

    func testDistanceToSegmentUsesPerpendicularNotEndpoints() {
        // A point beside the middle of a long east-west segment: the
        // perpendicular distance must be far smaller than either endpoint.
        let a = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3200)
        let b = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3400)
        let p = CLLocationCoordinate2D(latitude: 27.7177, longitude: 85.3300)

        let perpendicular = Geo.distanceToSegment(p, a, b)
        XCTAssertLessThan(perpendicular, 100)
        XCTAssertLessThan(perpendicular, Geo.distance(p, a))
        XCTAssertLessThan(perpendicular, Geo.distance(p, b))
    }

    func testPointOnRouteHasNearZeroDeviation() {
        let line = [
            CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3200),
            CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3400),
        ]
        let onRoute = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3300)
        XCTAssertLessThan(Geo.distanceToPolyline(onRoute, line), 5)
    }

    func testOffRoutePointIsDetected() {
        let line = [
            CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3200),
            CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3400),
        ]
        // ~500 m north of the line.
        let off = CLLocationCoordinate2D(latitude: 27.7217, longitude: 85.3300)
        XCTAssertGreaterThan(Geo.distanceToPolyline(off, line), 300)
    }

    // MARK: Maneuver mapping

    func testBasicTurnsMapToSharedNumbering() {
        let l = true
        XCTAssertEqual(OSRMManeuverMapper.maneuverRaw(type: "turn", modifier: "left", leftHandTraffic: l), 6)
        XCTAssertEqual(OSRMManeuverMapper.maneuverRaw(type: "turn", modifier: "right", leftHandTraffic: l), 7)
        XCTAssertEqual(OSRMManeuverMapper.maneuverRaw(type: "turn", modifier: "slight left", leftHandTraffic: l), 10)
        XCTAssertEqual(OSRMManeuverMapper.maneuverRaw(type: "turn", modifier: "sharp right", leftHandTraffic: l), 13)
        XCTAssertEqual(OSRMManeuverMapper.maneuverRaw(type: "depart", modifier: nil, leftHandTraffic: l), 1)
        XCTAssertEqual(OSRMManeuverMapper.maneuverRaw(type: "arrive", modifier: nil, leftHandTraffic: l), 2)
    }

    /// Nepal drives on the left, so roundabouts run clockwise. Getting this
    /// backwards would send the wrong icon to the dash in Phase 2.
    func testRoundaboutDirectionFollowsTrafficSide() {
        let left = OSRMManeuverMapper.maneuverRaw(type: "roundabout", modifier: nil, leftHandTraffic: true)
        let right = OSRMManeuverMapper.maneuverRaw(type: "roundabout", modifier: nil, leftHandTraffic: false)
        XCTAssertEqual(left, 43, "clockwise")
        XCTAssertEqual(right, 44, "counter-clockwise")
        XCTAssertNotEqual(left, right)
    }

    func testEveryMappedValueExistsInTheSharedTable() {
        let types = ["turn", "new name", "depart", "arrive", "merge", "on ramp",
                     "off ramp", "fork", "end of road", "continue", "roundabout",
                     "rotary", "roundabout turn", "notification", "exit roundabout",
                     "exit rotary", "something unknown"]
        let modifiers: [String?] = [nil, "uturn", "sharp right", "right", "slight right",
                                    "straight", "slight left", "left", "sharp left"]
        for type in types {
            for modifier in modifiers {
                for lht in [true, false] {
                    let raw = OSRMManeuverMapper.maneuverRaw(type: type, modifier: modifier, leftHandTraffic: lht)
                    XCTAssertTrue(ManeuverName.all.indices.contains(raw),
                                  "\(type)/\(modifier ?? "nil") produced \(raw), outside the table")
                    XCTAssertFalse(ManeuverName.name(for: raw).hasPrefix("unmapped"))
                }
            }
        }
    }

    func testUnknownTypeFallsBackLikeATurn() {
        // The OSRM docs: "Types unknown to the client should be handled like
        // the `turn` type."
        XCTAssertEqual(OSRMManeuverMapper.maneuverRaw(type: "brand new thing", modifier: "left", leftHandTraffic: true),
                       OSRMManeuverMapper.maneuverRaw(type: "turn", modifier: "left", leftHandTraffic: true))
    }

    func testRoundaboutDetection() {
        XCTAssertTrue(OSRMManeuverMapper.isRoundabout(type: "roundabout"))
        XCTAssertTrue(OSRMManeuverMapper.isRoundabout(type: "exit rotary"))
        XCTAssertFalse(OSRMManeuverMapper.isRoundabout(type: "turn"))
    }

    // MARK: Instructions

    func testRoundaboutInstructionNamesTheExit() {
        let step = RouteStep(maneuverType: "roundabout", modifier: nil, name: "Ring Road",
                             exit: 3, drivingSide: "left", distanceMeters: 120,
                             durationSeconds: 20,
                             location: CLLocationCoordinate2D(latitude: 27.7, longitude: 85.3),
                             polyline: [])
        XCTAssertTrue(step.instruction.contains("exit 3"), step.instruction)
        XCTAssertTrue(step.instruction.contains("Ring Road"), step.instruction)
    }

    func testTurnInstructionNamesTheRoad() {
        let step = RouteStep(maneuverType: "turn", modifier: "left", name: "Lazimpat Road",
                             exit: -1, drivingSide: "left", distanceMeters: 200,
                             durationSeconds: 30,
                             location: CLLocationCoordinate2D(latitude: 27.7, longitude: 85.3),
                             polyline: [])
        XCTAssertEqual(step.instruction, "Turn left onto Lazimpat Road")
    }

    func testArriveInstruction() {
        let step = RouteStep(maneuverType: "arrive", modifier: nil, name: "", exit: -1,
                             drivingSide: nil, distanceMeters: 0, durationSeconds: 0,
                             location: CLLocationCoordinate2D(latitude: 27.7, longitude: 85.3),
                             polyline: [])
        XCTAssertEqual(step.instruction, "Arrive at your destination")
    }
}

// MARK: - Dash text rendering

/// The dash font has no Devanagari glyphs — confirmed on the bike, where a
/// 64-byte Devanagari write to 0707 returned `write ok` and displayed nothing.
/// Road names from OSRM in Kathmandu are Devanagari, so they must be romanised
/// and must fit a byte budget, not a character count.
final class DashTextTests: XCTestCase {

    func testDevanagariIsRomanisedNotBlanked() {
        // लाजिम्पाट सडक — "Lazimpat Road".
        let input = "\u{0932}\u{093E}\u{091C}\u{093F}\u{092E}\u{094D}\u{092A}\u{093E}\u{091F} \u{0938}\u{0921}\u{0915}"
        let out = BccuProtocol.asciiClean(input)
        XCTAssertFalse(out.isEmpty, "Devanagari must not clean away to nothing")
        XCTAssertTrue(out.allSatisfy { $0.isASCII }, "result must be ASCII, got \(out)")
        XCTAssertTrue(out.lowercased().contains("jim"), "expected a romanisation of लाजिम्पाट, got \(out)")
    }

    func testAsciiTextIsUnchanged() {
        XCTAssertEqual(BccuProtocol.asciiClean("Maharajgunj Ring Road"), "Maharajgunj Ring Road")
    }

    func testTruncationRespectsByteBudgetNotCharacterCount() {
        // 13 Devanagari characters is 37 UTF-8 bytes: under a 16-character
        // limit but over a 16-byte slot. This overflow made the dash reject
        // every write to 0706 with "The value's length is invalid".
        let input = "\u{0932}\u{093E}\u{091C}\u{093F}\u{092E}\u{094D}\u{092A}\u{093E}\u{091F} \u{0938}\u{0921}\u{0915}"
        for maxLen in [BccuProtocol.turnDistanceMax, BccuProtocol.turnInfoMax, BccuProtocol.turnRoadMax] {
            let out = BccuProtocol.elipse(input, maxLen)
            XCTAssertLessThanOrEqual(out.utf8.count, maxLen,
                                     "slot of \(maxLen) got \(out.utf8.count) bytes")
        }
    }

    func testLabelPayloadFitsTheSlot() {
        let input = "\u{0932}\u{093E}\u{091C}\u{093F}\u{092E}\u{094D}\u{092A}\u{093E}\u{091F} \u{0938}\u{0921}\u{0915}"
        let payload = BccuProtocol.labelPayload(input, maxLen: BccuProtocol.turnInfoMax)
        // One visibility byte plus the text.
        XCTAssertLessThanOrEqual(payload.count, BccuProtocol.turnInfoMax + 1)
    }

    func testFinalSchwaIsDropped() {
        // ठमेल -> "Thamel", not ICU's raw "thamela".
        XCTAssertEqual(BccuProtocol.asciiClean("\u{0920}\u{092E}\u{0947}\u{0932}"), "Thamel")
        // कान्तिपथ -> "Kantipath".
        XCTAssertEqual(BccuProtocol.asciiClean("\u{0915}\u{093E}\u{0928}\u{094D}\u{0924}\u{093F}\u{092A}\u{0925}"), "Kantipath")
    }

    func testNgDigraphSurvives() {
        // रिङ रोड is Ring Road; stripping the diacritic alone gives "Rin Rod".
        let out = BccuProtocol.asciiClean("\u{0930}\u{093F}\u{0919} \u{0930}\u{094B}\u{0921}")
        XCTAssertTrue(out.lowercased().hasPrefix("ring"), "expected a 'ring' prefix, got \(out)")
    }

    func testEnglishNamesAreNotMangledBySchwaDeletion() {
        // A genuine English name must not have letters removed: "Kalanki" and
        // "Tesla" both end in a vowel that is not an inherent schwa.
        XCTAssertEqual(BccuProtocol.asciiClean("Kalanki Chowk"), "Kalanki Chowk")
        XCTAssertEqual(BccuProtocol.asciiClean("Patan Durbar Square"), "Patan Durbar Square")
    }

    func testCleanedRoadNameFitsAfterRomanisation() {
        let input = "\u{0932}\u{093E}\u{091C}\u{093F}\u{092E}\u{094D}\u{092A}\u{093E}\u{091F} \u{0938}\u{0921}\u{0915}"
        let cleaned = BccuProtocol.asciiClean(input)
        let fitted = BccuProtocol.elipse(cleaned, BccuProtocol.turnRoadMax)
        XCTAssertLessThanOrEqual(fitted.utf8.count, BccuProtocol.turnRoadMax)
        XCTAssertFalse(fitted.trimmingCharacters(in: .whitespaces).isEmpty)
    }
}

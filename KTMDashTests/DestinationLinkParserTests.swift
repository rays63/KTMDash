import XCTest
@testable import KTMDash

final class DestinationLinkParserTests: XCTestCase {

    // MARK: lat,lng

    func testParsesPlainLatLng() throws {
        let destination = try DestinationLinkParser.parse("27.7172,85.3240")
        XCTAssertEqual(destination.source, .coordinate)
        XCTAssertEqual(destination.latitude ?? 0, 27.7172, accuracy: 0.00001)
        XCTAssertEqual(destination.longitude ?? 0, 85.3240, accuracy: 0.00001)
    }

    func testParsesLatLngWithSpaces() throws {
        let destination = try DestinationLinkParser.parse("  27.7172 ,  85.3240  ")
        XCTAssertEqual(destination.latitude ?? 0, 27.7172, accuracy: 0.00001)
    }

    func testParsesNegativeCoordinates() throws {
        let destination = try DestinationLinkParser.parse("-33.8688,151.2093")
        XCTAssertEqual(destination.latitude ?? 0, -33.8688, accuracy: 0.00001)
        XCTAssertEqual(destination.longitude ?? 0, 151.2093, accuracy: 0.00001)
    }

    func testRejectsOutOfRangeLatitude() {
        XCTAssertNil(DestinationLinkParser.parseLatLng("91.0,85.0"))
    }

    func testRejectsOutOfRangeLongitude() {
        XCTAssertNil(DestinationLinkParser.parseLatLng("27.0,181.0"))
    }

    func testRejectsNonCoordinateText() {
        XCTAssertNil(DestinationLinkParser.parseLatLng("Thamel, Kathmandu"))
    }

    func testEmptyInputThrows() {
        XCTAssertThrowsError(try DestinationLinkParser.parse("   ")) { error in
            XCTAssertEqual(error as? DestinationLinkParser.ParseError, .empty)
        }
    }

    func testGarbageThrowsUnrecognised() {
        XCTAssertThrowsError(try DestinationLinkParser.parse("not a place at all")) { error in
            XCTAssertEqual(error as? DestinationLinkParser.ParseError, .unrecognised)
        }
    }

    // MARK: Maps URLs

    func testParsesPinCoordinatesFromDataSegment() throws {
        // !3d/!4d is the resolved pin and must win over the @ viewport centre.
        let url = "https://www.google.com/maps/place/Thamel/@27.7000,85.3000,15z/data=!4m5!3m4!1s0x0:0x0!8m2!3d27.7154!4d85.3123"
        let destination = try DestinationLinkParser.parse(url)
        XCTAssertEqual(destination.latitude ?? 0, 27.7154, accuracy: 0.00001)
        XCTAssertEqual(destination.longitude ?? 0, 85.3123, accuracy: 0.00001)
    }

    func testFallsBackToAtViewportCoordinates() throws {
        let url = "https://www.google.com/maps/@27.7172,85.3240,15z"
        let destination = try DestinationLinkParser.parse(url)
        XCTAssertEqual(destination.latitude ?? 0, 27.7172, accuracy: 0.00001)
    }

    func testParsesQueryCoordinates() throws {
        let url = "https://www.google.com/maps/search/?api=1&query=27.7172,85.3240"
        let destination = try DestinationLinkParser.parse(url)
        XCTAssertEqual(destination.longitude ?? 0, 85.3240, accuracy: 0.00001)
    }

    func testParsesDirectionsDestinationCoordinates() throws {
        let url = "https://www.google.com/maps/dir/?api=1&destination=27.6710,85.4298"
        let destination = try DestinationLinkParser.parse(url)
        XCTAssertEqual(destination.latitude ?? 0, 27.6710, accuracy: 0.00001)
    }

    func testParsesPlaceIDQueryItem() throws {
        let url = "https://www.google.com/maps/search/?api=1&query=Thamel&query_place_id=ChIJ8weV6jsZ6zkRPFjM1ZmQHHM"
        let destination = try DestinationLinkParser.parse(url)
        XCTAssertEqual(destination.source, .placeID)
        XCTAssertEqual(destination.placeID, "ChIJ8weV6jsZ6zkRPFjM1ZmQHHM")
    }

    func testParsesPlaceIDPrefixForm() throws {
        let url = "https://www.google.com/maps/dir/?api=1&destination=Thamel&destination_place_id=ChIJAbCd1234"
        let destination = try DestinationLinkParser.parse(url)
        XCTAssertEqual(destination.placeID, "ChIJAbCd1234")
    }

    func testExtractsNameAsLabel() throws {
        let url = "https://www.google.com/maps/place/Bhatbhateni+Supermarket/@27.7352,85.3330,17z/data=!3d27.7352!4d85.3330"
        let destination = try DestinationLinkParser.parse(url)
        XCTAssertEqual(destination.label, "Bhatbhateni Supermarket")
    }

    func testExtractsURLFromSharedText() throws {
        let shared = "Check this out https://www.google.com/maps/@27.7172,85.3240,15z see you there"
        let destination = try DestinationLinkParser.parse(shared)
        XCTAssertEqual(destination.latitude ?? 0, 27.7172, accuracy: 0.00001)
    }

    // MARK: Short links

    func testShortLinkIsFlaggedForRedirect() {
        let url = DestinationLinkParser.needsRedirect("https://maps.app.goo.gl/AbCdEfGh123")
        XCTAssertNotNil(url, "maps.app.goo.gl links carry no coordinates and must be followed")
        XCTAssertEqual(url?.host, "maps.app.goo.gl")
    }

    func testFullLinkIsNotFlaggedForRedirect() {
        let url = DestinationLinkParser.needsRedirect("https://www.google.com/maps/@27.7172,85.3240,15z")
        XCTAssertNil(url, "a link that already parses must not trigger a network round trip")
    }

    func testPlainCoordinatesAreNotFlaggedForRedirect() {
        XCTAssertNil(DestinationLinkParser.needsRedirect("27.7172,85.3240"))
    }
}

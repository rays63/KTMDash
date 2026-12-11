import XCTest
@testable import KTMDash

/// Guards the one rule that must never regress: the API key is never exposed
/// through the status string that the UI and the ride log are allowed to print.
final class SecretsTests: XCTestCase {

    func testRedactedStatusNeverContainsTheKey() {
        let status = Secrets.redactedStatus
        if let key = Secrets.googleMapsAPIKey, !key.isEmpty {
            XCTAssertFalse(status.contains(key), "redactedStatus must never contain the API key")
        }
        XCTAssertFalse(status.isEmpty)
    }

    func testStateIsConsistentWithKeyAvailability() {
        switch Secrets.state {
        case .present:
            XCTAssertNotNil(Secrets.googleMapsAPIKey)
        case .missing, .placeholder:
            XCTAssertNil(Secrets.googleMapsAPIKey)
        }
    }
}

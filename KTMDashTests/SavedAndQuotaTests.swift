import CoreLocation
import XCTest
@testable import KTMDash

/// Home and Work.
@MainActor
final class SavedPlacesTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "SavedPlacesTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testStartsEmpty() {
        let saved = SavedPlaces(store: defaults)
        XCTAssertFalse(saved.isSet(.home))
        XCTAssertFalse(saved.isSet(.work))
        XCTAssertNil(saved[.home])
    }

    /// The point of the whole store: what is kept is the Place ID and our own
    /// word for the slot, never Google's name for the place. Google's terms let
    /// us hold a Place ID indefinitely; they do not say that about the name.
    func testSavingKeepsThePlaceIDAndReplacesGooglesName() {
        let saved = SavedPlaces(store: defaults)
        saved.save(.place(id: "ChIJ_test_place", label: "Lajimpat Sadak"), to: .home)

        let home = saved[.home]
        XCTAssertEqual(home?.placeID, "ChIJ_test_place")
        XCTAssertEqual(home?.label, "Home")
        XCTAssertNotEqual(home?.label, "Lajimpat Sadak")
    }

    func testCoordinateDestinationsSurviveTheRelabel() {
        let saved = SavedPlaces(store: defaults)
        let point = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3240)
        saved.save(.point(point, label: "Somewhere"), to: .work)

        XCTAssertEqual(saved[.work]?.label, "Work")
        XCTAssertEqual(saved[.work]?.coordinate?.latitude ?? 0, 27.7172, accuracy: 0.00001)
        XCTAssertEqual(saved[.work]?.coordinate?.longitude ?? 0, 85.3240, accuracy: 0.00001)
    }

    func testSlotsAreIndependent() {
        let saved = SavedPlaces(store: defaults)
        saved.save(.place(id: "home_id", label: "A"), to: .home)
        saved.save(.place(id: "work_id", label: "B"), to: .work)

        XCTAssertEqual(saved[.home]?.placeID, "home_id")
        XCTAssertEqual(saved[.work]?.placeID, "work_id")

        saved.clear(.home)
        XCTAssertNil(saved[.home])
        XCTAssertEqual(saved[.work]?.placeID, "work_id", "clearing one slot must not touch the other")
    }

    func testSavingTwiceReplacesRatherThanStacking() {
        let saved = SavedPlaces(store: defaults)
        saved.save(.place(id: "first", label: "A"), to: .home)
        saved.save(.place(id: "second", label: "B"), to: .home)
        XCTAssertEqual(saved[.home]?.placeID, "second")
    }

    func testSurvivesARelaunch() {
        let first = SavedPlaces(store: defaults)
        first.save(.place(id: "persisted", label: "A"), to: .home)

        let second = SavedPlaces(store: defaults)
        XCTAssertEqual(second[.home]?.placeID, "persisted")
        XCTAssertEqual(second[.home]?.label, "Home")
    }

    /// A saved place has to be usable as a destination or the tile is a lie.
    func testSavedPlaceStillProducesAWaypoint() {
        let saved = SavedPlaces(store: defaults)
        saved.save(.place(id: "ChIJ_waypoint", label: "A"), to: .home)
        XCTAssertNotNil(saved[.home]?.waypoint())
    }
}

/// The free-tier counter.
@MainActor
final class QuotaMeterTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "QuotaMeterTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testStartsAtZeroWithTheFullAllowance() {
        let meter = QuotaMeter(store: defaults)
        XCTAssertEqual(meter.used(.navigation), 0)
        XCTAssertEqual(meter.remaining(.navigation), 1_000)
        XCTAssertEqual(meter.remaining(.autocomplete), 10_000)
        XCTAssertEqual(meter.fraction(.navigation), 0)
    }

    /// The published caps, as of December 2026. If Google moves them this test
    /// is where the app finds out.
    func testCapsMatchGooglesPublishedFreeTiers() {
        XCTAssertEqual(QuotaMeter.Meter.navigation.freeCap, 1_000,
                       "Navigation Request is an Enterprise SKU: 1,000 free a month")
        XCTAssertEqual(QuotaMeter.Meter.autocomplete.freeCap, 10_000,
                       "Autocomplete per-request is an Essentials SKU: 10,000 free a month")
    }

    func testRecordingMovesOneMeterOnly() {
        let meter = QuotaMeter(store: defaults)
        meter.record(.navigation)
        meter.record(.navigation)
        XCTAssertEqual(meter.used(.navigation), 2)
        XCTAssertEqual(meter.remaining(.navigation), 998)
        XCTAssertEqual(meter.used(.autocomplete), 0, "search must not move when a route is started")
    }

    func testRemainingNeverGoesNegativeAndTheBarStaysInRange() {
        let meter = QuotaMeter(store: defaults)
        meter.record(.navigation, count: 1_500)
        XCTAssertEqual(meter.used(.navigation), 1_500)
        XCTAssertEqual(meter.remaining(.navigation), 0, "over the cap reads as nothing left, not a negative")
        XCTAssertEqual(meter.fraction(.navigation), 1, "the bar must clamp at full")
    }

    func testCountsSurviveARelaunch() {
        let first = QuotaMeter(store: defaults)
        first.record(.autocomplete, count: 7)

        let second = QuotaMeter(store: defaults)
        XCTAssertEqual(second.used(.autocomplete), 7)
    }

    /// A stored count from an earlier month must not be shown as this month's.
    func testCountsFromAnEarlierMonthAreDiscarded() {
        defaults.set(["navigation": 900], forKey: "quota.counts")
        defaults.set("1999-01", forKey: "quota.month")

        let meter = QuotaMeter(store: defaults)
        XCTAssertEqual(meter.used(.navigation), 0, "last month's usage is not this month's")
        XCTAssertEqual(meter.remaining(.navigation), 1_000)
        XCTAssertNotEqual(meter.month, "1999-01")
    }

    func testResetClearsEveryMeter() {
        let meter = QuotaMeter(store: defaults)
        meter.record(.navigation, count: 5)
        meter.record(.autocomplete, count: 5)
        meter.reset()
        XCTAssertEqual(meter.used(.navigation), 0)
        XCTAssertEqual(meter.used(.autocomplete), 0)
    }

    func testResetDateIsTheStartOfNextMonth()throws {
        let meter = QuotaMeter(store: defaults)
        let reset = try XCTUnwrap(meter.resetsOn)
        XCTAssertGreaterThan(reset, .now)

        let parts = Calendar.current.dateComponents([.day, .hour, .minute], from: reset)
        XCTAssertEqual(parts.day, 1, "the cap rolls over on the first of the month")
        XCTAssertEqual(parts.hour, 0)
        XCTAssertEqual(parts.minute, 0)
    }
}

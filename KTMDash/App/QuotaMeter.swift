import Foundation

/// How much of Google's monthly free allowance this app has spent.
///
/// **This is our own tally, not Google's.** Google Maps Platform has no API that
/// reports remaining free quota to a client holding an API key — usage lives in
/// the Cloud console, behind OAuth. So KTMDash counts the billable calls it
/// makes and compares them against the published free caps. That is accurate
/// for this app's own traffic, which is the only traffic on Ray's key, but it
/// is an estimate and the console is the source of truth.
///
/// Three deliberate choices:
///
/// - Navigation is counted **when the request is sent**, not when a route comes
///   back. A route that fails may still be billed; over-counting is the safer
///   direction for a number that exists to stop a surprise bill.
/// - Re-routes and traffic updates are **not** counted. Google: "There are no
///   additional charges to start turn-by-turn guidance for a route."
/// - The map is not counted at all. Maps SDK for iOS without a map ID bills
///   under Mobile Native Dynamic Maps, which is unlimited at no cost. KTMDash
///   sets no map ID; if one is ever added this stops being free.
///
/// Caps verified December 2026:
/// https://developers.google.com/maps/billing-and-pricing/pricing
/// https://developers.google.com/maps/billing-and-pricing/overview
@MainActor
final class QuotaMeter: ObservableObject {

    static let shared = QuotaMeter()

    enum Meter: String, CaseIterable, Identifiable {
        case navigation
        case autocomplete

        var id: String { rawValue }

        var title: String {
            switch self {
            case .navigation:   return "Navigation"
            case .autocomplete: return "Search"
            }
        }

        /// What one unit actually is, so the number means something.
        var unit: String {
            switch self {
            case .navigation:   return "routes started"
            case .autocomplete: return "lookups"
            }
        }

        /// Free events per month, per billing account, across all projects.
        var freeCap: Int {
            switch self {
            // "Navigation Request" is an Enterprise SKU: 1,000 free a month,
            // then $25 per 1,000.
            case .navigation:   return 1_000
            // KTMDash never calls Place Details, so autocomplete sessions never
            // close and every lookup bills under the per-request Essentials
            // SKU: 10,000 free a month. (A session that *is* closed by a Place
            // Details call bills under Autocomplete Session Usage, which is
            // unlimited and free — see PlacesService for why we don't.)
            case .autocomplete: return 10_000
            }
        }
    }

    /// Counts for the month named by `month`.
    @Published private(set) var counts: [String: Int] = [:]
    /// The month those counts belong to, as "2026-12".
    @Published private(set) var month: String = ""

    private let store: UserDefaults
    private let countsKey = "quota.counts"
    private let monthKey = "quota.month"

    /// Usage that happened before this counter existed.
    ///
    /// The counter started at zero on the morning of 15 December 2026, by which
    /// point December's allowance had already been partly spent on four days of
    /// building and testing. Without this the panel would have claimed a full
    /// 1,000 routes left for the rest of the month, which is a comfortable lie
    /// and exactly the kind this panel exists to avoid.
    ///
    /// It is a value rather than a constant inside the type so that the type
    /// stays testable: left to a hard-coded month, every test of an empty
    /// counter would pass or fail depending on what day it ran.
    struct Backfill {
        /// The month this describes, as "2026-12". Applied in no other month,
        /// so it expires by itself.
        let month: String
        let counts: [String: Int]

        /// Read off the Cloud console's Maps Platform Metrics page on
        /// 15 December 2026: Navigation SDK 14 requests, Places API (New) 42.
        ///
        /// The 50 requests on the legacy Places API SKU shown alongside them
        /// are deliberately not included: nothing in KTMDash knowingly calls
        /// legacy Places, it is a different SKU with its own cap, and guessing
        /// it into this number would make the figure less true, not more.
        static let december2026 = Backfill(month: "2026-12",
                                           counts: ["navigation": 14, "autocomplete": 42])
    }

    private let backfill: Backfill?

    init(store: UserDefaults = .standard, backfill: Backfill? = .december2026) {
        self.store = store
        self.backfill = backfill
        month = store.string(forKey: monthKey) ?? Self.monthKey(for: .now)
        counts = store.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
        rollOverIfNeeded()
        applyBackfillOnce()
    }

    /// Adds the pre-counter usage, at most once, and only in its own month.
    private func applyBackfillOnce() {
        guard let backfill, month == backfill.month else { return }
        let flag = "quota.backfill.\(backfill.month)"
        guard !store.bool(forKey: flag) else { return }
        for (meter, value) in backfill.counts {
            counts[meter, default: 0] += value
        }
        store.set(true, forKey: flag)
        persist()
    }

    // MARK: Reading

    func used(_ meter: Meter) -> Int {
        counts[meter.rawValue] ?? 0
    }

    func remaining(_ meter: Meter) -> Int {
        max(0, meter.freeCap - used(meter))
    }

    /// 0...1, clamped, for the bar.
    func fraction(_ meter: Meter) -> Double {
        guard meter.freeCap > 0 else { return 0 }
        return min(1, Double(used(meter)) / Double(meter.freeCap))
    }

    /// When the current count resets. Google's caps reset monthly; this is the
    /// start of next month in the device's own calendar, which can be a few
    /// hours off Google's billing clock.
    var resetsOn: Date? {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .month, for: .now)?.start
        return start.flatMap { calendar.date(byAdding: .month, value: 1, to: $0) }
    }

    // MARK: Writing

    func record(_ meter: Meter, count: Int = 1) {
        rollOverIfNeeded()
        counts[meter.rawValue, default: 0] += count
        persist()
        RideLog.shared.log(.app, "quota", [
            "meter": meter.rawValue,
            "used": String(used(meter)),
            "cap": String(meter.freeCap),
        ])
    }

    /// Only for when the console and this disagree and the console wins.
    func reset() {
        counts = [:]
        month = Self.monthKey(for: .now)
        persist()
    }

    // MARK: Month boundary

    private func rollOverIfNeeded() {
        let current = Self.monthKey(for: .now)
        guard current != month else { return }
        month = current
        counts = [:]
        persist()
    }

    private func persist() {
        store.set(counts, forKey: countsKey)
        store.set(month, forKey: monthKey)
    }

    private static func monthKey(for date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }
}

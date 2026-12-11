import Foundation

/// Display formatting for the debug panel and the ride log.
///
/// Phase 2 adds a separate dash formatter with the stepped rounding the TFT
/// expects (5 m below 50 m, and so on). This one shows raw-ish values on
/// purpose: Phase 1 is for reading what Google actually sent.
enum Format {

    static func distance(_ meters: Double, metric: Bool = true) -> String {
        guard meters.isFinite, meters >= 0 else { return "—" }
        if metric {
            if meters < 1000 { return "\(Int(meters.rounded())) m" }
            return String(format: "%.2f km", meters / 1000)
        }
        let feet = meters * 3.28084
        if feet < 1000 { return "\(Int(feet.rounded())) ft" }
        return String(format: "%.2f mi", meters / 1609.344)
    }

    static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "—" }
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m \(s)s" }
        return "\(s)s"
    }

    static func seconds(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        return value < 10 ? String(format: "%.1f s", value) : "\(Int(value.rounded())) s"
    }

    static func clock(_ date: Date) -> String {
        clockFormatter.string(from: date)
    }

    private static let clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()

    static func logTime(_ date: Date) -> String {
        logFormatter.string(from: date)
    }

    private static let logFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
}

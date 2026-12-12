import Foundation

/// Turns a `TurnUpdate` into the five short strings the dash slots take.
///
/// Two constraints shape everything here, both learned from the bike rather
/// than from documentation:
///
/// 1. The slots are tiny — 8 characters for distance, ETA and remaining, 32 for
///    the road name — and the limit is a *byte* budget, so a romanised name is
///    the only kind that fits predictably.
/// 2. Every change is an encrypted BLE write. Writing "197 m", "196 m", "195 m"
///    as the bike rolls would saturate the link for no gain a rider could read
///    at speed, so distances are rounded into steps that only change when the
///    displayed text would actually change.
enum DashFormatter {

    /// Stepped distance-to-turn, matching how a rider reads the gap closing:
    /// fine detail up close, coarse further out.
    ///
    /// Under 10 m reads "NOW" — at that range the number is behind the rider's
    /// reaction time and the instruction is simply "here".
    static func stepDistance(_ meters: Double) -> String {
        guard meters.isFinite, meters >= 0 else { return "--" }
        switch meters {
        case ..<10:    return "NOW"
        case ..<100:   return "\(Int((meters / 10).rounded()) * 10) m"
        case ..<1000:  return "\(Int((meters / 50).rounded()) * 50) m"
        case ..<10000: return String(format: "%.1f km", (meters / 100).rounded() / 10)
        default:       return "\(Int((meters / 1000).rounded())) km"
        }
    }

    /// Remaining distance to the destination. Coarser than the step distance:
    /// nobody needs 10-metre precision on a 12 km journey.
    static func remainingDistance(_ meters: Double) -> String {
        guard meters.isFinite, meters >= 0 else { return "--" }
        if meters < 1000 { return "\(Int((meters / 50).rounded()) * 50) m" }
        if meters < 10000 { return String(format: "%.1f km", (meters / 100).rounded() / 10) }
        return "\(Int((meters / 1000).rounded())) km"
    }

    /// Arrival clock time, forced to 24-hour so it always fits 8 characters.
    /// A locale that uses "3:42 PM" would be truncated to "3:42 PM" at best and
    /// "3:42 P..." at worst, so the locale is pinned rather than inherited.
    static func eta(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        guard let h = c.hour, let m = c.minute else { return "--:--" }
        return String(format: "%02d:%02d", h, m)
    }

    /// Road name for the 32-character slot.
    ///
    /// Prefers the full name and lets `asciiClean` romanise it; falls back to
    /// the provider's simple name, then to the instruction text, so the slot is
    /// never blank while a turn is live.
    static func road(_ turn: TurnUpdate) -> String {
        for candidate in [turn.roadName, turn.simpleRoadName, turn.instruction] {
            let cleaned = BccuProtocol.asciiClean(candidate)
            if !cleaned.trimmingCharacters(in: .whitespaces).isEmpty { return cleaned }
        }
        return ""
    }

    /// The whole centre view for one turn.
    static func guidance(for turn: TurnUpdate,
                         leftHandTraffic: Bool,
                         now: Date = Date()) -> DashGuidance {
        DashGuidance(
            icon: ManeuverMapper.icon(for: turn, leftHandTraffic: leftHandTraffic),
            distance: stepDistance(turn.distanceToStepMeters),
            road: road(turn),
            eta: eta(turn.eta),
            remaining: remainingDistance(turn.remainingMeters)
        )
    }
}

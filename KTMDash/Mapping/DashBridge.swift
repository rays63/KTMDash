import Combine
import Foundation

/// Carries turn updates from whichever provider is active onto the dash.
///
/// Sits deliberately between the navigation layer and `BikeConnection` so that
/// neither knows about the other: navigation publishes `TurnUpdate`, the bike
/// takes `DashGuidance`, and the translation and the rate limiting live here.
///
/// Rate limiting matters more than it looks. The Google feed arrives about once
/// a second and the OSM engine fires on every location fix, but each change is
/// an encrypted BLE write over a link that also carries the dash's own traffic.
/// `BikeConnection.show` already skips slots whose text is unchanged, so the
/// stepped formatting upstream does most of the work; this adds a floor on how
/// often anything is sent at all.
@MainActor
final class DashBridge: ObservableObject {

    /// How much of the feed actually reached the dash. Surfaced in the debug
    /// panel: a bridge that is silently dropping everything should be visible,
    /// not something the rider discovers at a junction.
    @Published private(set) var sentCount = 0
    @Published private(set) var droppedCount = 0
    @Published private(set) var lastSent: DashGuidance?
    @Published private(set) var lastSentAt: Date?

    /// Minimum gap between writes. One per second matches the feed's own
    /// cadence; anything faster is the same turn re-described.
    private let minInterval: TimeInterval = 1.0

    private let bike: BikeConnection
    private let settings: AppSettings
    private var lastGuidance: DashGuidance?
    private var lastWriteAt: Date?

    init(bike: BikeConnection, settings: AppSettings) {
        self.bike = bike
        self.settings = settings
    }

    /// Push one turn to the dash, subject to deduplication and the rate floor.
    func send(_ turn: TurnUpdate, now: Date = Date()) {
        guard bike.isAuthenticated else { droppedCount += 1; return }

        // Nothing to guide with: blank the centre view rather than leave a
        // stale turn sitting on the screen.
        guard turn.hasStep else {
            clear()
            return
        }

        let guidance = DashFormatter.guidance(for: turn,
                                              leftHandTraffic: settings.leftHandTraffic,
                                              now: now)

        // Identical text would be dropped slot-by-slot downstream anyway; stop
        // it here so the counters tell the truth about what was sent.
        if guidance == lastGuidance { droppedCount += 1; return }

        // The rate floor must never delay the thing a rider most needs: a turn
        // that has just changed, or one that is imminent.
        let iconChanged = guidance.icon != lastGuidance?.icon
        let imminent = turn.distanceToStepMeters < 150
        if !iconChanged, !imminent, let last = lastWriteAt,
           now.timeIntervalSince(last) < minInterval {
            droppedCount += 1
            return
        }

        bike.show(guidance)
        lastGuidance = guidance
        lastWriteAt = now
        lastSent = guidance
        lastSentAt = now
        sentCount += 1
    }

    /// Blank the dash and forget what was on it, so the next turn is always
    /// written even if it happens to match the last one sent.
    func clear() {
        guard lastGuidance != nil else { return }
        bike.show(nil)
        lastGuidance = nil
        lastSent = nil
    }

    /// A one-off message in the dash's banner slot.
    func banner(_ text: String, icon: BccuProtocol.NotificationIcon) {
        guard bike.isAuthenticated else { return }
        bike.showBanner(text, icon: icon)
    }

    func resetCounters() {
        sentCount = 0
        droppedCount = 0
    }
}

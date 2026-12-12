import SwiftUI

/// Live readout of every `TurnUpdate` field, plus feed health and GPS accuracy.
/// This is the point of Phase 1 — it is meant to be read, photographed and
/// compared against the ride log.
struct DebugPanel: View {

    let turn: TurnUpdate
    let phase: NavigationService.Phase
    let feedCount: Int
    let secondsSinceFeed: Double?
    let longestGapSec: Double
    let gpsAccuracy: Double?
    /// Phase 2: what actually reached the dash. nil when there is no bridge
    /// (previews and the Phase 1 panel), so the section simply does not show.
    var dash: DashBridge? = nil

    var body: some View {
        VStack(spacing: 10) {
            stateHeader

            Panel("Turn") {
                VStack(spacing: 6) {
                    DebugRow("maneuver", "\(turn.maneuverName) (\(turn.maneuverRaw))")
                    DebugRow("road", turn.roadName.isEmpty ? "—" : turn.roadName)
                    DebugRow("simple road", turn.simpleRoadName.isEmpty ? "—" : turn.simpleRoadName)
                    DebugRow("instruction", turn.instruction.isEmpty ? "—" : turn.instruction)
                    DebugRow("roundabout exit", turn.isRoundabout ? "\(turn.roundaboutExit)" : "-1")
                    DebugRow("driving side", String(describing: turn.drivingSide))
                    DebugRow("exit number", turn.exitNumber ?? "—")
                    DebugRow("step number", "\(turn.stepNumber)")
                }
            }

            Panel("Distances") {
                VStack(spacing: 6) {
                    DebugRow("to step", Format.distance(turn.distanceToStepMeters))
                    DebugRow("time to step", Format.duration(turn.timeToStepSec))
                    DebugRow("remaining", Format.distance(turn.remainingMeters))
                    DebugRow("remaining time", Format.duration(turn.remainingSec))
                    DebugRow("eta", Format.clock(turn.eta))
                }
            }

            Panel("Feed health") {
                VStack(spacing: 6) {
                    DebugRow("updates", "\(feedCount)")
                    DebugRow("since last", secondsSinceFeed.map { Format.seconds($0) } ?? "—",
                             tint: feedTint)
                    DebugRow("longest gap", longestGapSec > 0 ? Format.seconds(longestGapSec) : "—",
                             tint: longestGapSec > 10 ? Theme.warn : Theme.primaryText)
                    DebugRow("route changed", turn.routeChanged ? "YES" : "no")
                    DebugRow("gps accuracy", gpsAccuracy.map { "±\(Int($0.rounded())) m" } ?? "—",
                             tint: gpsTint)
                }
            }

            if let dash { dashPanel(dash) }
        }
    }

    /// What the dash is actually being shown.
    ///
    /// The point of this is attribution: when a turn does not appear on the
    /// bike, this says whether it was never sent, sent and dropped as a
    /// duplicate, or sent and ignored by the dash.
    private func dashPanel(_ dash: DashBridge) -> some View {
        Panel("Dash") {
            VStack(spacing: 6) {
                DebugRow("sent", "\(dash.sentCount)")
                DebugRow("dropped", "\(dash.droppedCount)",
                         tint: dash.sentCount == 0 && dash.droppedCount > 0 ? Theme.warn : Theme.primaryText)
                DebugRow("icon", dash.lastSent.map { "\($0.icon)" } ?? "—")
                DebugRow("distance", dash.lastSent?.distance ?? "—")
                DebugRow("road", dash.lastSent?.road ?? "—")
                DebugRow("eta", dash.lastSent?.eta ?? "—")
                DebugRow("remaining", dash.lastSent?.remaining ?? "—")
            }
        }
    }

    // MARK: Pieces

    private var stateHeader: some View {
        HStack {
            Text(stateText)
                .font(.system(size: 20, weight: .heavy, design: .monospaced))
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(stateColour)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Spacer()
        }
    }

    private var stateText: String {
        switch phase {
        case .idle:    return "IDLE"
        case .routing: return "ROUTING"
        case .arrived: return "ARRIVED"
        case .failed:  return "FAILED"
        case .guiding:
            // While guiding, a turn that still says "stopped" means no update
            // has landed yet; say so rather than claiming the ride has ended.
            return turn.state == .stopped ? "GUIDING" : turn.state.label
        }
    }

    private var stateColour: Color {
        switch phase {
        case .idle:    return Theme.secondaryText
        case .routing: return Theme.warn
        case .arrived: return Theme.ok
        case .failed:  return Theme.danger
        case .guiding: return turn.state == .rerouting ? Theme.warn : Theme.ok
        }
    }

    /// Visible when guiding but no feed update has arrived yet.
    private var awaitingFirstFix: Bool {
        if case .guiding = phase { return turn.state == .stopped }
        return false
    }

    /// Red once the feed has been silent long enough to matter on a bike.
    private var feedTint: Color {
        guard let s = secondsSinceFeed else { return Theme.secondaryText }
        if s > 10 { return Theme.danger }
        if s > 3 { return Theme.warn }
        return Theme.ok
    }

    private var gpsTint: Color {
        guard let a = gpsAccuracy else { return Theme.secondaryText }
        if a > 50 { return Theme.danger }
        if a > 15 { return Theme.warn }
        return Theme.ok
    }
}

/// One monospaced label/value line.
struct DebugRow: View {
    let label: String
    let value: String
    var tint: Color = Theme.primaryText

    init(_ label: String, _ value: String, tint: Color = Theme.primaryText) {
        self.label = label
        self.value = value
        self.tint = tint
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(Theme.readout(13))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 118, alignment: .leading)
            Text(value)
                .font(Theme.readout(14))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
    }
}

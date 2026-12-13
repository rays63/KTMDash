import SwiftUI

/// The rider-facing turn display.
///
/// Sized to be read in one glance rather than studied: one arrow, one distance,
/// one road name. Everything secondary — ETA, remaining distance, remaining
/// time — sits on a single quieter row beneath.
///
/// The phone normally rides in a pocket, so this is what gets looked at when
/// stopped or mounted, not something to read at speed. That is why it favours
/// legibility over density and shows no debug values at all.
struct TurnCard: View {

    let turn: TurnUpdate
    let isGuiding: Bool
    let destination: String?
    /// Tapped when there is nowhere to go yet. Without it the idle card told
    /// the rider to use the Search tab and gave them nothing to press.
    var onChooseDestination: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            if isGuiding, turn.hasStep {
                guidanceBody
            } else {
                idleBody
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, Theme.gutter)
        // Orange edge only while a turn is actually live, so the card reads as
        // armed at a glance rather than always looking the same.
        .angularCard(active: isGuiding && turn.hasStep, cut: 18)
    }

    // MARK: Guiding

    private var guidanceBody: some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 18) {
                // The arrow sits in its own chamfered well: at 56pt against a
                // flat card it floated, and the frame gives the eye a target.
                Image(systemName: ManeuverSymbol.name(for: turn))
                    .font(.system(size: 50, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 86, height: 86)
                    .background { AngularShape(cut: 20).fill(Theme.accent.opacity(0.12)) }
                    .overlay { AngularShape(cut: 20).strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1) }
                    // A changed arrow is the single most important change on
                    // this screen, so it is the one thing that animates.
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 2) {
                    Text(DashFormatter.stepDistance(turn.distanceToStepMeters))
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)

                    if turn.isRoundabout {
                        Text("Exit \(turn.roundaboutExit)")
                            .font(.system(size: 13, weight: .bold))
                            .tracking(1.2)
                            .textCase(.uppercase)
                            .foregroundStyle(Theme.accent)
                    }
                }
                Spacer(minLength: 0)
            }

            if !roadName.isEmpty {
                Text(roadName)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)

            HStack(spacing: 0) {
                stat("Arrive", DashFormatter.eta(turn.eta))
                divider
                stat("Left", DashFormatter.remainingDistance(turn.remainingMeters))
                divider
                stat("Time", Format.duration(turn.remainingSec))
            }
        }
    }

    /// Prefer the full road name; fall back to the instruction so the card is
    /// never blank while a turn is live.
    private var roadName: String {
        for candidate in [turn.roadName, turn.simpleRoadName, turn.instruction] {
            let trimmed = candidate.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 28)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(label).captionLabel(10)
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Not guiding

    /// Shown when a destination is set but guidance has not produced a step
    /// yet. There is no "nothing chosen" state here: the search bar above
    /// already asks the question, so this card is simply not shown then.
    private var idleBody: some View {
        VStack(spacing: 10) {
            GlyphTile(size: 52) {
                Image(systemName: "location.north.fill")
                    .font(.system(size: 22, weight: .bold))
            }

            Text(destination ?? "Destination")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Theme.primaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)

            Text(isGuiding ? "Finding your position…" : "Ready — press start")
                .captionLabel(11)
        }
        .frame(maxWidth: .infinity)
    }
}

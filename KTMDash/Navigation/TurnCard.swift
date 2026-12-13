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
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
    }

    // MARK: Guiding

    private var guidanceBody: some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 18) {
                Image(systemName: ManeuverSymbol.name(for: turn))
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 76)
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
                        Text("exit \(turn.roundaboutExit)")
                            .font(Theme.label(15))
                            .foregroundStyle(Theme.accent)
                    }
                }
                Spacer(minLength: 0)
            }

            if !roadName.isEmpty {
                Text(roadName)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider().overlay(Theme.separator)

            HStack(spacing: 0) {
                stat("ARRIVE", DashFormatter.eta(turn.eta))
                stat("LEFT", DashFormatter.remainingDistance(turn.remainingMeters))
                stat("TIME", Format.duration(turn.remainingSec))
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

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(Theme.label(11))
                .foregroundStyle(Theme.secondaryText)
                .tracking(0.8)
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Not guiding

    private var idleBody: some View {
        VStack(spacing: 10) {
            if let destination {
                Image(systemName: "location.north.circle.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Theme.accent)

                Text(destination)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)

                Text(isGuiding ? "Finding your position…" : "Ready — press START")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondaryText)
            } else {
                Text("Where to?")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.primaryText)

                Button {
                    onChooseDestination?()
                } label: {
                    Label("Choose a destination", systemImage: "magnifyingglass")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
    }
}

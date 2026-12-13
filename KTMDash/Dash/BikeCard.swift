import SwiftUI

/// The bike, at the top of the Bike tab.
///
/// The artwork is KTM's own MY26 200 Duke press photograph, supplied by Ray.
/// It is their copyright: fine here because this build lives on one phone and
/// is never published, and not something to carry into anything distributed.
/// See THIRD_PARTY_NOTICES.md.
///
/// What the card has that a brochure cannot: the live state of this particular
/// dash, and the identity read off it over BLE.
struct BikeCard: View {

    @EnvironmentObject private var bike: BikeConnection

    private let profile = BikeProfile.duke200

    var body: some View {
        VStack(spacing: 0) {
            header
            artwork
            connectAction
            Divider().overlay(Theme.separator).padding(.horizontal, Theme.gutter)
            specs
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.corner)
                .stroke(bike.isAuthenticated ? Theme.accent.opacity(0.6) : Theme.separator,
                        lineWidth: 1)
        )
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "helmet")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(Theme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(bike.nickname ?? profile.modelName)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text(statusLine)
                    .font(.system(size: 13))
                    .foregroundStyle(statusTint)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)

            Circle()
                .fill(statusTint)
                .frame(width: 10, height: 10)
        }
        .padding(Theme.gutter)
    }

    private var statusLine: String {
        if bike.isAuthenticated { return "Connected" + (bike.bikeName.map { " · \($0)" } ?? "") }
        switch bike.state {
        case .connecting:   return "Connecting…"
        case .handshaking:  return "Pairing with the dash…"
        case .scanning:     return "Looking for your bike…"
        default:            return "Tap to connect via Bluetooth"
        }
    }

    private var statusTint: Color {
        if bike.isAuthenticated { return Theme.ok }
        switch bike.state {
        case .connecting, .handshaking, .scanning: return Theme.warn
        default: return Theme.secondaryText
        }
    }

    // MARK: Artwork

    private var artwork: some View {
        ZStack {
            // Black, not the orange gradient it had: the artwork is a dark
            // illustration and the gradient washed it out. Black also hides
            // any imperfection left at the edge of the cut-out background.
            RoundedRectangle(cornerRadius: Theme.corner)
                .fill(Color.black)
            // The source is a 1000x1000 square with a wide transparent margin,
            // so fitting it to the card's height leaves the bike small and
            // floating. Filling the width and clipping crops only that margin.
            Image("Duke200")
                .resizable()
                .scaledToFill()
                // Dimmed until the dash is live, so the card itself carries the
                // connection state rather than relying on the status dot alone.
                .opacity(bike.isAuthenticated ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.25), value: bike.isAuthenticated)
        }
        .frame(height: 170)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
        .padding(.horizontal, Theme.gutter)
    }

    // MARK: Connect

    @ViewBuilder
    private var connectAction: some View {
        if bike.isAuthenticated {
            Button("Disconnect") { bike.disconnect() }
                .buttonStyle(SecondaryButtonStyle())
                .padding(Theme.gutter)
        } else if bike.state == .scanning {
            Button("Stop looking") { bike.stopScan() }
                .buttonStyle(SecondaryButtonStyle())
                .padding(Theme.gutter)
        } else {
            Button {
                // Reconnect to the remembered dash if there is one; otherwise
                // scan. A rider should not have to know which case they are in.
                bike.reconnectSaved()
                bike.startScan()
            } label: {
                Label("CONNECT NOW", systemImage: "wave.3.right")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(Theme.gutter)
        }
    }

    // MARK: Specs

    private var specs: some View {
        HStack(spacing: 0) {
            ForEach(profile.headline, id: \.0) { label, value in
                VStack(spacing: 3) {
                    Text(label)
                        .font(Theme.label(10))
                        .foregroundStyle(Theme.secondaryText)
                        .tracking(0.8)
                    Text(value)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
    }
}

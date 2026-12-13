import SwiftUI

/// The bike, at the top of the Bike tab.
///
/// The artwork is Ray's own stylised 200 Duke illustration with its background
/// cut out. See THIRD_PARTY_NOTICES.md for the artwork note.
///
/// Laid out the way RideConnect lays out its hero: an outer dark card carrying
/// the identity and state, wrapped around an orange-edged inner panel that
/// holds the machine itself. The orange frame is the point — it is what makes
/// this read as the bike rather than as one more settings group.
///
/// What the card has that a brochure cannot: the live state of this particular
/// dash, and the identity read off it over BLE.
struct BikeCard: View {

    @EnvironmentObject private var bike: BikeConnection

    private let profile = BikeProfile.duke200

    var body: some View {
        VStack(spacing: 0) {
            header
            hero
        }
        .padding(.bottom, Theme.gutter)
        .angularCard(cut: 18)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            GlyphTile(size: 46, active: bike.isAuthenticated) {
                Image("KTMMark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(bike.nickname ?? profile.modelName)
                    .font(.system(size: 21, weight: .heavy))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(statusLine)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)

            StatusPill(text: statusWord, tint: statusTint)
        }
        .padding(Theme.gutter)
    }

    /// Kept short on purpose: the pill beside it takes a third of the row, so
    /// anything longer than about twenty characters was truncated mid-word.
    private var statusLine: String {
        if bike.isAuthenticated {
            return bike.bikeName ?? "Dash linked"
        }
        switch bike.state {
        case .connecting:   return "Connecting…"
        case .handshaking:  return "Pairing with the dash…"
        case .scanning:     return "Looking for your bike…"
        case .bluetoothOff: return "Turn Bluetooth on"
        case .unauthorized: return "Bluetooth not permitted"
        default:            return "Tap connect to pair"
        }
    }

    private var statusWord: String {
        if bike.isAuthenticated { return "Connected" }
        switch bike.state {
        case .connecting, .handshaking: return "Pairing"
        case .scanning:                 return "Scanning"
        case .bluetoothOff:             return "BT off"
        default:                        return "Disconnected"
        }
    }

    private var statusTint: Color {
        if bike.isAuthenticated { return Theme.ok }
        switch bike.state {
        case .connecting, .handshaking, .scanning: return Theme.warn
        case .bluetoothOff, .unauthorized:         return Theme.danger
        default:                                   return Theme.danger
        }
    }

    // MARK: Hero

    /// Artwork, the one action, and the spec row — inside a single orange frame.
    private var hero: some View {
        VStack(spacing: 0) {
            artwork
            connectAction
            Rectangle()
                .fill(Theme.accent.opacity(0.25))
                .frame(height: 1)
                .padding(.horizontal, 14)
            specs
        }
        .background {
            AngularShape(cut: 18).fill(
                LinearGradient(colors: [Theme.accent.opacity(0.14), Color.black.opacity(0.4)],
                               startPoint: .top, endPoint: .bottom))
        }
        .overlay {
            AngularShape(cut: 18)
                .strokeBorder(bike.isAuthenticated ? Theme.accent : Theme.accent.opacity(0.55),
                              lineWidth: 1.5)
        }
        .padding(.horizontal, Theme.gutter)
    }

    private var artwork: some View {
        ZStack {
            // Black, not the orange gradient it had: the artwork is a dark
            // illustration and the gradient washed it out. Black also hides
            // any imperfection left at the edge of the cut-out background.
            Color.black
            // The source has a wide transparent margin, so fitting it to the
            // card's height leaves the bike small and floating. Filling the
            // width and clipping crops only that margin.
            Image("Duke200")
                .resizable()
                .scaledToFill()
                // Dimmed until the dash is live, so the card itself carries the
                // connection state rather than relying on the status pill alone.
                .opacity(bike.isAuthenticated ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.25), value: bike.isAuthenticated)
        }
        .frame(height: 170)
        .angularClip(cut: 16, corners: [.topTrailing])
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    // MARK: Connect

    @ViewBuilder
    private var connectAction: some View {
        Group {
            if bike.isAuthenticated {
                Button("Disconnect") { bike.disconnect() }
                    .buttonStyle(GhostButtonStyle(tint: Theme.secondaryText))
            } else if bike.state == .scanning {
                Button("Stop looking") { bike.stopScan() }
                    .buttonStyle(GhostButtonStyle(tint: Theme.warn))
            } else {
                Button {
                    // Reconnect to the remembered dash if there is one;
                    // otherwise scan. A rider should not have to know which
                    // case they are in.
                    bike.reconnectSaved()
                    bike.startScan()
                } label: {
                    Label("Connect now", systemImage: "wave.3.right")
                }
                .buttonStyle(GhostButtonStyle())
            }
        }
        .padding(14)
    }

    // MARK: Specs

    private var specs: some View {
        HStack(spacing: 0) {
            ForEach(Array(profile.headline.enumerated()), id: \.element.0) { index, spec in
                if index > 0 {
                    Rectangle()
                        .fill(Theme.accent.opacity(0.2))
                        .frame(width: 1, height: 30)
                }
                VStack(spacing: 3) {
                    Text(spec.0).captionLabel(9)
                    Text(spec.1)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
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

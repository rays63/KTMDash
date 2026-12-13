import SwiftUI

/// Read-only bike diagnostics.
///
/// Everything here is discovery and reads. KTMDash never writes to an unknown
/// characteristic — the only writes it ever makes are the byte-confirmed
/// navigation display slots on service 0700.
struct BikeDataScreen: View {

    @EnvironmentObject private var bike: BikeConnection
    @EnvironmentObject private var settings: AppSettings
    @State private var confirmForget = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Theme.gutter) {
                        BikeCard()
                        connectionPanel

                        if bike.state == .authenticated || !bike.gattTable.isEmpty {
                            // KTMDash: the parked-only symbol test. Only offered
                            // on an authenticated session, because every control
                            // on it writes straight to the dash.
                            if bike.isAuthenticated {
                                NavigationLink {
                                    DashTestScreen()
                                } label: {
                                    Text("Dash symbol test")
                                        .frame(maxWidth: .infinity, minHeight: Theme.minTouchTarget)
                                }
                                .buttonStyle(PrimaryButtonStyle())
                            }
                            capabilitiesPanel
                            telemetryPanel
                            if !bike.deviceInfo.isEmpty { deviceInfoPanel }
                            buttonsPanel
                            if settings.showDebug { gattPanel }
                            forgetBikeButton
                        } else {
                            ErrorBanner(level: .info,
                                        title: "Not connected",
                                        message: "Connect to the dash to read what it exposes. Make sure the KTM Connect app is not connected to the bike at the same time.")
                        }
                    }
                    .padding(Theme.gutter)
                }
            }
            .angularTitle("Bike data")
            .toolbar {
                // Export right here: the dash work happens away from a Mac.
                ToolbarItem(placement: .topBarTrailing) {
                    if let url = RideLog.allLogs().first {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
    }

    // MARK: Panels

    private var connectionPanel: some View {
        Panel("Connection detail") {
            VStack(spacing: 10) {
                StatusRow(label: "State", value: stateText, state: stateTint)
                StatusRow(label: "Bike", value: bike.displayName ?? "—")
                if let vin = bike.vin {
                    StatusRow(label: "VIN", value: vin)
                }

                // The handshake experiments that used to live here - full GATT
                // scan, write-without-response, reply delay - are gone. They
                // existed to diagnose a handshake that now works, and a wrong
                // setting among them silently breaks the dash link. Nothing a
                // rider needs, and three ways to break it by accident.

                HStack(spacing: 10) {
                    if bike.isAuthenticated {
                        Button("Disconnect") { bike.disconnect() }
                            .buttonStyle(SecondaryButtonStyle())
                    } else if bike.state == .scanning {
                        Button("Stop scan") { bike.stopScan() }
                            .buttonStyle(SecondaryButtonStyle())
                    } else {
                        Button("Scan for dash") { bike.startScan() }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                }

                if !bike.discovered.isEmpty, !bike.isAuthenticated {
                    ForEach(bike.discovered) { device in
                        Button {
                            bike.connect(to: device.id)
                        } label: {
                            HStack {
                                // The KTM mark for anything that smells like
                                // the bike; a plain radio glyph for the rest.
                                Group {
                                    if device.looksLikeBike {
                                        Image("KTMMark")
                                            .renderingMode(.template)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 26, height: 14)
                                    } else {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                    }
                                }
                                .foregroundStyle(device.looksLikeBike ? Theme.accent : Theme.secondaryText)
                                Text(device.name)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(Theme.primaryText)
                                Spacer()
                                Text("\(device.rssi) dBm")
                                    .font(Theme.readout(12))
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            .frame(minHeight: Theme.minTouchTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    /// Clearing the key pool means re-pairing with the dash at the bike, which
    /// is not something to discover after a mis-tap. It was a full-width
    /// secondary button in the middle of the screen, the same size and weight
    /// as Disconnect. Now it is small, last on the page, and asks first.
    private var forgetBikeButton: some View {
        Button(role: .destructive) {
            confirmForget = true
        } label: {
            Text("Forget bike and clear keys")
                .font(.system(size: 14))
                .foregroundStyle(Theme.danger.opacity(0.85))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.top, 8)
        .confirmationDialog("Forget this bike?",
                            isPresented: $confirmForget,
                            titleVisibility: .visible) {
            Button("Forget bike", role: .destructive) { bike.forgetBike() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The stored key pool is deleted. You will have to confirm the pairing on the dash again, at the bike.")
        }
    }

    private var capabilitiesPanel: some View {
        Panel("What this dash exposes") {
            VStack(spacing: 8) {
                Text(bike.capabilities.generationLabel)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                CapabilityRow("Navigation (0700)", bike.capabilities.hasLegacyNav)
                CapabilityRow("Telemetry / PRPC (0600)", bike.capabilities.hasPrpcTelemetry)
                CapabilityRow("Handlebar buttons (0100)", bike.capabilities.hasRemoteControl)
                CapabilityRow("Base / VIN (0000)", bike.capabilities.hasBaseService)
                CapabilityRow("Device Information (180A)", bike.capabilities.hasDeviceInfo)
                CapabilityRow("Undocumented 0200", bike.capabilities.hasMystery0200)
                CapabilityRow("Undocumented 0300", bike.capabilities.hasMystery0300)
            }
        }
    }

    private var telemetryPanel: some View {
        Panel("Telemetry") {
            VStack(alignment: .leading, spacing: 8) {
                Text(bike.capabilities.telemetryVerdict)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Text("The signal schema — 64 datapoints including RPM, gear, fuel level and range, odometer, coolant and oil temperature, lean angle, wheel speeds and TPMS — is documented. Reading it off the bike is not solved.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var deviceInfoPanel: some View {
        Panel("Device information") {
            VStack(spacing: 8) {
                ForEach(bike.deviceInfo.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                    StatusRow(label: key, value: value)
                }
            }
        }
    }

    private var buttonsPanel: some View {
        Panel("Handlebar buttons") {
            HStack(spacing: 10) {
                ForEach(BccuProtocol.HandlebarButton.allCases, id: \.self) { button in
                    let pressed = bike.lastButtons.contains(button)
                    Text(String(describing: button).uppercased())
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.9)
                        .foregroundStyle(pressed ? .black : Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background { AngularShape(cut: 8).fill(pressed ? Theme.accent : Theme.surfaceRaised) }
                        .overlay { AngularShape(cut: 8).strokeBorder(pressed ? .clear : Theme.hairline, lineWidth: 1) }
                }
            }
        }
    }

    private var gattPanel: some View {
        Panel("GATT dump (read-only)") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(bike.gattTable) { service in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(service.knownName.map { "\(short(service.id))  \($0)" } ?? short(service.id))
                            .font(Theme.readout(13))
                            .foregroundStyle(Theme.accent)
                        ForEach(service.characteristics) { c in
                            HStack(spacing: 8) {
                                Text(short(c.id))
                                    .font(Theme.readout(12))
                                    .foregroundStyle(Theme.primaryText)
                                    .frame(width: 48, alignment: .leading)
                                Text(c.propertyList)
                                    .font(Theme.readout(12))
                                    .foregroundStyle(Theme.warn)
                                    .frame(width: 70, alignment: .leading)
                                Text(c.knownName ?? "")
                                    .font(Theme.readout(11))
                                    .foregroundStyle(Theme.secondaryText)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Helpers

    private func short(_ uuidString: String) -> String {
        let parts = uuidString.uppercased().split(separator: "-")
        if parts.count == 5, let s = parts.dropFirst().first { return String(s) }
        return uuidString.uppercased()
    }

    private var stateText: String {
        switch bike.state {
        case .bluetoothOff:  return "Bluetooth off"
        case .unauthorized:  return "Bluetooth not permitted"
        case .idle:          return "idle"
        case .scanning:      return "scanning"
        case .connecting:    return "connecting"
        case .handshaking:   return "handshaking"
        case .authenticated: return "connected"
        }
    }

    private var stateTint: StatusRow.State {
        switch bike.state {
        case .authenticated:               return .ok
        case .bluetoothOff, .unauthorized: return .bad
        case .idle:                        return .neutral
        default:                           return .warn
        }
    }
}

struct CapabilityRow: View {
    let label: String
    let present: Bool

    init(_ label: String, _ present: Bool) {
        self.label = label
        self.present = present
    }

    var body: some View {
        HStack {
            Image(systemName: present ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(present ? Theme.ok : Theme.secondaryText)
            Text(label)
                .font(.system(size: 15))
                .foregroundStyle(present ? Theme.primaryText : Theme.secondaryText)
            Spacer()
        }
        .frame(minHeight: 30)
    }
}

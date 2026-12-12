import SwiftUI

/// Read-only bike diagnostics.
///
/// Everything here is discovery and reads. KTMDash never writes to an unknown
/// characteristic — the only writes it ever makes are the byte-confirmed
/// navigation display slots on service 0700.
struct BikeDataScreen: View {

    @EnvironmentObject private var bike: BikeConnection

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Theme.gutter) {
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
                            gattPanel
                        } else {
                            ErrorBanner(level: .info,
                                        title: "Not connected",
                                        message: "Connect to the dash to read what it exposes. Make sure the KTM Connect app is not connected to the bike at the same time.")
                        }
                    }
                    .padding(Theme.gutter)
                }
            }
            .navigationTitle("Bike data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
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
        Panel("Connection") {
            VStack(spacing: 10) {
                StatusRow(label: "State", value: stateText, state: stateTint)
                StatusRow(label: "Bike", value: bike.displayName ?? "—")
                if let vin = bike.vin {
                    StatusRow(label: "VIN", value: vin)
                }

                // Pairing experiments: the handshake has never completed against
                // a real dash, so both of these need to be changeable at the bike.
                Toggle("Full GATT scan", isOn: $bike.fullGattScan)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.primaryText)
                    .tint(Theme.accent)
                Text("Off matches KTMNav exactly (services 0700 and 0100 only). On discovers every service for the dump, but adds traffic during the handshake.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Toggle("Write without response", isOn: $bike.useWriteWithoutResponse)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.primaryText)
                    .tint(Theme.accent)

                Text(bike.useWriteWithoutResponse
                     ? "Auth reply sent as write-without-response."
                     : "Auth reply sent as write-with-response (the default both reference apps use).")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Picker("Reply delay", selection: $bike.authReplyDelayMs) {
                    Text("0 ms").tag(0)
                    Text("50").tag(50)
                    Text("150").tag(150)
                    Text("400").tag(400)
                }
                .pickerStyle(.segmented)
                Text("Delay before answering the dash's nonce.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button("Forget bike and clear keys") {
                    bike.forgetBike()
                }
                .buttonStyle(SecondaryButtonStyle())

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
                                Image(systemName: device.looksLikeBike ? "bicycle" : "dot.radiowaves.left.and.right")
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
                        .font(Theme.label(12))
                        .foregroundStyle(pressed ? .black : Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(pressed ? Theme.accent : Theme.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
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

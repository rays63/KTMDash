import GoogleNavigation
import SwiftUI

struct SettingsScreen: View {

    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings
    @State private var showLicences = false
    @StateObject private var quota = QuotaMeter.shared

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Theme.gutter) {
                        Panel("Navigation provider") {
                            VStack(alignment: .leading, spacing: 10) {
                                AngularSegmented(selection: $settings.provider,
                                                 options: AppSettings.Provider.allCases,
                                                 title: \.label)
                                    .accessibilityLabel("Navigation provider")

                                Text(settings.provider.detail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)

                                if settings.provider == .osm {
                                    Text("Nominatim forbids type-ahead search, so OSM search runs when you submit. Map data © OpenStreetMap contributors, ODbL.")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.secondaryText)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }

                        Panel("Riding") {
                            VStack(spacing: 4) {
                                Toggle("Voice guidance", isOn: $settings.voiceGuidance)
                                    .onChange(of: settings.voiceGuidance) { _, _ in
                                        env.navigation.applyVoiceSetting()
                                    }
                                Divider().overlay(Theme.separator)
                                Toggle("Left-hand traffic", isOn: $settings.leftHandTraffic)
                                Text("Nepal drives on the left. This picks the roundabout icon range the dash draws: getting it wrong puts the arrow on the side you must not take.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Divider().overlay(Theme.separator)
                                Toggle("Show map on Ride screen", isOn: $settings.showMap)
                                Divider().overlay(Theme.separator)
                                Toggle("Show diagnostics", isOn: $settings.showDebug)
                                Text("The engineering readouts on the Ride screen: turn fields, feed health and what was last written to the dash. Off by default; useful when something is wrong at the roadside.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Divider().overlay(Theme.separator)
                                AngularSegmented(selection: $settings.units,
                                                 options: AppSettings.Units.allCases,
                                                 title: \.label)
                                    .accessibilityLabel("Units")
                            }
                            .tint(Theme.accent)
                            .foregroundStyle(Theme.primaryText)
                        }

                        Panel("Status") {
                            VStack(spacing: 8) {
                                StatusRow(label: "API key", value: Secrets.redactedStatus,
                                          state: Secrets.state == .present ? .ok : .warn)
                                StatusRow(label: "SDK init",
                                          value: ServicesBootstrap.result.isReady ? "ready" : "not ready",
                                          state: ServicesBootstrap.result.isReady ? .ok : .bad)
                                StatusRow(label: "Google terms",
                                          value: env.terms.state == .accepted ? "accepted" : "not accepted",
                                          state: env.terms.state == .accepted ? .ok : .warn)
                                StatusRow(label: "Location",
                                          value: String(describing: env.location.status),
                                          state: env.location.status == .always ? .ok : .warn)
                                StatusRow(label: "Nav SDK",
                                          value: ServicesBootstrap.result.isReady ? ServicesBootstrap.navSDKVersion : "—")
                            }
                        }

                        quotaPanel

                        NavigationLink {
                            LogScreen(isPushed: true)
                        } label: {
                            HStack {
                                Label("Ride log", systemImage: "list.bullet.rectangle")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.primaryText)
                            .padding(.horizontal, Theme.gutter)
                            .frame(height: Theme.minTouchTarget)
                            .frame(maxWidth: .infinity)
                            .angularCard(cut: 10)
                        }

                        if env.terms.state != .accepted {
                            Button("Review Google terms") { env.terms.presentIfNeeded() }
                                .buttonStyle(SecondaryButtonStyle())
                        }

                        Button("Open-source licences") { showLicences = true }
                            .buttonStyle(SecondaryButtonStyle())

                        Text("KTMDash is a personal build. Not affiliated with KTM.\nDo not connect the KTM Connect app to the bike at the same time.")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondaryText)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }
                    .padding(Theme.gutter)
                }
            }
            .angularTitle("Settings")
            .sheet(isPresented: $showLicences) { LicenceSheet() }
        }
    }

    // MARK: Google free tier

    /// What is left of Google's monthly free allowance.
    ///
    /// Counted here, not fetched: Google has no API that tells a client holding
    /// an API key how much quota it has left — usage lives in the Cloud console
    /// behind OAuth. So this is KTMDash's own tally of the billable calls it
    /// made, which is exact for this app and blind to anything else using the
    /// same key. The panel says so rather than implying it came from Google.
    private var quotaPanel: some View {
        Panel("Google free tier") {
            VStack(spacing: 14) {
                ForEach(Array(QuotaMeter.Meter.allCases.enumerated()), id: \.element) { index, meter in
                    if index > 0 {
                        Rectangle().fill(Theme.hairline).frame(height: 1)
                    }
                    quotaRow(meter)
                }

                Rectangle().fill(Theme.hairline).frame(height: 1)

                HStack {
                    Text("Map").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                    Spacer()
                    Text("Unlimited, free")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ok)
                }
                Text("Maps SDK for iOS without a map ID is free with no cap. KTMDash sets no map ID.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle().fill(Theme.hairline).frame(height: 1)

                Text(quotaFootnote)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button("Reset this counter") { quota.reset() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func quotaRow(_ meter: QuotaMeter.Meter) -> some View {
        let used = quota.used(meter)
        let left = quota.remaining(meter)
        let fraction = quota.fraction(meter)
        // Amber at four fifths, red when the free allowance is gone.
        let tint: Color = left == 0 ? Theme.danger : (fraction > 0.8 ? Theme.warn : Theme.accent)

        return VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(meter.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Spacer()
                Text("\(left.formatted()) left")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.surfaceRaised)
                    Rectangle().fill(tint).frame(width: max(2, geometry.size.width * fraction))
                }
            }
            .frame(height: 6)
            .clipShape(AngularShape(cut: 2))

            HStack {
                Text("\(used.formatted()) of \(meter.freeCap.formatted()) \(meter.unit)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
            }
        }
    }

    private var quotaFootnote: String {
        let reset = quota.resetsOn.map {
            $0.formatted(.dateTime.day().month(.abbreviated))
        } ?? "next month"
        return [
            "KTMDash's own count of the billable calls it has made since \(quota.month).",
            "Google publishes no remaining-quota API, so this is not their figure — the",
            "Cloud console is. It resets on \(reset), and it cannot see usage by anything",
            "else on the same key or billing account.",
        ].joined(separator: " ")
    }
}

/// The Navigation SDK's terms require open-source licence text to be reachable
/// from inside the app.
struct LicenceSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(ServicesBootstrap.result.isReady
                     ? ServicesBootstrap.openSourceLicenseInfo
                     : "Licence information is available once the SDK has been initialised with an API key.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)
                    .textSelection(.enabled)
                    .padding()
            }
            .background(Theme.background)
            .navigationTitle("Licences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// A label/value line used by the status panels.
struct StatusRow: View {
    enum State { case neutral, ok, warn, bad }

    let label: String
    let value: String
    var state: State = .neutral

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(Theme.label())
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 12)
            Text(value)
                .font(Theme.readout(15))
                .foregroundStyle(colour)
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 28)
    }

    private var colour: Color {
        switch state {
        case .neutral: return Theme.primaryText
        case .ok:      return Theme.ok
        case .warn:    return Theme.warn
        case .bad:     return Theme.danger
        }
    }
}

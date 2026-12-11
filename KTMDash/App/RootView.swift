import SwiftUI

/// Placeholder shell for the Phase 1 scaffold.
///
/// This exists so the project builds and runs end-to-end before the real
/// screens land. It is replaced by the tab shell once the UI plan is agreed.
struct RootView: View {

    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: Theme.gutter) {
                    header

                    Panel("Build status") {
                        VStack(spacing: 8) {
                            StatusRow(label: "API key", value: Secrets.redactedStatus,
                                      state: Secrets.state == .present ? .ok : .warn)
                            StatusRow(label: "SDK init", value: bootstrapSummary,
                                      state: ServicesBootstrap.result.isReady ? .ok : .warn)
                            StatusRow(label: "Nav SDK", value: safeVersion(ServicesBootstrap.navSDKVersion))
                            StatusRow(label: "Maps SDK", value: safeVersion(ServicesBootstrap.mapsSDKVersion))
                        }
                    }

                    Panel("Settings") {
                        VStack(spacing: 8) {
                            StatusRow(label: "Units", value: settings.units.label)
                            StatusRow(label: "Traffic side",
                                      value: settings.leftHandTraffic ? "Left (Nepal)" : "Right")
                            StatusRow(label: "Voice guidance", value: settings.voiceGuidance ? "On" : "Off")
                        }
                    }

                    Text("Phase 1 scaffold. Search, navigation and the debug feed are not built yet.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(Theme.gutter)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("KTMDash")
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(Theme.primaryText)
            Text("Duke 200 · Kathmandu")
                .font(Theme.label(13))
                .foregroundStyle(Theme.accent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var bootstrapSummary: String {
        switch ServicesBootstrap.result {
        case .ready:
            return "ready"
        case .missingAPIKey(let detail):
            return "no key (\(detail))"
        case .rejected(let maps, let places):
            return "rejected — maps:\(maps ? "ok" : "fail") places:\(places ? "ok" : "fail")"
        }
    }

    /// The SDK version getters assert if the SDK was never given a key.
    private func safeVersion(_ value: @autoclosure () -> String) -> String {
        ServicesBootstrap.result.isReady ? value() : "—"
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

#Preview {
    RootView().environmentObject(AppSettings())
}

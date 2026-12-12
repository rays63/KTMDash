import SwiftUI

/// Parked-only dash symbol test.
///
/// Phase 2 of the brief: before any guidance is trusted on the road, establish
/// on a stationary bike which icon numbers the dash has artwork for, which
/// physical area of the centre view each characteristic owns, and what the dash
/// font does with a road name that is not ASCII.
///
/// Every control here writes to the dash immediately, so the screen states
/// plainly that it is for a parked bike. Nothing on it is reachable while
/// guidance is running.
struct DashTestScreen: View {

    @EnvironmentObject private var bike: BikeConnection
    @State private var name: String = ""
    @State private var lastSent: String?

    /// A Devanagari road name of the kind OSRM actually returns for Kathmandu.
    /// Written as Unicode escapes so the test does not depend on this source
    /// file's encoding surviving a round trip through a build system.
    private static let devanagari = "\u{0932}\u{093E}\u{091C}\u{093F}\u{092E}\u{094D}\u{092A}\u{093E}\u{091F} \u{0938}\u{0921}\u{0915}"

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: Theme.gutter) {
                    if bike.isAuthenticated {
                        warning
                        slotMapPanel
                        iconPanel
                        roundaboutPanel
                        fontPanel
                        bannerPanel
                        greetingPanel
                        clearPanel
                    } else {
                        ErrorBanner(level: .info,
                                    title: "Dash not connected",
                                    message: "These tests write to the dash, so they need an authenticated session. Connect on the Bike data screen first.")
                    }
                }
                .padding(Theme.gutter)
            }
        }
        .navigationTitle("Dash test")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .onAppear { name = bike.riderName }
    }

    // MARK: Panels

    private var warning: some View {
        ErrorBanner(level: .warning,
                    title: "Parked bike only",
                    message: "Every button here changes the dash straight away. Do not use this screen while riding.")
    }

    private var slotMapPanel: some View {
        Panel("1 · Which slot is where") {
            VStack(alignment: .leading, spacing: 10) {
                caption("Writes a different word to each of the five text slots at once. Note down where each word appears on the dash — that is the slot map, and nothing else can tell us it.")
                Button("Send slot map") {
                    bike.sendSlotTest(icon: BccuProtocol.TurnIcon.goStraight.rawValue,
                                      distance: "DIST",
                                      info: "INFO slot",
                                      road: "ROAD slot",
                                      eta: "ETA",
                                      remaining: "REMAIN")
                    lastSent = "slot map"
                }
                .buttonStyle(PrimaryButtonStyle())

                caption("Then the real thing, at full width, to see where each slot truncates.")
                Button("Send a realistic turn") {
                    bike.sendSlotTest(icon: BccuProtocol.TurnIcon.quiteLeft.rawValue,
                                      distance: "200 m",
                                      info: "then right",
                                      road: "Maharajgunj Ring Road",
                                      eta: "15:42",
                                      remaining: "3.4 km")
                    lastSent = "realistic turn"
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var iconPanel: some View {
        Panel("2 · Turn icons") {
            VStack(alignment: .leading, spacing: 10) {
                caption("Tap one to put it on the dash. The number and name also go to the text slots, so you can read off which numbers the dash has real artwork for and which come up blank.")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(BccuProtocol.TurnIcon.allCases, id: \.rawValue) { icon in
                        iconButton(icon.rawValue, Self.label(for: icon))
                    }
                }
            }
        }
    }

    private var roundaboutPanel: some View {
        Panel("3 · Roundabouts (left-hand traffic)") {
            VStack(alignment: .leading, spacing: 10) {
                caption("Kathmandu is left-hand traffic, so exits map to icons 42–57 rather than 26–41. Check the arrow leaves the roundabout on the side you'd actually take.")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(1...8, id: \.self) { exit in
                        iconButton(BccuProtocol.TurnIcon.roundabout(exit: exit, leftHandTraffic: true),
                                   "Exit \(exit)")
                    }
                }
            }
        }
    }

    private var fontPanel: some View {
        Panel("4 · Can the dash show Devanagari?") {
            VStack(alignment: .leading, spacing: 10) {
                caption("OSRM returns Kathmandu road names in Devanagari. We currently fold anything non-ASCII to spaces before sending, which would blank a dash that could actually render it. These two buttons settle it.")
                Button("Send Devanagari unfiltered") {
                    bike.sendSlotTest(icon: BccuProtocol.TurnIcon.quiteLeft.rawValue,
                                      distance: "200 m", info: Self.devanagari,
                                      road: Self.devanagari, eta: "15:42", remaining: "3.4 km",
                                      ascii: false)
                    lastSent = "Devanagari, unfiltered"
                }
                .buttonStyle(PrimaryButtonStyle())

                Button("Send it through our ASCII filter") {
                    bike.sendSlotTest(icon: BccuProtocol.TurnIcon.quiteLeft.rawValue,
                                      distance: "200 m", info: Self.devanagari,
                                      road: Self.devanagari, eta: "15:42", remaining: "3.4 km",
                                      ascii: true)
                    lastSent = "Devanagari, filtered"
                }
                .buttonStyle(SecondaryButtonStyle())

                caption("If the unfiltered one shows readable Nepali, we drop the filter for road names. If it shows blanks or boxes, we need transliteration instead.")
            }
        }
    }

    private var bannerPanel: some View {
        Panel("5 · Notification banners") {
            VStack(alignment: .leading, spacing: 10) {
                caption("The banner slot (070A) is separate from the turn view. These are what re-routing and arrival would use.")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(Self.banners, id: \.0) { icon, text in
                        Button {
                            bike.showBanner(text, icon: icon, seconds: 6)
                            lastSent = "banner: \(text)"
                        } label: {
                            Text(text)
                                .font(.system(size: 13, weight: .medium))
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
            }
        }
    }

    private var greetingPanel: some View {
        Panel("6 · Rider name") {
            VStack(alignment: .leading, spacing: 10) {
                caption("Used for the greeting on connect. Leave it empty for plain \"Ready to Race?\".")
                TextField("Your name", text: $name)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Theme.surfaceRaised)
                    .cornerRadius(Theme.corner)
                    .foregroundStyle(Theme.primaryText)
                    .onSubmit { bike.riderName = name }
                Button("Save name") { bike.riderName = name }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var clearPanel: some View {
        Panel("Finish") {
            VStack(alignment: .leading, spacing: 10) {
                if let lastSent {
                    caption("Last sent: \(lastSent)")
                }
                caption("Always clear the dash when you are done, so a stale test turn is not sitting there on your next ride.")
                Button("Clear the dash") {
                    bike.clearDash()
                    lastSent = "clear"
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    // MARK: Pieces

    private func iconButton(_ raw: UInt8, _ title: String) -> some View {
        Button {
            bike.sendIconProbe(raw, name: title)
            lastSent = "icon \(raw) — \(title)"
        } label: {
            VStack(spacing: 2) {
                Text("\(raw)")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(SecondaryButtonStyle())
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let banners: [(BccuProtocol.NotificationIcon, String)] = [
        (.rerouting, "Re-routing"),
        (.waypoint, "Waypoint"),
        (.targetReached, "Arrived"),
        (.gpsLost, "GPS lost"),
        (.warning, "Warning"),
        (.information, "Information"),
        (.speed, "Speed"),
    ]

    private static func label(for icon: BccuProtocol.TurnIcon) -> String {
        switch icon {
        case .unknown: return "Unknown"
        case .undefined: return "Undefined"
        case .goStraight: return "Straight"
        case .uturnRight: return "U-turn R"
        case .uturnLeft: return "U-turn L"
        case .keepRight: return "Keep R"
        case .lightRight: return "Light R"
        case .quiteRight: return "Right"
        case .heavyRight: return "Sharp R"
        case .keepMiddle: return "Keep mid"
        case .keepLeft: return "Keep L"
        case .lightLeft: return "Light L"
        case .quiteLeft: return "Left"
        case .heavyLeft: return "Sharp L"
        case .enterHighwayRightLane: return "Enter hwy R"
        case .enterHighwayLeftLane: return "Enter hwy L"
        case .leaveHighwayRightLane: return "Exit hwy R"
        case .leaveHighwayLeftLane: return "Exit hwy L"
        case .highwayKeepRight: return "Hwy keep R"
        case .highwayKeepLeft: return "Hwy keep L"
        case .start: return "Start"
        case .end: return "End"
        case .ferry: return "Ferry"
        case .passStation: return "Station"
        case .headTo: return "Head to"
        case .changeLine: return "Change lane"
        }
    }
}

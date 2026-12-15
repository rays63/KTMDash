import SwiftUI

/// The ride screen.
///
/// Rider-facing, not debug-facing: the turn card leads, the map fills whatever
/// space is left, and the engineering readouts are behind a toggle that is off
/// by default. The phone normally rides in a pocket with the dash doing the
/// guiding, so this screen is built for choosing a destination and for a glance
/// at a stop — not for reading at speed.
///
/// Turning the map off while guidance continues is still the experiment that
/// proves a visible `GMSMapView` is not required — the ride log records both
/// the toggle and whether the feed carried on.
struct RideScreen: View {

    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings

    @State private var mapExpanded = false
    @State private var showSearch = false
    @State private var now = Date()
    @State private var showStopConfirm = false
    /// When the current route request went out, so a stalled one can be
    /// abandoned rather than leaving a dead button in front of the rider.
    @State private var routingSince: Date?

    /// Drives the "seconds since last feed" readout.
    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: Theme.gutter) {
                        blockers

                        whereToBar

                        // Only once there is somewhere to go. With no
                        // destination the card said "Where to?" directly below
                        // a search bar saying "Where to?", which is one prompt
                        // too many and pushed the map off the screen.
                        if env.selectedDestination != nil || env.isGuiding {
                            TurnCard(turn: env.activeTurn,
                                     isGuiding: env.isGuiding,
                                     destination: env.selectedDestination?.label,
                                     onChooseDestination: { showSearch = true })
                        }

                        statusStrip

                        if settings.showMap { mapSection }

                        if settings.showDebug {
                            DebugPanel(
                                turn: env.activeTurn,
                                phase: displayPhase,
                                feedCount: env.feedCount,
                                secondsSinceFeed: env.secondsSinceLastFeed(now: now),
                                longestGapSec: env.longestGapSec,
                                gpsAccuracy: env.location.accuracyMeters,
                                dash: env.dash
                            )
                        }

                        debugToggle
                    }
                    .padding(Theme.gutter)
                    // The control bar sits over the scroll view, so the last
                    // item needs room or the map is clipped by the START button.
                    .padding(.bottom, Theme.gutter)
                }

                controlBar
            }
        }
        .sheet(isPresented: $showSearch) {
            SearchScreen()
                .environmentObject(env)
                .environmentObject(settings)
        }
        .onChange(of: env.pendingAutoStart) { _, pending in
            // A destination chosen in the sheet starts the ride by itself.
            guard pending else { return }
            env.pendingAutoStart = false
            showSearch = false
            guard canStart, !env.isGuiding else { return }
            start()
        }
        .onReceive(tick) { now = $0 }
        .onChange(of: env.isRouting) { _, routing in
            routingSince = routing ? .now : nil
        }
        .onAppear {
            env.bootstrapPermissions()
            #if DEBUG
            maybeStartAutomatedTestRide()
            // Simulator harness: `-KTMDashOpenSearch YES` opens the search
            // sheet on launch, which simctl cannot do by tapping.
            if UserDefaults.standard.bool(forKey: "KTMDashOpenSearch") { showSearch = true }
            #endif
        }
    }

    // MARK: Blockers

    @ViewBuilder
    private var blockers: some View {
        if Secrets.state != .present, settings.provider == .google {
            ErrorBanner(level: .error,
                        title: "No API key",
                        message: "Google routing needs a Maps Platform key in Config/Secrets.xcconfig. Switch to OpenStreetMap in Settings to ride without one.")
        }

        if let explanation = env.location.status.explanation {
            ErrorBanner(level: env.location.status.isUsable ? .warning : .error,
                        title: "Location",
                        message: explanation,
                        actionTitle: env.location.status == .notDetermined ? "Allow location" : "Open Settings",
                        action: {
                            if env.location.status == .notDetermined {
                                env.location.request()
                            } else {
                                openSettings()
                            }
                        })
        }

        if let explanation = env.terms.explanation, Secrets.state == .present,
           settings.provider == .google {
            ErrorBanner(level: .warning,
                        title: "Google terms",
                        message: explanation,
                        actionTitle: "Review terms",
                        action: { env.terms.presentIfNeeded() })
        }

        if case .failed(let failure) = env.navigation.phase {
            ErrorBanner(level: .error,
                        title: failure.title,
                        message: failure.message,
                        actionTitle: failure.isRetryable ? "Try again" : nil,
                        action: failure.isRetryable ? start : nil)
        }

        if case .arrived = env.navigation.phase {
            ErrorBanner(level: .info,
                        title: "Arrived",
                        message: "You have reached \(env.navigation.destinationTitle ?? "your destination").")
        }
    }

    // MARK: Pieces

    #if DEBUG
    /// Simulator harness: `simctl launch ... -KTMDashAutoTestRide YES` sets the
    /// preset destination and starts guidance, so a replayed GPS track can be
    /// driven end to end without anyone tapping the screen.
    private func maybeStartAutomatedTestRide() {
        guard UserDefaults.standard.bool(forKey: "KTMDashAutoTestRide"),
              env.selectedDestination == nil else { return }
        let destination = Destination.point(.init(latitude: 27.7372, longitude: 85.3300),
                                            label: "Maharajgunj (test)")
        env.selectedDestination = destination
        // Give CoreLocation a moment to produce a first fix; routing needs one.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            guard !env.isGuiding else { return }
            RideLog.shared.log(.app, "auto_test_ride_start")
            start()
        }
    }
    #endif

    /// The one thing a rider comes to this screen to do.
    ///
    /// Opens the full search - autocomplete, recents and the Google Maps link
    /// paste - as a sheet rather than a tab, so picking somewhere and riding
    /// there is a single action.
    private var whereToBar: some View {
        Button {
            showSearch = true
        } label: {
            HStack(spacing: 12) {
                GlyphTile(size: 38) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .bold))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Destination").captionLabel(9)
                    Text(env.selectedDestination?.label ?? "Where to?")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(env.selectedDestination == nil ? Theme.secondaryText : Theme.primaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 12)
            .frame(height: Theme.minTouchTarget + 6)
            .frame(maxWidth: .infinity)
            .angularCard(active: env.selectedDestination != nil, cut: 12)
        }
    }

    /// The map, sized so it is actually usable rather than a 140pt strip.
    ///
    /// `GMSMapView` asserts at init if the Maps SDK never got an API key
    /// (`+[GMSServices checkServicePreconditions]` raises, which aborts the
    /// app), so the Google map is only built once the bootstrap has succeeded.
    @ViewBuilder
    private var mapSection: some View {
        Group {
            if settings.provider == .osm {
                ZStack(alignment: .bottomTrailing) {
                    OSMMapView(route: env.osm.route, followsUser: true)
                    // Required by the OSM tile policy: visible, never hidden
                    // behind other UI.
                    OSMAttribution()
                }
            } else if ServicesBootstrap.result.isReady {
                NavMapView(session: env.navigation.session,
                           center: env.location.currentCoordinate)
            } else {
                mapPlaceholder
            }
        }
        .frame(height: mapExpanded ? 520 : 340)
        // The map cuts the other diagonal to the rest of the app. Google's
        // attribution sits bottom-left and their terms say it must stay
        // visible, and the expand button sits top-right; a chamfer on either
        // of those corners clips one of them. So the cuts go top-left and
        // bottom-right, where there is nothing to lose.
        .angularClip(corners: mapCorners)
        .overlay {
            AngularShape(cut: Theme.chamfer, corners: mapCorners)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        }
        .overlay(alignment: .topTrailing) { mapToggle }
        .animation(.easeInOut(duration: 0.2), value: mapExpanded)
    }

    private let mapCorners: Set<AngularShape.Corner> = [.topLeading, .bottomTrailing]

    /// One quiet row: which provider is routing, and whether the dash is live.
    ///
    /// The dash state earns its place here. It is the difference between turns
    /// appearing on the bike and not, and it is invisible otherwise — the
    /// alternative is discovering it at a junction.
    private var statusStrip: some View {
        HStack(spacing: 10) {
            Label {
                Text(settings.provider.label)
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.0)
                    .textCase(.uppercase)
            } icon: {
                Image(systemName: settings.provider == .osm ? "globe.europe.africa.fill" : "g.circle.fill")
            }
            .foregroundStyle(Theme.primaryText)

            Rectangle().fill(Theme.hairline).frame(width: 1, height: 18)

            Label {
                Text(dashStatus.text)
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.0)
                    .textCase(.uppercase)
            } icon: {
                Image(systemName: dashStatus.symbol)
            }
            .foregroundStyle(dashStatus.tint)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .frame(maxWidth: .infinity)
        .angularCard(cut: 10)
    }

    private var dashStatus: (text: String, symbol: String, tint: Color) {
        if env.bike.isAuthenticated {
            return ("Dash connected", "checkmark.circle.fill", Theme.ok)
        }
        switch env.bike.state {
        case .connecting, .handshaking: return ("Dash connecting", "ellipsis.circle.fill", Theme.warn)
        case .scanning:                 return ("Looking for dash", "dot.radiowaves.left.and.right", Theme.warn)
        default:                        return ("Dash off", "xmark.circle.fill", Theme.secondaryText)
        }
    }

    private var debugToggle: some View {
        Button {
            settings.showDebug.toggle()
        } label: {
            Label(settings.showDebug ? "Hide diagnostics" : "Show diagnostics",
                  systemImage: settings.showDebug ? "chevron.up" : "chevron.down")
                .font(.system(size: 12, weight: .bold))
                .tracking(1.2)
                .textCase(.uppercase)
                .foregroundStyle(Theme.secondaryText)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    /// Stand-in while the Maps SDK has no key, so the layout still reads correctly.
    private var mapPlaceholder: some View {
        ZStack {
            Theme.surface
            VStack(spacing: 6) {
                Image(systemName: "map")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.secondaryText)
                Text("Map unavailable without an API key")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .angularClip()
    }

    private var mapToggle: some View {
        Button {
            mapExpanded.toggle()
        } label: {
            Image(systemName: mapExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background { AngularShape(cut: 11).fill(.black.opacity(0.65)) }
                .overlay { AngularShape(cut: 11).strokeBorder(Theme.hairline, lineWidth: 1) }
        }
        .padding(8)
    }

    /// START, then a busy state, then STOP.
    ///
    /// The busy state is the fix for START not appearing to do anything: a
    /// route call takes a moment, and for that moment the button used to stay
    /// orange and tappable, so a second press fired a second route request.
    ///
    /// It is disabled rather than hidden, and only for a while: if no route has
    /// come back after `routingPatience` the button becomes CANCEL, because a
    /// permanently dead control is the wrong thing to hand someone at a kerb.
    private var controlBar: some View {
        HStack(spacing: 10) {
            if env.isGuiding {
                Button("STOP") { showStopConfirm = true }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
            } else if env.isRouting {
                if routingHasStalled {
                    Button("CANCEL") { cancelRouting() }
                        .buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
                } else {
                    Button {} label: {
                        HStack(spacing: 12) {
                            ProgressView().tint(Theme.secondaryText)
                            Text("Starting…")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(true)
                }
            } else {
                Button("START") { start() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!canStart)
            }

            Button {
                settings.showMap.toggle()
                RideLog.shared.log(.app, "map_toggled", ["visible": String(settings.showMap)])
            } label: {
                Image(systemName: settings.showMap ? "map.fill" : "map")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(settings.showMap ? Theme.accent : Theme.secondaryText)
                    .frame(width: Theme.primaryButtonHeight, height: Theme.primaryButtonHeight)
                    .background { AngularShape(cut: Theme.chamfer).fill(Theme.surfaceRaised) }
                    .overlay {
                        AngularShape(cut: Theme.chamfer)
                            .strokeBorder(settings.showMap ? Theme.accent.opacity(0.6) : Theme.hairline,
                                          lineWidth: 1)
                    }
            }
        }
        .padding(Theme.gutter)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                Theme.background
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }
        }
        .confirmationDialog("Stop navigation?", isPresented: $showStopConfirm, titleVisibility: .visible) {
            Button("Stop navigation", role: .destructive) { env.stopNavigation() }
            Button("Keep going", role: .cancel) {}
        }
    }

    // MARK: Actions

    /// How long to wait for a route before offering a way out. Generous: a
    /// slow connection in the valley is normal, and cancelling a route that
    /// was about to arrive is its own annoyance.
    private static let routingPatience: TimeInterval = 12

    private var routingHasStalled: Bool {
        guard let routingSince else { return false }
        return now.timeIntervalSince(routingSince) > Self.routingPatience
    }

    private func cancelRouting() {
        RideLog.shared.log(.nav, "routing_cancelled_by_rider",
                           ["afterSec": String(format: "%.0f", now.timeIntervalSince(routingSince ?? now))])
        env.stopNavigation()
        routingSince = nil
    }

    private var canStart: Bool {
        guard env.selectedDestination != nil, env.location.status.isUsable else { return false }
        // The OSM stack needs no API key at all.
        return settings.provider == .osm || Secrets.state == .present
    }

    /// The Google and OSM engines have separate phase enums; map OSM's onto the
    /// one the debug panel renders.
    private var displayPhase: NavigationService.Phase {
        guard settings.provider == .osm else { return env.navigation.phase }
        switch env.osm.phase {
        case .idle:              return .idle
        case .routing:           return .routing
        case .guiding, .rerouting: return .guiding
        case .arrived:           return .arrived
        case .failed(let m):     return .failed(RouteFailure(status: .noRouteFound, overrideMessage: m))
        }
    }

    private func start() {
        guard let destination = env.selectedDestination else { return }

        if settings.provider == .osm {
            guard let coordinate = destination.coordinate else {
                RideLog.shared.logError("osm_no_coordinate",
                                        "OSM routing needs coordinates; \(destination.label) has only a Place ID")
                return
            }
            // One log file per app launch: starting a new session here split a
            // single ride across two files and lost the earlier context.
            RideLog.shared.log(.nav, "osm_navigation_start", ["label": destination.label])
            env.osm.start(to: coordinate,
                          label: destination.label,
                          from: env.location.currentCoordinate)
            return
        }

        // The session is nil until the terms are accepted, so gate on them first.
        env.requestAllPermissions { accepted in
            guard accepted else { return }
            guard let waypoint = destination.waypoint() else {
                RideLog.shared.logError("waypoint_nil", "could not build waypoint for \(destination.label)")
                return
            }
            env.navigation.start(to: waypoint, title: destination.label)
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

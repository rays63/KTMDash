import Combine
import CoreLocation
import Foundation
import SwiftUI

/// Holds the long-lived services and the one piece of cross-screen state
/// (the chosen destination), so Search can hand off to Ride.
@MainActor
final class AppEnvironment: ObservableObject {

    let settings: AppSettings
    let location: LocationAuthorizer
    let notifications: NotificationAuthorizer
    let terms: TermsGate
    let navigation: NavigationService
    /// OpenStreetMap stack: Nominatim search, OSRM routing, guidance on-phone.
    let osm: OSMGuidanceEngine
    /// Phase 2: read-only dash diagnostics. Vendored from KTMNav.
    let bike = BikeConnection()
    /// Phase 2: carries turn updates from whichever provider is active onto the
    /// dash. Created after `bike` and `settings`, so it is declared late.
    let dash: DashBridge

    /// Set by the Search tab, consumed by the Ride tab.
    @Published var selectedDestination: Destination?
    /// Which tab is showing; Search sets this to `.ride` after a selection.
    @Published var selectedTab: Tab = {
        #if DEBUG
        // Simulator harness: `simctl launch ... -KTMDashStartTab bike` opens
        // straight onto a tab. simctl cannot tap, so without this the only way
        // to screenshot the Bike or Settings screen was to edit this default
        // and rebuild — which is exactly how a wrong default ships by accident.
        if let name = UserDefaults.standard.string(forKey: "KTMDashStartTab") {
            switch name {
            case "bike":     return .bike
            case "settings": return .settings
            default:         break
            }
        }
        #endif
        return .ride
    }()

    private var cancellables = Set<AnyCancellable>()

    enum Tab: Hashable {
        case ride, bike, settings
    }

    init(settings: AppSettings) {
        self.settings = settings
        self.location = LocationAuthorizer()
        self.notifications = NotificationAuthorizer()
        self.terms = TermsGate()
        self.navigation = NavigationService(settings: settings)
        self.osm = OSMGuidanceEngine(settings: settings)
        self.dash = DashBridge(bike: bike, settings: settings)
        self.location.onLocation = { [weak self] fix in
            guard let self, self.settings.provider == .osm else { return }
            self.osm.update(location: fix)
        }
        observeTurnsForDash()
    }

    // MARK: Dash

    /// Mirror the active provider's turn feed onto the dash.
    ///
    /// Both providers publish `turn`, so this subscribes to each and lets
    /// `DashBridge` drop whatever is not from the provider in use. Doing the
    /// filtering at the point of delivery rather than resubscribing on every
    /// provider switch keeps the subscription set fixed for the app's lifetime.
    private func observeTurnsForDash() {
        navigation.$turn
            .sink { [weak self] turn in
                guard let self, self.settings.provider == .google else { return }
                self.dash.send(turn)
            }
            .store(in: &cancellables)

        osm.$turn
            .sink { [weak self] turn in
                guard let self, self.settings.provider == .osm else { return }
                self.dash.send(turn)
            }
            .store(in: &cancellables)
    }

    /// Called once on first appearance.
    ///
    /// Order follows the official sample: terms are shown first, then location,
    /// then notification permission for background guidance alerts.
    /// https://github.com/googlemaps-samples/ios-navigation-sdk-samples
    func bootstrapPermissions() {
        terms.refresh()
        location.request()
        location.startMonitoring()
        Task { await notifications.refresh() }
    }

    /// Full gated flow used before starting a route.
    func requestAllPermissions(completion: @escaping (Bool) -> Void) {
        terms.presentIfNeeded { [weak self] accepted in
            guard let self else { return }
            guard accepted else {
                completion(false)
                return
            }
            self.location.request()
            if self.notifications.status == .notDetermined {
                self.notifications.request()
            }
            completion(true)
        }
    }

    // MARK: Provider-neutral view of whichever stack is active

    var isGuiding: Bool {
        settings.provider == .osm ? osm.isGuiding : navigation.isGuiding
    }

    /// A route has been asked for and no answer has come back.
    ///
    /// The Ride screen needs this as its own state: without it START stayed
    /// START — enabled, orange, and tappable again — for the whole of the route
    /// call, so pressing it looked like it had done nothing.
    var isRouting: Bool {
        settings.provider == .osm ? osm.phase == .routing : navigation.phase == .routing
    }

    var activeTurn: TurnUpdate {
        settings.provider == .osm ? osm.turn : navigation.turn
    }

    var feedCount: Int {
        settings.provider == .osm ? osm.feedCount : navigation.feedCount
    }

    var longestGapSec: Double {
        settings.provider == .osm ? osm.longestGapSec : navigation.longestGapSec
    }

    func secondsSinceLastFeed(now: Date = .now) -> Double? {
        settings.provider == .osm
            ? osm.secondsSinceLastFeed(now: now)
            : navigation.secondsSinceLastFeed(now: now)
    }

    /// Stops whichever stack is running.
    func stopNavigation() {
        settings.provider == .osm ? osm.stop() : navigation.stop()
        // Leave nothing stale in front of the rider when guidance ends.
        dash.clear()
    }

    /// A destination was picked. Switch to Navigate and ask it to start.
    ///
    /// The screen owns starting, not this type: starting differs per provider
    /// and the Google path has to clear the terms gate first.
    func choose(_ destination: Destination) {
        selectedDestination = destination
        selectedTab = .ride
        pendingAutoStart = true
    }

    /// Set when a freshly chosen destination should begin guidance by itself,
    /// so picking somewhere is one action rather than "search, then press
    /// START" - which is what made Search its own tab in the first place.
    @Published var pendingAutoStart = false
}

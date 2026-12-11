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
    /// Phase 2: read-only dash diagnostics. Vendored from KTMNav.
    let bike = BikeConnection()

    /// Set by the Search tab, consumed by the Ride tab.
    @Published var selectedDestination: Destination?
    /// Which tab is showing; Search sets this to `.ride` after a selection.
    @Published var selectedTab: Tab = .ride

    enum Tab: Hashable {
        case ride, search, bike, log, settings
    }

    init(settings: AppSettings) {
        self.settings = settings
        self.location = LocationAuthorizer()
        self.notifications = NotificationAuthorizer()
        self.terms = TermsGate()
        self.navigation = NavigationService(settings: settings)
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

    func choose(_ destination: Destination) {
        selectedDestination = destination
        selectedTab = .ride
    }
}

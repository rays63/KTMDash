import Foundation
import SwiftUI

/// Holds the long-lived services and the one piece of cross-screen state
/// (the chosen destination), so Search can hand off to Ride.
@MainActor
final class AppEnvironment: ObservableObject {

    let settings: AppSettings
    let location: LocationAuthorizer
    let terms: TermsGate
    let navigation: NavigationService

    /// Set by the Search tab, consumed by the Ride tab.
    @Published var selectedDestination: Destination?
    /// Which tab is showing; Search sets this to `.ride` after a selection.
    @Published var selectedTab: Tab = .ride

    enum Tab: Hashable {
        case ride, search, log, settings
    }

    init(settings: AppSettings) {
        self.settings = settings
        self.location = LocationAuthorizer()
        self.terms = TermsGate()
        self.navigation = NavigationService(settings: settings)
    }

    /// Called once on first appearance: asks for location, then the Google terms.
    func bootstrapPermissions() {
        location.request()
        location.startMonitoring()
        terms.refresh()
    }

    func choose(_ destination: Destination) {
        selectedDestination = destination
        selectedTab = .ride
    }
}

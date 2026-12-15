import CoreLocation
import Foundation
import GoogleNavigation

/// Wraps the Navigation SDK: session lifecycle, routing, and the turn-by-turn feed.
///
/// Architecture note — the session is the source of truth, not a map view.
/// `GMSNavigationServices.createNavigationSession()` "Creates a new navigation
/// session which is not associated with a map view", and a map can be attached
/// later with `GMSMapView.enableNavigationWithSession:`. Building on the session
/// means guidance does not depend on a visible map, which is what Phase 2 needs
/// (the dash is the display) and what Phase 1's ride log is meant to prove.
///
/// https://developers.google.com/maps/documentation/navigation/ios-sdk/reference/objc/Classes/GMSNavigationServices
/// https://developers.google.com/maps/documentation/navigation/ios-sdk/nav-only-feed
@MainActor
final class NavigationService: NSObject, ObservableObject {

    enum Phase: Equatable {
        case idle
        case routing
        case guiding
        case arrived
        case failed(RouteFailure)
    }

    // MARK: Published

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var turn: TurnUpdate = .idle()
    @Published private(set) var destinationTitle: String?

    /// Feed health, for the debug panel. These are the numbers that answer
    /// "did the feed keep running with the screen locked?".
    @Published private(set) var feedCount: Int = 0
    @Published private(set) var lastFeedAt: Date?
    @Published private(set) var longestGapSec: Double = 0

    var isGuiding: Bool { phase == .guiding }

    /// Exposed so the Ride screen can attach a GMSMapView when the rider wants one.
    private(set) var session: GMSNavigationSession?

    private let settings: AppSettings
    private var previousFeedAt: Date?

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
    }

    // MARK: Session

    /// Creates and starts the session. Returns false if the terms have not been
    /// accepted — the documented sole reason `createNavigationSession` returns nil.
    @discardableResult
    func prepareSession() -> Bool {
        if session != nil { return true }

        guard let session = GMSNavigationServices.createNavigationSession() else {
            RideLog.shared.logError("session_nil", "terms not accepted")
            return false
        }

        session.travelMode = .driving          // Two-wheeler mode does not cover Nepal.
        session.isStarted = true               // Prerequisite for activating guidance.

        // Keep road-snapped location flowing once the phone is pocketed.
        // "Whether the delegate should still receive location updates when the
        // app is in the background. Defaults to NO."
        //
        // The flag alone does nothing: updates must also be started, as the
        // official DataBackViewController sample does. Logging these is how the
        // ride log shows whether location kept flowing while the screen was off.
        // https://github.com/googlemaps-samples/ios-navigation-sdk-samples
        session.roadSnappedLocationProvider?.allowsBackgroundLocationUpdates = true
        session.roadSnappedLocationProvider?.add(self)
        session.roadSnappedLocationProvider?.startUpdatingLocation()

        session.navigator?.add(self)
        session.navigator?.voiceGuidance = settings.voiceGuidance ? .alertsAndGuidance : .silent
        session.navigator?.stopGuidanceAtArrival = true

        // Default is YES; keep it explicit since background behaviour is the
        // whole question Phase 1 is answering.
        session.navigator?.sendsBackgroundNotifications = true

        self.session = session
        RideLog.shared.log(.nav, "session_started", ["travelMode": "driving"])
        return true
    }

    // MARK: Routing

    func start(to waypoint: GMSNavigationWaypoint, title: String) {
        guard prepareSession(), let navigator = session?.navigator else {
            phase = .failed(RouteFailure(status: .internalError))
            return
        }

        destinationTitle = title
        phase = .routing
        resetFeedStats()
        // Billed per destination requested, whatever the route call returns,
        // so it is counted here rather than in the callback.
        QuotaMeter.shared.record(.navigation)
        RideLog.shared.log(.nav, "set_destinations", [
            "title": title,
            "placeID": waypoint.placeID ?? "—",
        ])

        // Current API. The deprecated `setDestinations:callback:` form is avoided.
        navigator.setDestinations([waypoint]) { [weak self] routeDescription, error in
            Task { @MainActor in
                guard let self else { return }
                let status = routeDescription?.routeStatus ?? .internalError
                let failure = RouteFailure(status: status)

                RideLog.shared.log(.nav, "route_result", [
                    "status": failure.logName,
                    "error": error?.localizedDescription ?? "—",
                ])

                guard status == .OK else {
                    self.phase = .failed(failure)
                    return
                }

                // Guidance is a property, not a start method. Re-read the
                // navigator from the session rather than capturing it: GMSNavigator
                // is not Sendable, so it must not cross into this closure.
                self.session?.navigator?.isGuidanceActive = true
                self.phase = .guiding
                RideLog.shared.log(.nav, "guidance_active")
            }
        }
    }

    func stop() {
        session?.navigator?.isGuidanceActive = false
        session?.navigator?.clearDestinations()
        // The SDK is explicit that this must be called when road-snapped
        // location is no longer needed, "in order to avoid battery drain".
        session?.roadSnappedLocationProvider?.stopUpdatingLocation()
        phase = .idle
        destinationTitle = nil
        turn = .idle()
        RideLog.shared.log(.nav, "guidance_stopped")
        RideLog.shared.flush()
    }

    /// Applied live so the rider can mute mid-ride without restarting guidance.
    func applyVoiceSetting() {
        session?.navigator?.voiceGuidance = settings.voiceGuidance ? .alertsAndGuidance : .silent
    }

    // MARK: Feed stats

    private func resetFeedStats() {
        feedCount = 0
        lastFeedAt = nil
        previousFeedAt = nil
        longestGapSec = 0
    }

    private func recordFeedTiming(at now: Date) {
        if let previous = previousFeedAt {
            longestGapSec = max(longestGapSec, now.timeIntervalSince(previous))
        }
        previousFeedAt = now
        lastFeedAt = now
        feedCount += 1
    }

    /// Seconds since the last feed update — drives the "stale feed" warning.
    func secondsSinceLastFeed(now: Date = .now) -> Double? {
        lastFeedAt.map { now.timeIntervalSince($0) }
    }
}

// MARK: - GMSNavigatorListener

extension NavigationService: GMSNavigatorListener {

    /// The turn-by-turn data feed. The docs call the event `didChangeNavInfo`;
    /// the selector is `navigator:didUpdateNavInfo:`.
    /// "Called when the current GMSNavigationNavInfo is updated. This is called
    /// regularly during active navigation."
    nonisolated func navigator(_ navigator: GMSNavigator, didUpdate navInfo: GMSNavigationNavInfo) {
        let now = Date()
        let update = NavInfoMapper.turnUpdate(from: navInfo, at: now)
        Task { @MainActor in
            self.turn = update
            self.recordFeedTiming(at: now)
            if update.state == .rerouting, self.phase == .guiding {
                RideLog.shared.log(.nav, "rerouting")
            }
            RideLog.shared.logFeed(update)
        }
    }

    nonisolated func navigator(_ navigator: GMSNavigator, didArriveAt waypoint: GMSNavigationWaypoint) {
        Task { @MainActor in
            self.phase = .arrived
            RideLog.shared.log(.nav, "arrived", ["title": waypoint.title])
            RideLog.shared.flush()
        }
    }

    nonisolated func navigatorDidChangeRoute(_ navigator: GMSNavigator) {
        Task { @MainActor in
            RideLog.shared.log(.nav, "route_changed")
        }
    }
}

// MARK: - GMSRoadSnappedLocationProviderListener

/// Road-snapped positions are logged purely as evidence for the Phase 1
/// background question: if these keep arriving while `appState` is "background",
/// location did not stall when the phone locked.
extension NavigationService: GMSRoadSnappedLocationProviderListener {

    nonisolated func locationProvider(_ locationProvider: GMSRoadSnappedLocationProvider,
                                      didUpdate location: CLLocation) {
        let accuracy = location.horizontalAccuracy
        let speed = location.speed
        Task { @MainActor in
            RideLog.shared.log(.gps, "road_snapped", [
                "accuracy": String(format: "%.1f", accuracy),
                "speed": String(format: "%.1f", max(speed, 0)),
            ])
        }
    }
}

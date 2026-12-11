import Foundation
import GoogleNavigation

/// Rider-readable mapping of `GMSRouteStatus`.
///
/// Every case gets a plain message and, where it helps, something to do about it.
/// Cases confirmed against GMSNavigationTypes.h in the installed SDK (11.4.0).
struct RouteFailure: Equatable {

    let status: GMSRouteStatus
    let title: String
    let message: String
    /// True when retrying the same request might work.
    let isRetryable: Bool

    /// `overrideMessage` lets the OpenStreetMap stack reuse this banner with
    /// its own wording, rather than duplicating the error UI.
    init(status: GMSRouteStatus, overrideMessage: String? = nil) {
        self.status = status
        if let overrideMessage {
            self.title = "Routing failed"
            self.message = overrideMessage
            self.isRetryable = true
            return
        }
        switch status {
        case .OK:
            title = "Route found"
            message = ""
            isRetryable = false

        case .noRouteFound:
            title = "No route found"
            message = "Google could not find a road route to that place. Try a destination closer to a main road."
            isRetryable = false

        case .networkError:
            title = "No network"
            message = "Routing needs mobile data or Wi-Fi. Check your connection and try again."
            isRetryable = true

        case .quotaExceeded:
            title = "Quota exceeded"
            message = "The Google Cloud project is out of routing quota. Check billing and quotas in the Cloud console."
            isRetryable = false

        case .apiKeyNotAuthorized:
            title = "API key not authorised"
            message = "This key is not allowed to use the Navigation SDK. Enable it and check the key's API restrictions."
            isRetryable = false

        case .canceled:
            title = "Cancelled"
            message = "The route request was replaced by a newer one."
            isRetryable = false

        case .duplicateWaypointsError:
            title = "Duplicate stops"
            message = "The same destination was listed twice."
            isRetryable = false

        case .noWaypointsError:
            title = "No destination"
            message = "No destination was supplied."
            isRetryable = false

        case .locationUnavailable:
            title = "No GPS"
            message = "Your location is not available. Check that Location is allowed for KTMDash and that you have a sky view."
            isRetryable = true

        case .waypointError:
            title = "Bad destination"
            message = "That place could not be used as a destination — its Place ID may be stale. Search for it again."
            isRetryable = false

        case .travelModeUnsupported:
            title = "Travel mode unsupported"
            message = "Driving mode is not supported for this route."
            isRetryable = false

        case .internalError:
            title = "Routing error"
            message = "The Navigation SDK hit an internal error. Try again."
            isRetryable = true

        @unknown default:
            title = "Routing failed"
            message = "An unrecognised routing status was returned (\(status.rawValue))."
            isRetryable = true
        }
    }

    /// Short machine-readable name for the ride log.
    var logName: String {
        switch status {
        case .OK:                      return "ok"
        case .internalError:           return "internalError"
        case .noRouteFound:            return "noRouteFound"
        case .networkError:            return "networkError"
        case .quotaExceeded:           return "quotaExceeded"
        case .apiKeyNotAuthorized:     return "apiKeyNotAuthorized"
        case .canceled:                return "canceled"
        case .duplicateWaypointsError: return "duplicateWaypointsError"
        case .noWaypointsError:        return "noWaypointsError"
        case .locationUnavailable:     return "locationUnavailable"
        case .waypointError:           return "waypointError"
        case .travelModeUnsupported:   return "travelModeUnsupported"
        @unknown default:              return "unknown(\(status.rawValue))"
        }
    }
}

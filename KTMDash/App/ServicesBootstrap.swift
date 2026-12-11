import Foundation
import GoogleMaps
import GoogleNavigation
import GooglePlaces

/// One-time SDK initialisation at launch.
///
/// Both SDKs take the same key. `GMSServices.provideAPIKey` covers the Maps and
/// Navigation SDKs; Places is a separate package and needs its own call.
/// https://developers.google.com/maps/documentation/navigation/ios-sdk/xcode-setup
/// https://developers.google.com/maps/documentation/places/ios-sdk/config
enum ServicesBootstrap {

    enum Result: Equatable {
        case ready
        /// No usable key in Info.plist — the app runs, but search and routing cannot.
        case missingAPIKey(String)
        /// A key was present but at least one SDK rejected it.
        case rejected(maps: Bool, places: Bool)

        var isReady: Bool { self == .ready }
    }

    private(set) static var result: Result = .missingAPIKey("not started")

    /// Safe to call once, from the app's init. Never logs the key itself.
    @discardableResult
    static func start() -> Result {
        guard let key = Secrets.googleMapsAPIKey else {
            result = .missingAPIKey(Secrets.redactedStatus)
            return result
        }

        // Both return Bool: YES if the key was accepted.
        let maps = GMSServices.provideAPIKey(key)
        let places = GMSPlacesClient.provideAPIKey(key)

        result = (maps && places) ? .ready : .rejected(maps: maps, places: places)
        return result
    }

    /// Version strings for the Settings screen and the ride log header.
    static var navSDKVersion: String { GMSNavigationServices.navSDKVersion() }
    static var mapsSDKVersion: String { GMSServices.sdkLongVersion() }

    /// The Navigation SDK's terms require this to be reachable in-app.
    static var openSourceLicenseInfo: String { GMSNavigationServices.openSourceLicenseInfo() }
}

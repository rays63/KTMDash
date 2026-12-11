import Foundation

/// Reads build-time secrets out of Info.plist.
///
/// The key is supplied by `Config/Secrets.xcconfig` (git-ignored) and substituted
/// into Info.plist at build time. Nothing here ever logs the value — only whether
/// one is present (see `redactedStatus`).
enum Secrets {

    enum KeyState: Equatable {
        case present
        case missing
        /// The xcconfig placeholder was never replaced.
        case placeholder
    }

    private static let infoKey = "GoogleMapsAPIKey"

    /// The Google Maps Platform API key, or nil when it has not been configured.
    static var googleMapsAPIKey: String? {
        guard case .present = state else { return nil }
        return rawValue
    }

    static var state: KeyState {
        guard let raw = rawValue, !raw.isEmpty else { return .missing }
        if raw == "PASTE_YOUR_KEY_HERE" || raw.hasPrefix("$(") { return .placeholder }
        return .present
    }

    private static var rawValue: String? {
        (Bundle.main.object(forInfoDictionaryKey: infoKey) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Safe for logs and the Settings screen: never the key itself.
    static var redactedStatus: String {
        switch state {
        case .present:     return "configured (\(rawValue?.count ?? 0) chars)"
        case .missing:     return "not set"
        case .placeholder: return "placeholder not replaced"
        }
    }
}

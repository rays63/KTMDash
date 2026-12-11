import CoreLocation
import Foundation

/// Parses pasted text into a `Destination`: a raw "lat,lng", or a Google Maps
/// URL in one of the several shapes Google hands out.
///
/// Pure and synchronous apart from `resolve(_:)`, which follows short-link
/// redirects. That split keeps the parsing unit-testable without a network.
enum DestinationLinkParser {

    enum ParseError: Error, Equatable {
        case empty
        case unrecognised
        case outOfRange
        case redirectFailed
    }

    /// Hosts Google uses for shortened Maps links, which must be resolved first.
    static let shortHosts: Set<String> = [
        "maps.app.goo.gl", "goo.gl", "g.co", "maps.google.com.np",
    ]

    // MARK: Entry point

    /// Parses text that needs no network. Returns nil when a redirect is required.
    static func parse(_ raw: String) throws -> Destination {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ParseError.empty }

        if let coordinate = parseLatLng(text) {
            return .point(coordinate, label: defaultLabel(for: coordinate))
        }

        guard let url = extractURL(from: text) else { throw ParseError.unrecognised }
        return try parse(url: url)
    }

    static func parse(url: URL) throws -> Destination {
        if let coordinate = coordinate(in: url) {
            return .point(coordinate, label: label(in: url) ?? defaultLabel(for: coordinate))
        }
        if let placeID = placeID(in: url) {
            return .place(id: placeID, label: label(in: url) ?? "Pasted place")
        }
        throw ParseError.unrecognised
    }

    static func needsRedirect(_ raw: String) -> URL? {
        guard let url = extractURL(from: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased()
        else { return nil }
        // A short link carries no coordinates, so it must be followed.
        guard shortHosts.contains(host) else { return nil }
        return (try? parse(url: url)) == nil ? url : nil
    }

    // MARK: Pieces

    /// "27.7172,85.3240" with optional spaces. Rejects anything out of range so
    /// a stray pair of numbers is not silently treated as a position.
    static func parseLatLng(_ text: String) -> CLLocationCoordinate2D? {
        let pattern = #"^\s*(-?\d{1,3}(?:\.\d+)?)\s*,\s*(-?\d{1,3}(?:\.\d+)?)\s*$"#
        guard let match = text.firstMatch(of: try! Regex(pattern)) else { return nil }
        guard let lat = Double(match[1].substring ?? ""),
              let lng = Double(match[2].substring ?? "") else { return nil }
        guard isValid(lat: lat, lng: lng) else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    static func isValid(lat: Double, lng: Double) -> Bool {
        (-90...90).contains(lat) && (-180...180).contains(lng)
    }

    /// Pulls the first http(s) URL out of shared text, which often reads like
    /// "Check out Thamel https://maps.app.goo.gl/xyz".
    static func extractURL(from text: String) -> URL? {
        if let url = URL(string: text), url.scheme?.hasPrefix("http") == true, url.host != nil {
            return url
        }
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..., in: text)
        return detector?.firstMatch(in: text, range: range)?.url
    }

    /// Coordinates appear in several places depending on how the link was made:
    ///   .../@27.7172,85.3240,15z          — map centre
    ///   ...?q=27.7172,85.3240             — query
    ///   ...?destination=27.7172,85.3240   — directions
    ///   .../data=!3d27.7172!4d85.3240     — the resolved pin, most accurate
    static func coordinate(in url: URL) -> CLLocationCoordinate2D? {
        let full = url.absoluteString

        // !3d<lat>!4d<lng> wins: it is the actual pin, not the viewport centre.
        if let m = full.firstMatch(of: try! Regex(#"!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)"#)),
           let lat = Double(m[1].substring ?? ""), let lng = Double(m[2].substring ?? ""),
           isValid(lat: lat, lng: lng) {
            return CLLocationCoordinate2D(latitude: lat, longitude: lng)
        }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        for key in ["destination", "q", "query", "center", "ll", "daddr"] {
            if let value = components?.queryItems?.first(where: { $0.name == key })?.value,
               let coordinate = parseLatLng(value) {
                return coordinate
            }
        }

        if let m = full.firstMatch(of: try! Regex(#"@(-?\d+\.\d+),(-?\d+\.\d+)"#)),
           let lat = Double(m[1].substring ?? ""), let lng = Double(m[2].substring ?? ""),
           isValid(lat: lat, lng: lng) {
            return CLLocationCoordinate2D(latitude: lat, longitude: lng)
        }

        return nil
    }

    /// Place IDs appear as query items, and in directions links as "place_id:ChIJ...".
    static func placeID(in url: URL) -> String? {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        for key in ["place_id", "destination_place_id", "query_place_id"] {
            if let value = components?.queryItems?.first(where: { $0.name == key })?.value,
               !value.isEmpty {
                return value
            }
        }
        if let m = url.absoluteString.firstMatch(of: try! Regex(#"place_id:([A-Za-z0-9_\-]+)"#)) {
            return m[1].substring.map(String.init)
        }
        return nil
    }

    /// The human-readable name Google puts in /maps/place/<Name>/...
    static func label(in url: URL) -> String? {
        let parts = url.pathComponents
        guard let i = parts.firstIndex(of: "place"), parts.index(after: i) < parts.endIndex else {
            return nil
        }
        let raw = parts[parts.index(after: i)]
        guard !raw.hasPrefix("@"), !raw.isEmpty else { return nil }
        let decoded = raw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? raw
        let cleaned = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    static func defaultLabel(for coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
    }

    // MARK: Redirects

    /// Follows a short link and parses whatever it lands on.
    ///
    /// Uses a HEAD-like GET and reads the final URL after redirects. No Google
    /// API is involved, so this costs nothing and needs no key.
    static func resolve(_ url: URL) async throws -> Destination {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        // Generic client string: never identify the rider to an outside service.
        request.setValue("KTMDash/1.0", forHTTPHeaderField: "User-Agent")

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let finalURL = response.url, finalURL != url else {
            throw ParseError.redirectFailed
        }
        return try parse(url: finalURL)
    }
}

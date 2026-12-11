import CoreLocation
import Foundation

/// Nominatim search, used when the OpenStreetMap provider is selected.
///
/// The OSMF usage policy is strict and this client is built to honour it:
/// https://operations.osmfoundation.org/policies/nominatim/
///
/// - "No heavy uses (an absolute maximum of 1 request per second)." Enforced
///   here by `minimumInterval`.
/// - "Provide a valid HTTP Referer or User-Agent identifying the application
///   (stock User-Agents as set by http libraries will not do)." Set below.
/// - **Autocomplete is forbidden.** The policy lists, under uses that are
///   "strictly forbidden and will get you banned": "Auto-complete search — This
///   is not yet supported by Nominatim and you must not implement such a
///   service on the client side using the API." The Search screen therefore
///   submits on demand in OSM mode and never types ahead.
/// - "Results must be cached on your side." A small in-memory cache does that
///   for repeated identical queries.
@MainActor
final class NominatimClient: ObservableObject {

    struct Place: Identifiable, Equatable {
        let id: String          // "osm_type/osm_id"
        let displayName: String
        let coordinate: CLLocationCoordinate2D

        static func == (a: Place, b: Place) -> Bool { a.id == b.id }
    }

    enum SearchState: Equatable {
        case idle
        case searching
        case results([Place])
        case empty
        case failed(String)
    }

    @Published private(set) var state: SearchState = .idle

    /// Identifies this app, as the policy requires. No personal detail: the
    /// rider is never identified to an outside service.
    private static let userAgent = "KTMDash/0.1 (personal motorcycle nav; contact via GitHub)"

    private static let endpoint = URL(string: "https://nominatim.openstreetmap.org/search")!
    private let minimumInterval: TimeInterval = 1.0
    private var lastRequest: Date = .distantPast
    private var cache: [String: [Place]] = [:]
    private var inFlight: Task<Void, Never>?

    /// Kathmandu valley, used to bias results when there is no GPS fix.
    private static let kathmandu = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3240)

    func cancel() {
        inFlight?.cancel()
        inFlight = nil
    }

    func reset() {
        cancel()
        state = .idle
    }

    /// Runs a search. Called only on explicit submit, never per keystroke.
    func search(_ query: String, near coordinate: CLLocationCoordinate2D?) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            state = .idle
            return
        }

        if let cached = cache[trimmed.lowercased()] {
            state = cached.isEmpty ? .empty : .results(cached)
            return
        }

        cancel()
        state = .searching
        inFlight = Task { [weak self] in
            await self?.perform(trimmed, near: coordinate)
        }
    }

    private func perform(_ query: String, near coordinate: CLLocationCoordinate2D?) async {
        // Hard rate limit: at most one request per second, policy requirement.
        let since = Date().timeIntervalSince(lastRequest)
        if since < minimumInterval {
            try? await Task.sleep(for: .seconds(minimumInterval - since))
        }
        guard !Task.isCancelled else { return }
        lastRequest = Date()

        var components = URLComponents(url: Self.endpoint, resolvingAgainstBaseURL: false)!
        let centre = coordinate ?? Self.kathmandu
        components.queryItems = [
            .init(name: "q", value: query),
            .init(name: "format", value: "jsonv2"),
            .init(name: "limit", value: "8"),
            .init(name: "countrycodes", value: "np"),
            .init(name: "addressdetails", value: "0"),
            // Bias toward the rider without hard-restricting the result set.
            .init(name: "viewbox", value: String(format: "%.4f,%.4f,%.4f,%.4f",
                                                 centre.longitude - 0.35, centre.latitude + 0.35,
                                                 centre.longitude + 0.35, centre.latitude - 0.35)),
        ]

        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled else { return }

            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                state = .failed("Nominatim returned HTTP \(http.statusCode).")
                RideLog.shared.logError("nominatim_http", "status \(http.statusCode)")
                return
            }

            let decoded = try JSONDecoder().decode([Row].self, from: data)
            let places: [Place] = decoded.compactMap { row in
                guard let lat = Double(row.lat), let lon = Double(row.lon) else { return nil }
                return Place(id: "\(row.osm_type ?? "n")/\(row.osm_id ?? 0)",
                             displayName: row.display_name,
                             coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))
            }
            cache[query.lowercased()] = places
            state = places.isEmpty ? .empty : .results(places)
            RideLog.shared.log(.nav, "nominatim_results", ["count": String(places.count)])
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed("Search failed: \(error.localizedDescription)")
            RideLog.shared.logError("nominatim_failed", error.localizedDescription)
        }
    }

    private struct Row: Decodable {
        let lat: String
        let lon: String
        let display_name: String
        let osm_type: String?
        let osm_id: Int?
    }
}

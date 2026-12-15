import CoreLocation
import Foundation
import GooglePlaces

/// Places Autocomplete (New) with per-search session tokens and location bias.
///
/// Billing note: a session is documented to conclude when a Place Details call
/// is made. KTMDash deliberately never calls Place Details — the Place ID goes
/// straight to `GMSNavigationWaypoint(placeID:title:)` — so sessions never close
/// and autocomplete is billed per request. The token is still sent so the
/// behaviour is correct if Details is ever added.
/// https://developers.google.com/maps/documentation/places/ios-sdk/place-autocomplete
@MainActor
final class PlacesService: ObservableObject {

    struct Suggestion: Identifiable, Equatable {
        let id: String          // Place ID
        let primary: String     // e.g. "Thamel"
        let secondary: String   // e.g. "Kathmandu, Nepal"
        let distanceMeters: Double?
    }

    enum SearchState: Equatable {
        case idle
        case searching
        case results([Suggestion])
        case empty
        case failed(String)
    }

    @Published private(set) var state: SearchState = .idle

    /// One token per search session: created on the first keystroke, discarded
    /// when a suggestion is chosen or the field is cleared.
    private var sessionToken: GMSAutocompleteSessionToken?
    private var debounceTask: Task<Void, Never>?

    /// Kathmandu valley, used when there is no GPS fix yet.
    private static let kathmandu = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3240)
    private static let biasRadiusMeters: CLLocationDistance = 30_000
    private static let debounce: Duration = .milliseconds(300)

    // MARK: Search

    func search(query: String, near coordinate: CLLocationCoordinate2D?) {
        debounceTask?.cancel()

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            state = .idle
            return
        }

        if sessionToken == nil {
            sessionToken = GMSAutocompleteSessionToken()
        }

        state = .searching
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            await self?.performSearch(trimmed, near: coordinate)
        }
    }

    private func performSearch(_ query: String, near coordinate: CLLocationCoordinate2D?) async {
        guard Secrets.state == .present else {
            state = .failed("No API key configured.")
            return
        }

        let request = GMSAutocompleteRequest(query: query)
        request.sessionToken = sessionToken

        let filter = GMSAutocompleteFilter()
        // locationBias lives on the filter, not on the request.
        filter.locationBias = GMSPlaceCircularLocationOption(
            coordinate ?? Self.kathmandu, Self.biasRadiusMeters)
        // Keeps results in Nepal; ccTLD values, max 15.
        filter.countries = ["np"]
        // Supplies distanceMeters on each suggestion.
        if let coordinate {
            filter.origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
        request.filter = filter

        // One billable Autocomplete request per call, because our sessions
        // never close. See the note at the top of this file.
        QuotaMeter.shared.record(.autocomplete)

        let results: [GMSAutocompleteSuggestion] = await withCheckedContinuation { continuation in
            // GMSPlacesClient methods must be called from the main thread.
            GMSPlacesClient.shared().fetchAutocompleteSuggestions(from: request) { suggestions, error in
                if let error {
                    RideLog.shared.logError("autocomplete_failed", error.localizedDescription)
                }
                continuation.resume(returning: suggestions ?? [])
            }
        }

        guard !Task.isCancelled else { return }

        // Nullability per GMSAutocompletePlaceSuggestion.h: placeID,
        // attributedFullText and attributedPrimaryText are nonnull;
        // attributedSecondaryText and distanceMeters are nullable.
        let mapped: [Suggestion] = results.compactMap { suggestion -> Suggestion? in
            guard let place = suggestion.placeSuggestion, !place.placeID.isEmpty else { return nil }
            return Suggestion(
                id: place.placeID,
                primary: place.attributedPrimaryText.string,
                secondary: place.attributedSecondaryText?.string ?? "",
                distanceMeters: place.distanceMeters?.doubleValue
            )
        }

        state = mapped.isEmpty ? .empty : .results(mapped)
    }

    // MARK: Session lifecycle

    /// Ends the current search session. Call on selection or when the field clears.
    func endSession() {
        debounceTask?.cancel()
        debounceTask = nil
        sessionToken = nil
        state = .idle
    }
}

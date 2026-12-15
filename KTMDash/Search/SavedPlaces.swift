import Foundation

/// Home and Work, the two destinations worth reaching in one tap.
///
/// Terms compliance follows `RecentDestinations`: the Place ID is kept, because
/// Google allow that indefinitely, and the label stored alongside it is our own
/// word — "Home" or "Work" — not Google's name for the place. So nothing here
/// is Google content being cached beyond what the terms permit.
///
/// That also happens to be the better label. "Home" is what the rider wants to
/// read on the dash at a junction, not "Dhapasi Marg".
@MainActor
final class SavedPlaces: ObservableObject {

    enum Slot: String, CaseIterable, Identifiable, Codable {
        case home, work

        var id: String { rawValue }

        /// The rider-facing label, and the one written to the dash.
        var label: String {
            switch self {
            case .home: return "Home"
            case .work: return "Work"
            }
        }

        var symbol: String {
            switch self {
            case .home: return "house.fill"
            case .work: return "briefcase.fill"
            }
        }
    }

    @Published private(set) var places: [String: Destination] = [:]

    private let key = "savedPlaces"
    private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        load()
    }

    subscript(slot: Slot) -> Destination? {
        places[slot.rawValue]
    }

    func isSet(_ slot: Slot) -> Bool {
        places[slot.rawValue] != nil
    }

    /// Saves `destination` under `slot`, relabelled to the slot's own word.
    func save(_ destination: Destination, to slot: Slot) {
        var stored = destination
        stored.label = slot.label
        stored.lastUsed = .now
        places[slot.rawValue] = stored
        persist()
        RideLog.shared.log(.app, "saved_place_set", [
            "slot": slot.rawValue,
            "source": destination.source.rawValue,
        ])
    }

    func clear(_ slot: Slot) {
        places.removeValue(forKey: slot.rawValue)
        persist()
        RideLog.shared.log(.app, "saved_place_cleared", ["slot": slot.rawValue])
    }

    private func load() {
        guard let data = store.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: Destination].self, from: data)
        else { return }
        places = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(places) else { return }
        store.set(data, forKey: key)
    }
}

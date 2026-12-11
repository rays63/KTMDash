import Foundation

/// Recently used destinations, stored locally.
///
/// Terms compliance: Google permits Place IDs to be cached indefinitely, but not
/// other Place content. So a recent keeps the **Place ID** and the **label the
/// rider typed or confirmed** — never Google's own name, address or any other
/// returned field.
@MainActor
final class RecentDestinations: ObservableObject {

    @Published private(set) var items: [Destination] = []

    private let key = "recentDestinations"
    private let limit = 12

    init() {
        load()
    }

    func add(_ destination: Destination) {
        var updated = destination
        updated.lastUsed = .now
        items.removeAll { $0.id == updated.id }
        items.insert(updated, at: 0)
        if items.count > limit { items = Array(items.prefix(limit)) }
        save()
    }

    func remove(_ destination: Destination) {
        items.removeAll { $0.id == destination.id }
        save()
    }

    func clear() {
        items = []
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([Destination].self, from: data)
        else { return }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

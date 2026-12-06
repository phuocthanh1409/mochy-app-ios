import Foundation
import Combine

@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published private(set) var favorites: [Track] = []
    @Published private(set) var history: [Track] = []

    private let historyLimit = 100

    private init() {
        load()
    }

    func isFavorite(_ track: Track) -> Bool {
        favorites.contains { $0.id == track.id }
    }

    func toggleFavorite(_ track: Track) {
        if isFavorite(track) {
            favorites.removeAll { $0.id == track.id }
        } else {
            favorites.insert(track, at: 0)
        }
        save()
    }

    func recordPlayed(_ track: Track) {
        history.removeAll { $0.id == track.id }
        history.insert(track, at: 0)
        if history.count > historyLimit {
            history = Array(history.prefix(historyLimit))
        }
        save()
    }

    func clearHistory() {
        history.removeAll()
        save()
    }

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("mochy-library.json")
    }

    private struct StoredLibrary: Codable {
        var favorites: [Track]
        var history: [Track]
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let stored = try? JSONDecoder().decode(StoredLibrary.self, from: data) else {
            return
        }
        favorites = stored.favorites
        history = stored.history
    }

    private func save() {
        let stored = StoredLibrary(favorites: favorites, history: history)
        guard let data = try? JSONEncoder().encode(stored) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

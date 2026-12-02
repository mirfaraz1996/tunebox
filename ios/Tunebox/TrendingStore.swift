import Foundation

/// Trending charts, built on the phone from YouTube Music searches and cached so Home works offline.
@MainActor
final class TrendingStore: ObservableObject {
    static let shared = TrendingStore()

    @Published private(set) var results: [String: [SearchResult]] = [:]
    @Published var selected: String = ""
    @Published private(set) var loading = false
    @Published private(set) var error: String?

    private var fetched: [String: Date] = [:]
    private let cacheURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("trending-v2.json")

    private struct Cache: Codable {
        var results: [String: [SearchResult]]
        var fetched: [String: Date]
        var selected: String
    }

    private init() {
        if let data = try? Data(contentsOf: cacheURL),
           let cache = try? JSONDecoder().decode(Cache.self, from: data) {
            results = cache.results
            fetched = cache.fetched
            selected = cache.selected
        }
    }

    var categories: [Genre] { Array(AppSettings.shared.orderedGenres.prefix(10)) }

    var current: [SearchResult] { results[selected] ?? [] }

    func refreshIfNeeded() async {
        if selected.isEmpty || Genre.named(selected) == nil { selected = categories.first?.id ?? "global" }
        await load(selected, force: false)
    }

    func select(_ id: String) async {
        selected = id
        save()
        await load(id, force: false)
    }

    func reload() async {
        await load(selected, force: true)
    }

    private func load(_ id: String, force: Bool) async {
        guard let genre = Genre.named(id) else { return }
        // Charts are refreshed at most every 6 hours.
        if !force, let last = fetched[id], Date().timeIntervalSince(last) < 6 * 3600, results[id] != nil { return }
        loading = true
        defer { loading = false }
        do {
            let found = try await YouTubeService.search(genre.query)
            var seen = Set<String>()
            let songs = found.filter { r in
                let okLength = r.duration.map { $0 >= 60 && $0 <= 600 } ?? true   // songs only, no mixes
                return okLength && seen.insert(r.id).inserted
            }
            results[id] = Array(songs.prefix(25))
            fetched[id] = Date()
            error = nil
            save()
        } catch {
            self.error = results[id] == nil
                ? "Couldn't load charts. Check your internet connection."
                : nil
        }
    }

    private func save() {
        let cache = Cache(results: results, fetched: fetched, selected: selected)
        if let data = try? JSONEncoder().encode(cache) { try? data.write(to: cacheURL, options: .atomic) }
    }
}

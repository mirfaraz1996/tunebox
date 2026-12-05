import Foundation

/// Small deterministic RNG so the Daily Mix stays the same all day.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

struct ArtistGroup: Identifiable {
    let name: String
    let tracks: [Track]
    var id: String { name }
}

/// Every song (downloaded or waiting) and every playlist, saved as JSON in the app's Documents folder.
/// Audio files live in Documents/Audio/<videoID>.m4a (visible in the Files app under "Tunebox").
@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published private(set) var tracks: [Track] = [] {
        didSet { rebuildCaches() }
    }
    // Derived lists, rebuilt only when tracks change (not on every screen redraw).
    private(set) var downloaded: [Track] = []
    private(set) var pending: [Track] = []
    private var saveTask: Task<Void, Never>?
    @Published private(set) var playlists: [Playlist] = []

    let audioDir: URL
    private let dbURL: URL
    private let fm = FileManager.default

    private init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        audioDir = docs.appendingPathComponent("Audio", isDirectory: true)
        dbURL = docs.appendingPathComponent("library.json")
        try? fm.createDirectory(at: audioDir, withIntermediateDirectories: true)
        load()

        // Anything interrupted when the app was closed goes back to the queue,
        // and anything whose file disappeared gets downloaded again.
        for i in tracks.indices {
            switch tracks[i].state {
            case .preparing, .downloading:
                tracks[i].state = .queued
            case .downloaded where !fm.fileExists(atPath: fileURL(for: tracks[i].id).path):
                tracks[i].state = .queued
            default:
                break
            }
            if tracks[i].state == .downloaded && tracks[i].fileSize == nil {
                tracks[i].fileSize = measuredSize(tracks[i].id)
            }
        }
        save()
        rebuildCaches()
    }

    // MARK: Queries

    func fileURL(for id: String) -> URL { audioDir.appendingPathComponent("\(id).m4a") }

    func track(_ id: String) -> Track? { tracks.first { $0.id == id } }

    private func rebuildCaches() {
        downloaded = tracks.filter { $0.state == .downloaded }.sorted { $0.addedAt > $1.addedAt }
        pending = tracks.filter { $0.state != .downloaded }.sorted { $0.addedAt < $1.addedAt }
    }

    var nextQueued: Track? { pending.first { $0.state == .queued } }

    func tracks(in playlist: Playlist) -> [Track] {
        playlist.trackIDs.compactMap { id in tracks.first { $0.id == id } }
    }

    func playlist(_ id: UUID) -> Playlist? { playlists.first { $0.id == id } }

    var favorites: [Track] { downloaded.filter(\.isFavorite) }

    var recentlyPlayed: [Track] {
        downloaded.filter { $0.lastPlayed != nil }
            .sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
    }

    var mostPlayed: [Track] {
        downloaded.filter { $0.plays > 0 }.sorted { $0.plays > $1.plays }
    }

    /// Songs grouped by artist, biggest collections first.
    var artists: [ArtistGroup] {
        Dictionary(grouping: downloaded, by: \.artist)
            .map { ArtistGroup(name: $0.key, tracks: $0.value) }
            .sorted { $0.tracks.count != $1.tracks.count ? $0.tracks.count > $1.tracks.count : $0.name < $1.name }
    }

    var totalSize: Int64 { totalBytes(downloaded) }

    func measuredSize(_ id: String) -> Int64? {
        guard let attrs = try? fm.attributesOfItem(atPath: fileURL(for: id).path),
              let size = attrs[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    var storageUsed: Int64 {
        let files = (try? fm.contentsOfDirectory(at: audioDir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { sum, url in
            sum + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    // MARK: Songs

    /// Adds a song to the download queue. Returns false if it's already there.
    @discardableResult
    func enqueue(id: String, title: String? = nil, artist: String? = nil, duration: Double? = nil) -> Bool {
        if let i = tracks.firstIndex(where: { $0.id == id }) {
            guard tracks[i].state == .failed else { return false }
            tracks[i].state = .queued
            tracks[i].errorMessage = nil
            save()
            return true
        }
        tracks.append(Track(id: id,
                            title: title ?? "YouTube link",
                            artist: artist ?? "Details arrive when the server is online",
                            duration: duration,
                            state: .queued,
                            addedAt: Date(),
                            errorMessage: nil))
        save()
        return true
    }

    func update(_ id: String, _ change: (inout Track) -> Void) {
        guard let i = tracks.firstIndex(where: { $0.id == id }) else { return }
        change(&tracks[i])
        save()
    }

    func toggleFavorite(_ id: String) {
        update(id) { $0.favorite = !$0.isFavorite }
    }

    func markPlayed(_ id: String) {
        update(id) {
            $0.playCount = $0.plays + 1
            $0.lastPlayed = Date()
        }
    }

    /// Download a song again (e.g. in a better quality). The old file stays playable until the new one lands.
    func requeue(_ id: String) {
        update(id) { $0.state = .queued; $0.errorMessage = nil; $0.cloudQueued = nil }
    }

    /// Favourites + most played + a few random picks, shuffled: changes every day.
    var dailyMix: [Track] {
        let day: Int = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 1
        var seed = SeededGenerator(seed: UInt64(day))
        var core: [Track] = []
        var picked = Set<String>()
        let candidates: [Track] = favorites + Array(mostPlayed.prefix(15))
        for t in candidates where core.count < 25 && !picked.contains(t.id) {
            core.append(t)
            picked.insert(t.id)
        }
        let others: [Track] = downloaded.filter { !picked.contains($0.id) }
        let extras: [Track] = Array(others.shuffled(using: &seed).prefix(10))
        let mix: [Track] = core + extras
        return mix.shuffled(using: &seed)
    }

    /// Songs you haven't played for two weeks (or never).
    var rediscover: [Track] {
        let cutoff = Date().addingTimeInterval(-14 * 86400)
        return downloaded.filter { ($0.lastPlayed ?? .distantPast) < cutoff && $0.addedAt < cutoff }
    }

    func retry(_ id: String) {
        update(id) { $0.state = .queued; $0.errorMessage = nil }
    }

    func delete(_ id: String) {
        try? fm.removeItem(at: fileURL(for: id))
        try? fm.removeItem(at: Artwork.localURL(id))
        tracks.removeAll { $0.id == id }
        for i in playlists.indices { playlists[i].trackIDs.removeAll { $0 == id } }
        save()
    }

    // MARK: Playlists

    func createPlaylist(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        playlists.append(Playlist(id: UUID(), name: trimmed, trackIDs: []))
        save()
    }

    func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func renamePlaylist(_ id: UUID, to name: String) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        playlists[i].name = trimmed
        save()
    }

    func add(_ trackID: String, to playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }),
              !playlists[i].trackIDs.contains(trackID) else { return }
        playlists[i].trackIDs.append(trackID)
        save()
    }

    func removeTracks(at offsets: IndexSet, from playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[i].trackIDs.remove(atOffsets: offsets)
        save()
    }

    func moveTracks(from source: IndexSet, to destination: Int, in playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[i].trackIDs.move(fromOffsets: source, toOffset: destination)
        save()
    }

    // MARK: Persistence

    private struct Database: Codable {
        var tracks: [Track]
        var playlists: [Playlist]
    }

    private func load() {
        guard let data = try? Data(contentsOf: dbURL),
              let db = try? JSONDecoder().decode(Database.self, from: data) else { return }
        tracks = db.tracks
        playlists = db.playlists
    }

    /// Saves shortly after the last change, off the main thread (many quick changes = one write).
    private func save() {
        saveTask?.cancel()
        let db = Database(tracks: tracks, playlists: playlists)
        let url = dbURL
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            if let data = try? JSONEncoder().encode(db) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    /// Write immediately (called when the app goes to the background).
    func flush() {
        saveTask?.cancel()
        let db = Database(tracks: tracks, playlists: playlists)
        if let data = try? JSONEncoder().encode(db) {
            try? data.write(to: dbURL, options: .atomic)
        }
    }
}

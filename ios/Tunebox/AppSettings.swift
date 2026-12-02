import SwiftUI

/// A music style: used for the Trending charts, the Browse tiles in Search and onboarding.
struct Genre: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let query: String          // what we search for to build its chart
    let colors: [Color]

    static func c(_ hex: UInt32) -> Color { AppTheme.rgb(hex) }

    static let all: [Genre] = [
        Genre(id: "global", name: "Global Hits", icon: "globe.americas.fill", query: "top hits this week", colors: [c(0x1FD661), c(0x0E7A4A)]),
        Genre(id: "pakistan", name: "Pakistan", icon: "flag.fill", query: "top pakistani songs 2026", colors: [c(0x11998E), c(0x0B5D3B)]),
        Genre(id: "bollywood", name: "Bollywood", icon: "film.fill", query: "latest bollywood songs", colors: [c(0xFF6A3D), c(0xC2185B)]),
        Genre(id: "punjabi", name: "Punjabi", icon: "music.mic", query: "latest punjabi songs", colors: [c(0xF7B733), c(0xFC4A1A)]),
        Genre(id: "sufi", name: "Sufi & Qawwali", icon: "hands.clap.fill", query: "best sufi qawwali", colors: [c(0x8E6E53), c(0x3E2723)]),
        Genre(id: "coke", name: "Coke Studio", icon: "guitars.fill", query: "coke studio pakistan", colors: [c(0xE53935), c(0x8E0000)]),
        Genre(id: "pop", name: "Pop", icon: "sparkles", query: "new pop songs this week", colors: [c(0xFF5FA2), c(0x8A5CF6)]),
        Genre(id: "hiphop", name: "Hip-Hop", icon: "beats.headphones", query: "new hip hop songs this week", colors: [c(0x434343), c(0x000000)]),
        Genre(id: "anime", name: "Anime", icon: "star.fill", query: "popular anime openings full", colors: [c(0xFF3DCB), c(0x3D5AFE)]),
        Genre(id: "kpop", name: "K-Pop", icon: "heart.fill", query: "new kpop songs this week", colors: [c(0xFF9A9E), c(0xA18CD1)]),
        Genre(id: "lofi", name: "Lo-fi & Chill", icon: "cup.and.saucer.fill", query: "lofi chill beats", colors: [c(0x5C6BC0), c(0x283593)]),
        Genre(id: "rock", name: "Rock", icon: "bolt.fill", query: "best rock songs", colors: [c(0x616161), c(0xB71C1C)]),
        Genre(id: "edm", name: "Electronic", icon: "waveform", query: "new edm songs this week", colors: [c(0x00C9FF), c(0x92FE9D)]),
        Genre(id: "arabic", name: "Arabic", icon: "moon.stars.fill", query: "top arabic songs", colors: [c(0xC79081), c(0x6D4C41)]),
        Genre(id: "classics", name: "Classics", icon: "record.circle", query: "greatest hits 80s 90s", colors: [c(0xD4A373), c(0x6B4F2C)]),
        Genre(id: "workout", name: "Workout", icon: "figure.run", query: "workout music hits", colors: [c(0xFF512F), c(0xDD2476)]),
        Genre(id: "sleep", name: "Sleep & Focus", icon: "moon.zzz.fill", query: "calm piano focus music", colors: [c(0x0F2027), c(0x2C5364)]),
        Genre(id: "romance", name: "Romantic", icon: "heart.circle.fill", query: "romantic songs", colors: [c(0xEE9CA7), c(0xFFDDE1)]),
    ]

    static func named(_ id: String) -> Genre? { all.first { $0.id == id } }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var quality: DownloadQuality {
        didSet { UserDefaults.standard.set(quality.rawValue, forKey: "quality") }
    }
    /// The genres the user picked; they lead the Trending charts.
    @Published var genres: [String] {
        didSet { UserDefaults.standard.set(genres, forKey: "genres") }
    }
    @Published var userName: String {
        didSet { UserDefaults.standard.set(userName, forKey: "userName") }
    }

    private init() {
        let d = UserDefaults.standard
        quality = DownloadQuality(rawValue: d.string(forKey: "quality") ?? "") ?? .enhanced
        genres = d.stringArray(forKey: "genres") ?? ["global", "pakistan", "bollywood", "pop"]
        userName = d.string(forKey: "userName") ?? ""
    }

    /// Picked genres first, then the rest.
    var orderedGenres: [Genre] {
        let picked = genres.compactMap(Genre.named)
        return picked + Genre.all.filter { !genres.contains($0.id) }
    }
}

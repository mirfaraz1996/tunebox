import Foundation

enum TrackState: String, Codable {
    case queued       // waiting for the server
    case preparing    // server is downloading from YouTube
    case downloading  // phone is pulling the file from the server
    case downloaded   // on the phone, playable offline
    case failed       // server reported a real error (e.g. video unavailable)
}

struct Track: Identifiable, Codable, Equatable {
    let id: String          // YouTube video id
    var title: String
    var artist: String
    var duration: Double?
    var state: TrackState
    var addedAt: Date
    var errorMessage: String?
    // Added in v2 (optional so older libraries still load)
    var favorite: Bool? = nil
    var playCount: Int? = nil
    var lastPlayed: Date? = nil
    var fileSize: Int64? = nil
    // Added in v3
    var quality: String? = nil          // enhanced | lossless | original
    var enhanceSteps: [String]? = nil   // what the server's enhancer did
    var enhanceSource: String? = nil    // e.g. "OPUS 135 kbps"
    var cloudQueued: Bool? = nil        // waiting in the Cloudflare queue for the PC

    var isFavorite: Bool { favorite ?? false }

    var qualityBadge: String? {
        switch quality ?? "" {
        case "lossless": return "LOSSLESS"
        case "enhanced": return "HQ+"
        default: return nil
        }
    }
    var plays: Int { playCount ?? 0 }
}

struct Playlist: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var trackIDs: [String]
}

struct SearchResult: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let artist: String
    let duration: Double?

    var thumbnailURL: URL? { URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") }
}

struct TrendingCategory: Identifiable, Codable, Hashable {
    let id: String
    let name: String
}

enum DownloadQuality: String, CaseIterable, Identifiable {
    case enhanced, lossless, original
    var id: String { rawValue }

    var title: String {
        switch self {
        case .enhanced: return "Smart Enhance"
        case .lossless: return "Lossless"
        case .original: return "Original"
        }
    }

    var detail: String {
        switch self {
        case .enhanced: return "Restores missing highs, fixes overloads, evens out volume. AAC 256 kbps, about 8 MB per song."
        case .lossless: return "Same enhancement, saved as ALAC lossless. Best possible quality, about 30 MB per song."
        case .original: return "YouTube's audio exactly as it is. Smallest files, about 4 MB per song."
        }
    }

    var icon: String {
        switch self {
        case .enhanced: return "wand.and.stars"
        case .lossless: return "waveform.badge.plus"
        case .original: return "waveform"
        }
    }
}

/// Live progress for one download.
struct DownloadProgress: Equatable {
    var stage: String? = nil         // "Finding the best audio", "Downloading", "Enhancing"
    var serverFraction: Double = 0   // preparation (stream lookup)
    var received: Int64 = 0          // bytes downloaded
    var total: Int64 = 0
    var onPhone = false
    var enhanceFraction: Double? = nil

    /// 0...1 across the whole job: lookup 5%, download 70%, enhance 25%.
    var overall: Double {
        if let e = enhanceFraction { return 0.75 + 0.25 * min(max(e, 0), 1) }
        if total > 0 { return 0.05 + 0.7 * min(Double(received) / Double(total), 1) }
        return 0.05 * min(max(serverFraction, 0), 1)
    }
}

enum YouTubeLink {
    /// Pulls the video id out of youtube.com / youtu.be / music.youtube.com / shorts links.
    static func videoID(from input: String) -> String? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.lowercased().contains("youtu") else { return nil }
        if !s.contains("://") { s = "https://" + s }
        guard let comps = URLComponents(string: s), let host = comps.host?.lowercased() else { return nil }

        if host.hasSuffix("youtu.be") {
            let first = comps.path.split(separator: "/").first.map(String.init) ?? ""
            return valid(first)
        }
        if host.hasSuffix("youtube.com") {
            if let v = comps.queryItems?.first(where: { $0.name == "v" })?.value {
                return valid(v)
            }
            let parts = comps.path.split(separator: "/").map(String.init)
            if parts.count >= 2, ["shorts", "embed", "live", "v"].contains(parts[0]) {
                return valid(parts[1])
            }
        }
        return nil
    }

    private static func valid(_ id: String) -> String? {
        id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil ? id : nil
    }
}

/// Total size of a list of songs.
func totalBytes(_ tracks: [Track]) -> Int64 {
    var sum: Int64 = 0
    for t in tracks { sum += t.fileSize ?? 0 }
    return sum
}

func formatBytes(_ bytes: Int64) -> String {
    let f = ByteCountFormatter()
    f.allowedUnits = bytes >= 1_000_000_000 ? [.useGB] : [.useMB]
    f.countStyle = .file
    return f.string(fromByteCount: bytes)
}

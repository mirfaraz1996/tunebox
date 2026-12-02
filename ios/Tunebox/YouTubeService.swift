import Foundation
import YouTubeKit

enum DownloadError: LocalizedError {
    case noAudio
    case http(Int)
    case emptyFile

    var errorDescription: String? {
        switch self {
        case .noAudio: return "YouTube didn't offer an audio stream for this one."
        case .http(let code): return code == 403 ? "YouTube refused the download (403). Try again in a bit." : "Download failed (HTTP \(code))."
        case .emptyFile: return "The download came back empty."
        }
    }
}

/// Everything that talks to YouTube, straight from the iPhone (no server needed).
///  - Streams: YouTubeKit, with its remote fallback for days when YouTube changes something.
///  - Search: YouTube Music's song search first (cleanest results), regular YouTube search as fallback.
///  - Downloads: fetched in 4 MB ranges, which avoids YouTube's per-connection throttling.
enum YouTubeService {
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: cfg)
    }()

    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    // MARK: Streams

    struct AudioSource {
        let stream: YouTubeKit.Stream
        let title: String?
    }

    /// Best natively playable audio-only stream (AAC in M4A) for a video.
    static func bestAudio(for id: String) async throws -> AudioSource {
        let video = YouTube(videoID: id, methods: [.local, .remote])
        let streams = try await video.streams
        let candidates = streams.filterAudioOnly().filter { $0.fileExtension == .m4a && $0.isNativelyPlayable }
        guard let best = candidates.highestAudioBitrateStream() else { throw DownloadError.noAudio }
        let meta = try? await video.metadata
        return AudioSource(stream: best, title: meta?.title)
    }

    /// Downloads `url` to `dest` in ranged chunks, reporting (bytesDone, bytesTotal).
    static func download(_ url: URL, to dest: URL, progress: @escaping @Sendable (Int64, Int64) -> Void) async throws {
        let fm = FileManager.default
        try? fm.removeItem(at: dest)
        fm.createFile(atPath: dest.path, contents: nil)
        let handle = try FileHandle(forWritingTo: dest)
        defer { try? handle.close() }

        let chunk: Int64 = 4 * 1024 * 1024
        var offset: Int64 = 0
        var total: Int64 = -1
        while total < 0 || offset < total {
            try Task.checkCancellation()
            var req = URLRequest(url: url)
            req.setValue("bytes=\(offset)-\(offset + chunk - 1)", forHTTPHeaderField: "Range")
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

            var attempt = 0
            var result: (Data, URLResponse)?
            while result == nil {
                do {
                    result = try await session.data(for: req)
                } catch {
                    attempt += 1
                    if attempt >= 3 || error is CancellationError { throw error }
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
                }
            }
            guard let received = result, let http = received.1 as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            let data = received.0
            if http.statusCode == 416 { break }
            guard http.statusCode == 206 || http.statusCode == 200 else { throw DownloadError.http(http.statusCode) }

            if total < 0 {
                if http.statusCode == 206, let range = http.value(forHTTPHeaderField: "Content-Range"),
                   let slash = range.lastIndex(of: "/"), let t = Int64(range[range.index(after: slash)...]) {
                    total = t
                } else {
                    total = Int64(data.count)
                }
            }
            try handle.write(contentsOf: data)
            offset += Int64(data.count)
            progress(offset, total)
            if http.statusCode == 200 || data.isEmpty { break }
        }
        if offset == 0 { throw DownloadError.emptyFile }
    }

    // MARK: Search

    static func search(_ query: String) async throws -> [SearchResult] {
        if let songs = try? await musicSearch(query), !songs.isEmpty { return songs }
        return try await webSearch(query)
    }

    /// YouTube Music search: returns songs and music videos with clean title / artist / duration.
    static func musicSearch(_ query: String) async throws -> [SearchResult] {
        let body: [String: Any] = [
            "context": ["client": ["clientName": "WEB_REMIX", "clientVersion": "1.20251124.01.00", "hl": "en", "gl": region]],
            "query": query,
        ]
        let json = try await post("https://music.youtube.com/youtubei/v1/search?prettyPrint=false", body: body,
                                  origin: "https://music.youtube.com", clientName: "67", clientVersion: "1.20251124.01.00")
        var results: [SearchResult] = []
        var seen = Set<String>()
        for item in findAll("musicResponsiveListItemRenderer", in: json) {
            guard let id = firstString("videoId", in: item), isVideoID(id), !seen.contains(id) else { continue }
            let columns = (item["flexColumns"] as? [[String: Any]]) ?? []
            let texts: [[String]] = columns.map { col in
                let runs = (((col["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any])?["runs"] as? [[String: Any]]) ?? []
                return runs.compactMap { $0["text"] as? String }
            }
            guard let title = texts.first?.joined(), !title.isEmpty else { continue }
            let details = texts.dropFirst().flatMap { $0 }.filter { $0 != " • " && $0 != " & " && $0 != ", " }
            let kinds: Set<String> = ["Song", "Video", "Episode", "Podcast", "Album", "Single", "EP", "Artist", "Playlist"]
            if let kind = details.first, ["Episode", "Podcast"].contains(kind) { continue }
            let duration = details.last(where: { parseDuration($0) != nil }).flatMap(parseDuration)
            let artist = details.first(where: { !kinds.contains($0) && parseDuration($0) == nil && !$0.hasSuffix(" views") && !$0.hasSuffix(" plays") }) ?? ""
            seen.insert(id)
            results.append(SearchResult(id: id, title: title, artist: artist, duration: duration))
        }
        return results
    }

    /// Regular YouTube video search (fallback).
    static func webSearch(_ query: String) async throws -> [SearchResult] {
        let body: [String: Any] = [
            "context": ["client": ["clientName": "WEB", "clientVersion": "2.20251124.01.00", "hl": "en", "gl": region]],
            "query": query,
            "params": "EgIQAQ%3D%3D",   // videos only
        ]
        let json = try await post("https://www.youtube.com/youtubei/v1/search?prettyPrint=false", body: body,
                                  origin: "https://www.youtube.com", clientName: "1", clientVersion: "2.20251124.01.00")
        var results: [SearchResult] = []
        var seen = Set<String>()
        for v in findAll("videoRenderer", in: json) {
            guard let id = v["videoId"] as? String, isVideoID(id), !seen.contains(id) else { continue }
            let title = runsText(v["title"]) ?? id
            let owner = runsText(v["ownerText"]) ?? runsText(v["longBylineText"]) ?? ""
            let length = (v["lengthText"] as? [String: Any])?["simpleText"] as? String
            seen.insert(id)
            results.append(SearchResult(id: id, title: title, artist: cleanChannel(owner),
                                        duration: length.flatMap(parseDuration)))
        }
        return results
    }

    // MARK: Helpers

    private static var region: String {
        Locale.current.region?.identifier ?? "US"
    }

    private static func post(_ url: String, body: [String: Any], origin: String,
                             clientName: String, clientVersion: String) async throws -> Any {
        guard let u = URL(string: url) else { throw URLError(.badURL) }
        var req = URLRequest(url: u, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        req.setValue(origin + "/", forHTTPHeaderField: "Referer")
        req.setValue(clientName, forHTTPHeaderField: "X-YouTube-Client-Name")
        req.setValue(clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw DownloadError.http(http.statusCode)
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    /// Every dictionary stored under `key`, anywhere in the JSON tree.
    static func findAll(_ key: String, in node: Any) -> [[String: Any]] {
        var out: [[String: Any]] = []
        func walk(_ n: Any) {
            if let dict = n as? [String: Any] {
                for (k, v) in dict {
                    if k == key, let d = v as? [String: Any] { out.append(d) } else { walk(v) }
                }
            } else if let arr = n as? [Any] {
                for v in arr { walk(v) }
            }
        }
        walk(node)
        return out
    }

    static func firstString(_ key: String, in node: Any) -> String? {
        if let dict = node as? [String: Any] {
            if let s = dict[key] as? String { return s }
            for v in dict.values { if let s = firstString(key, in: v) { return s } }
        } else if let arr = node as? [Any] {
            for v in arr { if let s = firstString(key, in: v) { return s } }
        }
        return nil
    }

    private static func runsText(_ node: Any?) -> String? {
        guard let dict = node as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String { return simple }
        let runs = (dict["runs"] as? [[String: Any]]) ?? []
        let text = runs.compactMap { $0["text"] as? String }.joined()
        return text.isEmpty ? nil : text
    }

    static func parseDuration(_ s: String) -> Double? {
        let parts = s.split(separator: ":")
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        return parts.reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }

    static func isVideoID(_ s: String) -> Bool {
        s.count == 11 && s.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }

    static func cleanChannel(_ name: String) -> String {
        var n = name.trimmingCharacters(in: .whitespaces)
        for suffix in [" - Topic", "VEVO", " Official"] where n.hasSuffix(suffix) {
            n = String(n.dropLast(suffix.count))
        }
        return n
    }

    /// "Artist - Song (Official Video)" → ("Song", "Artist"), for pasted links.
    static func splitTitle(_ raw: String) -> (title: String, artist: String?) {
        var title = raw
        for junk in [" (Official Video)", " (Official Audio)", " (Official Music Video)", " [Official Video]",
                     " (Lyrics)", " (Lyric Video)", " (Audio)", " [Official Audio]", " (Visualizer)"] {
            title = title.replacingOccurrences(of: junk, with: "", options: .caseInsensitive)
        }
        if let range = title.range(of: " - ") {
            let artist = String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let song = String(title[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !artist.isEmpty && !song.isEmpty { return (song, artist) }
        }
        return (title.trimmingCharacters(in: .whitespaces), nil)
    }
}

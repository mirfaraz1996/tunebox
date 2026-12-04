import Foundation
import Network
import UIKit
import BackgroundTasks
import YouTubeKit

/// Downloads and enhances songs right on the iPhone.
/// Songs wait in the queue while there's no internet and continue automatically when it's back:
/// checked when the network changes, when the app opens, every 30 s while open, and now and then
/// in the background (iOS decides when).
@MainActor
final class DownloadManager: ObservableObject {
    static let shared = DownloadManager()

    enum ServerStatus: Equatable {
        case online, offline
        var canQueue: Bool { true }
    }

    @Published private(set) var status: ServerStatus = .online
    @Published private(set) var isWorking = false
    @Published private(set) var progress: [String: DownloadProgress] = [:]

    private var timer: Timer?
    private var running: Task<Void, Never>?
    private let monitor = NWPathMonitor()
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                self?.status = online ? .online : .offline
                if online { self?.kick() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "tunebox.network-monitor"))
    }

    /// Called when the app becomes active.
    func start() {
        kick()
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.kick() }
            }
        }
    }

    /// Queue a search/trending result (or retry it if it failed) and start downloading.
    func add(_ r: SearchResult) {
        let library = LibraryStore.shared
        if library.track(r.id)?.state == .failed {
            library.retry(r.id)
        } else {
            library.enqueue(id: r.id, title: r.title,
                            artist: r.artist.isEmpty ? "Unknown artist" : r.artist, duration: r.duration)
        }
        kick()
    }

    func kick() {
        guard running == nil else { return }
        running = Task {
            await self.processQueue()
            self.running = nil
        }
    }

    func processQueue() async {
        let library = LibraryStore.shared
        guard status == .online, library.nextQueued != nil else { return }

        isWorking = true
        beginBackgroundTime()
        defer {
            isWorking = false
            endBackgroundTime()
        }

        let ids = library.pending.filter { $0.state == .queued }.map(\.id)
        for id in ids {
            guard !Task.isCancelled, status == .online else { break }
            guard library.track(id)?.state == .queued else { continue }
            await download(id)
        }
    }

    private func download(_ id: String) async {
        let library = LibraryStore.shared
        let quality = AppSettings.shared.quality
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("tunebox-\(id)", isDirectory: true)
        try? fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        library.update(id) { $0.state = .preparing; $0.errorMessage = nil }
        setProgress(id) { $0 = DownloadProgress(stage: "Finding the best audio", serverFraction: 0.3) }

        do {
            // 1. Find the best audio stream (on-device, with YouTubeKit's remote fallback).
            let source = try await YouTubeService.bestAudio(for: id)
            if let raw = source.title, library.track(id)?.title == "YouTube link" {
                let parsed = YouTubeService.splitTitle(raw)
                library.update(id) {
                    $0.title = parsed.title
                    $0.artist = parsed.artist ?? "YouTube"
                }
            }
            try await source.stream.waitUntilAvailable()

            // 2. Download it in ranged chunks.
            library.update(id) { $0.state = .downloading }
            setProgress(id) { $0.stage = "Downloading"; $0.serverFraction = 1 }
            let raw = work.appendingPathComponent("source.m4a")
            try await YouTubeService.download(source.stream.url, to: raw) { done, total in
                Task { @MainActor in DownloadManager.shared.byteProgress(id, received: done, total: total) }
            }
            _ = await Artwork.load(id)

            // 3. Smart Enhance (off the main thread), or keep the original.
            let dest = library.fileURL(for: id)
            var steps: [String] = ["Kept YouTube's original audio"]
            var sourceName = "YouTube AAC"
            if quality == .original {
                // Rewrap without re-encoding; if that ever fails, convert to a clean AAC file instead.
                let out = work.appendingPathComponent("original.m4a")
                if await AudioEnhancer.remux(raw, to: out) == false {
                    let result = try await Task.detached(priority: .userInitiated) { () -> EnhanceResult in
                        try AudioEnhancer.process(input: raw, output: out, lossless: false, enhance: false) { _ in }
                    }.value
                    sourceName = result.source
                }
                try? fm.removeItem(at: dest)
                try fm.moveItem(at: out, to: dest)
            } else {
                setProgress(id) { $0.stage = "Enhancing"; $0.enhanceFraction = 0 }
                let out = work.appendingPathComponent("enhanced.m4a")
                let lossless = quality == .lossless
                let result = try await Task.detached(priority: .userInitiated) { () -> EnhanceResult in
                    try AudioEnhancer.process(input: raw, output: out, lossless: lossless) { f in
                        Task { @MainActor in DownloadManager.shared.enhanceProgress(id, f) }
                    }
                }.value
                // Safety net: never keep an enhanced file that came out silent or unreadable.
                if let peak = AudioEnhancer.filePeak(out), peak > 0.001 {
                    try? fm.removeItem(at: dest)
                    try fm.moveItem(at: out, to: dest)
                    steps = result.steps
                    sourceName = result.source
                } else {
                    let fallback = work.appendingPathComponent("original.m4a")
                    guard await AudioEnhancer.remux(raw, to: fallback) else { throw EnhanceError.unreadable }
                    try? fm.removeItem(at: dest)
                    try fm.moveItem(at: fallback, to: dest)
                    steps = ["Enhancement didn't work for this song, so the original audio was kept"]
                }
            }
            progress[id] = nil

            if library.track(id) == nil {
                try? fm.removeItem(at: dest)   // removed from the queue while downloading
                return
            }
            let size = library.measuredSize(id)
            library.update(id) {
                $0.state = .downloaded
                $0.addedAt = Date()
                $0.quality = quality.rawValue
                $0.enhanceSteps = steps
                $0.enhanceSource = sourceName
                $0.cloudQueued = nil
                if let size { $0.fileSize = size }
            }
            PlayerController.shared.fileReplaced(id)
            Haptics.success()
        } catch {
            progress[id] = nil
            if Self.isTemporary(error) {
                library.update(id) { $0.state = .queued }
            } else {
                library.update(id) { $0.state = .failed; $0.errorMessage = Self.describe(error) }
            }
        }
    }

    private static func isTemporary(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let url = error as? URLError {
            return [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
                    .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff,
                    .cancelled].contains(url.code)
        }
        return false
    }

    private static func describe(_ error: Error) -> String {
        if let e = error as? LocalizedError, let text = e.errorDescription { return text }
        let text = String(describing: error)
        if text.localizedCaseInsensitiveContains("unavailable") { return "This video isn't available." }
        if text.localizedCaseInsensitiveContains("age") { return "This video is age-restricted." }
        if text.localizedCaseInsensitiveContains("login") { return "YouTube wants a sign-in for this one." }
        return "Couldn't download this one (\(text.prefix(80)))."
    }

    private func setProgress(_ id: String, _ change: (inout DownloadProgress) -> Void) {
        var p = progress[id] ?? DownloadProgress()
        change(&p)
        if p != progress[id] { progress[id] = p }
    }

    /// Called often while downloading; only publish visible changes.
    fileprivate func byteProgress(_ id: String, received: Int64, total: Int64) {
        guard var p = progress[id] else { return }
        let step = max(total / 100, 64_000)
        if total == p.total && received - p.received < step && received < total { return }
        p.received = received
        p.total = max(total, 0)
        p.onPhone = true
        progress[id] = p
    }

    fileprivate func enhanceProgress(_ id: String, _ f: Double) {
        setProgress(id) { $0.enhanceFraction = f }
    }

    // Ask iOS for a little extra time to finish if the app is sent to the background mid-download.
    private func beginBackgroundTime() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "tunebox-downloads") { [weak self] in
            Task { @MainActor in
                self?.running?.cancel()
                self?.endBackgroundTime()
            }
        }
    }

    private func endBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

/// Lets iOS wake the app now and then to continue the queue while it's closed.
enum BackgroundRefresh {
    static let identifier = "com.tunebox.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            handle(task)
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task { @MainActor in
            await DownloadManager.shared.processQueue()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
        }
    }
}

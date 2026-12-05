import AVFoundation
import MediaPlayer
import UIKit

/// Plays downloaded songs with two interchangeable backends:
///
///  • Studio (AVAudioEngine): file ─▶ player (8D pan) ─▶ rate converter ─▶ time/pitch (vibes) ─▶ 10-band EQ ─▶ reverb ─▶ out
///    All effects run at the output device's own sample rate (speaker 48 kHz, Bluetooth often 44.1 kHz).
///    Needed for Sound Studio. If it can't start, or produces no sound within a second, Tunebox
///    switches to the simple backend automatically and says why in Sound Studio.
///  • Simple (AVPlayer): Apple's standard player. Always works; no effects.
///
/// Also handles background audio, lock-screen / Control Center / car controls, interruptions,
/// headphone unplugging, shuffle, repeat, 8D panning and the sleep timer.
/// Playback position, kept separate so only the progress bar and player screen redraw while a
/// song plays (not every list on every screen).
@MainActor
final class PlaybackClock: ObservableObject {
    @Published var time: Double = 0
    @Published var duration: Double = 0
}

@MainActor
final class PlayerController: ObservableObject {
    static let shared = PlayerController()

    enum RepeatMode { case off, all, one }
    enum Backend { case studio, simple }

    @Published private(set) var queue: [Track] = []
    @Published private(set) var index: Int = 0
    @Published private(set) var isPlaying = false
    let clock = PlaybackClock()
    private var position: Double = 0

    /// Current position (exact); the clock is updated a few times a second for the UI.
    var currentTime: Double {
        get { position }
        set {
            position = newValue
            if abs(clock.time - newValue) >= 0.2 || newValue == 0 { clock.time = newValue }
        }
    }

    var duration: Double {
        get { clock.duration }
        set { if clock.duration != newValue { clock.duration = newValue } }
    }
    @Published private(set) var shuffle = false
    @Published private(set) var repeatMode: RepeatMode = .off
    @Published private(set) var sleepEnd: Date?
    @Published private(set) var sleepAfterSong = false
    /// Which backend is playing, and why Studio isn't (if it isn't).
    @Published private(set) var backend: Backend = .studio
    @Published private(set) var audioIssue: String?

    // Studio backend
    // Created lazily, after the audio session is configured (an engine made earlier can bind
    // to the wrong output format and play silently until the route changes).
    private lazy var engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let converter = AVAudioMixerNode()   // converts the song's rate to the device's rate
    private let timePitch = AVAudioUnitTimePitch()
    private let eq = AVAudioUnitEQ(numberOfBands: 10)
    private let reverb = AVAudioUnitReverb()
    private var file: AVAudioFile?
    private var connectedFormat: AVAudioFormat?
    private var connectedRate: Double = 0
    private var startFrame: AVAudioFramePosition = 0
    private var scheduleToken = 0

    // Simple backend
    private let simple = AVPlayer()
    private var simpleTimeObserver: Any?

    private var ticker: Timer?
    private var spatialPhase: Double = 0
    private var sleepTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    var current: Track? { queue.indices.contains(index) ? queue[index] : nil }

    private init() {
        configureSession()
        if UserDefaults.standard.bool(forKey: "player.forceSimple") {
            backend = .simple
            audioIssue = "Simple player chosen in Sound Studio."
        }

        engine.attach(node)
        engine.attach(converter)
        engine.attach(timePitch)
        engine.attach(eq)
        engine.attach(reverb)
        reverb.loadFactoryPreset(.largeHall)
        for (i, band) in eq.bands.enumerated() {
            band.filterType = i == 0 ? .lowShelf : (i == 9 ? .highShelf : .parametric)
            band.frequency = EQPreset.bands[i]
            band.bandwidth = 1.0
            band.bypass = false
        }
        applySound()
        setupRemoteCommands()

        simpleTimeObserver = simple.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            let seconds = time.seconds
            Task { @MainActor in self?.simpleTick(seconds) }
        }

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] note in
            let item = note.object as AnyObject?
            Task { @MainActor in
                guard let self, self.backend == .simple, item === self.simple.currentItem else { return }
                self.itemFinished()
            }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in self?.handleInterruption(typeRaw: typeRaw, optionsRaw: optionsRaw) }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in
                // Pause when headphones are unplugged / Bluetooth disconnects, like every music app.
                if reasonRaw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    self?.pause()
                }
            }
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            // Output changed (car Bluetooth, AirPlay, AirPods…): the engine stops itself; carry on where we were.
            Task { @MainActor in self?.recoverEngine() }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.configureSession()
                self?.recoverEngine()
            }
        })
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    // MARK: Playback control

    /// Play a list of downloaded songs starting at `startAt`.
    func play(_ tracks: [Track], startAt start: Int = 0, shuffled: Bool = false) {
        var list = tracks.filter { $0.state == .downloaded }
        guard !list.isEmpty else { return }
        var startIndex = 0
        if start < tracks.count, let i = list.firstIndex(where: { $0.id == tracks[start].id }) {
            startIndex = i
        }
        if shuffled {
            list.shuffle()
            startIndex = 0
        }
        shuffle = shuffled
        queue = list
        index = startIndex
        loadCurrent(autoplay: true)
    }

    func togglePlay() { isPlaying ? pause() : resume() }

    func resume() {
        guard current != nil else { return }
        configureSession()
        switch backend {
        case .simple:
            if simple.currentItem == nil { loadCurrent(autoplay: true); return }
            simple.play()
            isPlaying = true
        case .studio:
            if file == nil { loadCurrent(autoplay: true); return }
            guard startEngine() else { fallBackToSimple(); return }
            node.play()
            isPlaying = true
            verifyStudioSoon()
        }
        startTicker()
        updateNowPlaying()
    }

    func pause() {
        switch backend {
        case .simple:
            simple.pause()
        case .studio:
            updateStudioTime()
            node.pause()
            engine.pause()
        }
        isPlaying = false
        stopTicker()
        updateNowPlaying()
    }

    func next() {
        guard !queue.isEmpty else { return }
        if sleepAfterSong { finishSleep(); return }
        if index + 1 < queue.count {
            index += 1
        } else if repeatMode == .all {
            index = 0
        } else {
            pause()
            seek(to: 0)
            return
        }
        loadCurrent(autoplay: true)
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 3 { seek(to: 0); return }
        if index > 0 {
            index -= 1
        } else if repeatMode == .all {
            index = queue.count - 1
        } else {
            seek(to: 0)
            return
        }
        loadCurrent(autoplay: true)
    }

    func jump(to i: Int) {
        guard queue.indices.contains(i) else { return }
        index = i
        loadCurrent(autoplay: true)
    }

    func seek(to seconds: Double) {
        switch backend {
        case .simple:
            simple.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
            currentTime = seconds
        case .studio:
            guard file != nil else { return }
            schedule(from: seconds, play: isPlaying)
        }
        updateNowPlaying()
    }

    func toggleShuffle() {
        shuffle.toggle()
        guard shuffle, let cur = current else { return }
        var rest = queue
        rest.remove(at: index)
        rest.shuffle()
        queue = [cur] + rest
        index = 0
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    func playNext(_ track: Track) {
        guard track.state == .downloaded else { return }
        if queue.isEmpty { play([track]); return }
        queue.removeAll { $0.id == track.id && $0.id != current?.id }
        if let cur = current, let i = queue.firstIndex(of: cur) { index = i }
        queue.insert(track, at: min(index + 1, queue.count))
    }

    /// Called when a song is deleted from the library.
    func removeFromQueue(_ id: String) {
        guard let i = queue.firstIndex(where: { $0.id == id }) else { return }
        let wasCurrent = (i == index)
        queue.remove(at: i)
        if i < index { index -= 1 }
        if wasCurrent {
            if queue.isEmpty {
                stop()
            } else {
                index = min(index, queue.count - 1)
                loadCurrent(autoplay: isPlaying)
            }
        }
    }

    /// A song was re-downloaded (e.g. in better quality); refresh the queue's copy of its details.
    func fileReplaced(_ id: String) {
        guard let fresh = LibraryStore.shared.track(id) else { return }
        for i in queue.indices where queue[i].id == id { queue[i] = fresh }
    }

    func stop() {
        stopTicker()
        scheduleToken += 1
        node.stop()
        engine.stop()
        simple.pause()
        simple.replaceCurrentItem(with: nil)
        file = nil
        queue = []
        index = 0
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: Backend choice

    /// Sound Studio's "Simple player" switch.
    func setForceSimple(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "player.forceSimple")
        let position = currentTime
        let wasPlaying = isPlaying
        if on {
            audioIssue = "Simple player chosen in Sound Studio."
            switchBackend(to: .simple, at: position, play: wasPlaying)
        } else {
            audioIssue = nil
            switchBackend(to: .studio, at: position, play: wasPlaying)
        }
    }

    var forceSimple: Bool { UserDefaults.standard.bool(forKey: "player.forceSimple") }

    /// Try the effects engine again (Sound Studio's "Try again" button).
    func retryStudio() {
        guard !forceSimple else { return }
        audioIssue = nil
        switchBackend(to: .studio, at: currentTime, play: isPlaying)
    }

    private func fallBackToSimple(_ reason: String = "The effects engine couldn't start on this device.") {
        audioIssue = reason + " Playing with the simple player (no effects) instead."
        switchBackend(to: .simple, at: currentTime, play: true)
    }

    private func switchBackend(to newBackend: Backend, at position: Double, play: Bool) {
        // Stop whatever was playing.
        scheduleToken += 1
        node.stop()
        engine.stop()
        simple.pause()
        simple.replaceCurrentItem(with: nil)
        file = nil
        backend = newBackend
        guard current != nil else { return }
        loadCurrent(autoplay: play, at: position, countPlay: false)
    }

    // MARK: Sleep timer

    func setSleepTimer(minutes: Int?) {
        sleepTask?.cancel()
        sleepTask = nil
        sleepAfterSong = false
        guard let minutes else { sleepEnd = nil; return }
        sleepEnd = Date().addingTimeInterval(Double(minutes) * 60)
        sleepTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.finishSleep()
        }
    }

    func sleepAtEndOfSong() {
        sleepTask?.cancel()
        sleepEnd = nil
        sleepAfterSong = true
    }

    private func finishSleep() {
        sleepAfterSong = false
        sleepEnd = nil
        sleepTask = nil
        pause()
    }

    // MARK: Sound Studio

    func applySound() {
        let s = SoundSettings.shared
        let gains = s.gains
        for (i, band) in eq.bands.enumerated() where gains.indices.contains(i) {
            band.gain = gains[i]
        }
        // Leave headroom for boosted bands, then add the user's boost on top.
        let maxBoost: Float = max(0, gains.max() ?? 0)
        let headroom: Float = min(6, maxBoost * 0.6)
        let boost: Float = s.enabled ? min(s.boost, 6) : 0
        eq.globalGain = boost - headroom

        let vibe = s.enabled ? s.vibe : .normal
        timePitch.rate = vibe.rate
        timePitch.pitch = vibe.pitch
        timePitch.bypass = vibe == .normal

        let mix: Float = s.enabled ? min(60, s.ambience + vibe.extraReverb) : 0
        reverb.wetDryMix = mix
        reverb.bypass = mix <= 0

        if !s.spatial8D || !s.enabled { node.pan = 0 }
        if isPlaying { startTicker() }
        updateNowPlaying()
    }

    // MARK: Loading

    private func loadCurrent(autoplay: Bool, at position: Double = 0, countPlay: Bool = true) {
        guard let track = current else { stop(); return }
        let url = LibraryStore.shared.fileURL(for: track.id)
        configureSession()

        if backend == .studio {
            do {
                let f = try AVAudioFile(forReading: url)
                scheduleToken += 1
                node.stop()
                if connectedFormat == nil || connectedFormat != f.processingFormat || connectedRate != outputRate() {
                    connectChain(f.processingFormat)
                }
                file = f
                duration = Double(f.length) / f.processingFormat.sampleRate
                schedule(from: position, play: autoplay)
            } catch {
                // This file can't go through the engine: play it with the simple player.
                fallBackToSimple("This song's file couldn't be opened by the effects engine.")
                return
            }
        } else {
            let item = AVPlayerItem(url: url)
            simple.replaceCurrentItem(with: item)
            duration = track.duration ?? 0
            currentTime = position
            let asset = item.asset
            Task {
                if let d = try? await asset.load(.duration), d.seconds.isFinite, d.seconds > 0,
                   self.current?.id == track.id {
                    self.duration = d.seconds
                    self.updateNowPlaying()
                }
            }
            if position > 0 { simple.seek(to: CMTime(seconds: position, preferredTimescale: 600)) }
            if autoplay {
                simple.play()
                isPlaying = true
                startTicker()
            } else {
                isPlaying = false
            }
        }
        if autoplay && countPlay { LibraryStore.shared.markPlayed(track.id) }
        updateNowPlaying()
    }

    // MARK: Studio engine internals

    /// The current output device's sample rate (speaker, Bluetooth, AirPlay…).
    private func outputRate() -> Double {
        let hw = engine.outputNode.outputFormat(forBus: 0).sampleRate
        if hw > 0 { return hw }
        let session = AVAudioSession.sharedInstance().sampleRate
        return session > 0 ? session : 48000
    }

    private func connectChain(_ fileFormat: AVAudioFormat) {
        if engine.isRunning { engine.stop() }
        for n in [node, converter, timePitch, eq, reverb] as [AVAudioNode] {
            engine.disconnectNodeOutput(n)
        }
        let rate = outputRate()
        let fx = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) ?? fileFormat
        engine.connect(node, to: converter, format: fileFormat)          // song's own rate
        engine.connect(converter, to: timePitch, format: fx)             // device rate from here on
        engine.connect(timePitch, to: eq, format: fx)
        engine.connect(eq, to: reverb, format: fx)
        engine.connect(reverb, to: engine.mainMixerNode, format: fx)
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)  // re-bind to the current device
        engine.mainMixerNode.outputVolume = 1
        connectedFormat = fileFormat
        connectedRate = rate
    }

    /// Starts the engine if needed. Returns false (and records why) if it can't.
    private func startEngine() -> Bool {
        if engine.isRunning { return true }
        configureSession()
        engine.prepare()
        do {
            try engine.start()
            return true
        } catch {
            audioIssue = "Effects engine error: \(error.localizedDescription)"
            return false
        }
    }

    /// (Re)schedules the current file from `seconds` and optionally starts playing.
    private func schedule(from seconds: Double, play: Bool) {
        guard let file else { return }
        let rate = file.processingFormat.sampleRate
        let frame = AVAudioFramePosition(max(0, min(seconds, duration)) * rate)
        scheduleToken += 1
        let token = scheduleToken
        node.stop()
        startFrame = frame
        let remaining = file.length - frame
        if remaining > 0 {
            node.scheduleSegment(file, startingFrame: frame, frameCount: AVAudioFrameCount(remaining),
                                 at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor in self?.segmentFinished(token) }
            }
        }
        currentTime = Double(frame) / rate
        if play {
            guard startEngine() else { fallBackToSimple(); return }
            node.play()
            isPlaying = true
            startTicker()
            verifyStudioSoon()
        } else {
            isPlaying = false
            stopTicker()
        }
    }

    /// Safety net: if the engine says it's playing but no audio has gone out after a moment,
    /// switch to the simple player so there's always sound.
    private func verifyStudioSoon() {
        let token = scheduleToken
        let startedAt = currentTime
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard let self, self.backend == .studio, self.isPlaying, token == self.scheduleToken else { return }
            self.updateStudioTime()
            let running: Bool = self.engine.isRunning && self.node.isPlaying
            let advanced: Bool = self.currentTime > startedAt + 0.2
            if !(running && advanced) {
                self.fallBackToSimple("The effects engine started but produced no sound.")
            }
        }
    }

    private func segmentFinished(_ token: Int) {
        // Ignore callbacks from segments we replaced (seeking, skipping).
        guard backend == .studio, token == scheduleToken, isPlaying else { return }
        itemFinished()
    }

    private func itemFinished() {
        if repeatMode == .one {
            seek(to: 0)
            if backend == .simple { simple.play() }
            updateNowPlaying()
        } else {
            next()
        }
    }

    private func recoverEngine() {
        guard backend == .studio, file != nil else { return }
        let wasPlaying = isPlaying
        let position = currentTime
        if let f = file { connectChain(f.processingFormat) }
        schedule(from: position, play: wasPlaying)
        updateNowPlaying()
    }

    private func updateStudioTime() {
        guard let nodeTime = node.lastRenderTime, nodeTime.isSampleTimeValid,
              let playerTime = node.playerTime(forNodeTime: nodeTime) else { return }
        let t = Double(startFrame + playerTime.sampleTime) / playerTime.sampleRate
        if t.isFinite { currentTime = min(max(t, 0), duration) }
    }

    private func simpleTick(_ seconds: Double) {
        guard backend == .simple, seconds.isFinite else { return }
        currentTime = seconds
    }

    private func startTicker() {
        stopTicker()
        let fast = backend == .studio && SoundSettings.shared.spatial8D && SoundSettings.shared.enabled
        let interval: Double = fast ? 1.0 / 30 : 0.25
        ticker = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick(fast: fast) }
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick(fast: Bool) {
        guard isPlaying, backend == .studio else { return }
        updateStudioTime()
        if fast {
            // 8D: the sound slowly circles around your head (best with headphones).
            spatialPhase += (1.0 / 30) * 0.45
            node.pan = Float(sin(spatialPhase) * 0.9)
        }
    }

    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt?) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
        switch type {
        case .began:
            if backend == .studio { updateStudioTime() }
            isPlaying = false
            stopTicker()
            updateNowPlaying()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw ?? 0)
            if options.contains(.shouldResume) {
                if backend == .studio { schedule(from: currentTime, play: true) } else { resume() }
                updateNowPlaying()
            }
        @unknown default:
            break
        }
    }

    // MARK: Lock screen / car controls

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlay() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = e.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let t = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        let rate: Double = backend == .studio && !timePitch.bypass ? Double(timePitch.rate) : 1
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? rate : 0.0,
        ]
        if let image = Artwork.image(t.id) {
            info[MPMediaItemPropertyArtwork] = Self.makeArtwork(image)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // Built outside the main actor: iOS calls this handler on a background thread.
    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}

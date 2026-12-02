import AVFoundation
import AudioToolbox
import MediaPlayer
import UIKit

/// Plays downloaded files through an AVAudioEngine chain so the sound can be shaped live:
///
///   file ─▶ player ─▶ time/pitch (vibes) ─▶ 10-band EQ ─▶ peak limiter (boost) ─▶ reverb (ambience) ─▶ panner (8D) ─▶ out
///
/// Also handles background audio, lock-screen / Control Center controls, AirPods buttons,
/// interruptions (calls), headphone unplugging, shuffle, repeat, 8D panning and the sleep timer.
@MainActor
final class PlayerController: ObservableObject {
    static let shared = PlayerController()

    enum RepeatMode { case off, all, one }

    @Published private(set) var queue: [Track] = []
    @Published private(set) var index: Int = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var shuffle = false
    @Published private(set) var repeatMode: RepeatMode = .off
    @Published private(set) var sleepEnd: Date?
    @Published private(set) var sleepAfterSong = false

    // Audio graph
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eq = AVAudioUnitEQ(numberOfBands: 10)
    private let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0, componentFlagsMask: 0))
    private let reverb = AVAudioUnitReverb()
    private let panner = AVAudioMixerNode()   // a mixer, because only mixers can pan (for 8D)

    private var file: AVAudioFile?
    private var connectedFormat: AVAudioFormat?
    private var startFrame: AVAudioFramePosition = 0
    private var scheduleToken = 0
    private var ticker: Timer?
    private var spatialPhase: Double = 0
    private var sleepTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    var current: Track? { queue.indices.contains(index) ? queue[index] : nil }

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)

        engine.attach(node)
        engine.attach(timePitch)
        engine.attach(eq)
        engine.attach(limiter)
        engine.attach(reverb)
        engine.attach(panner)
        reverb.loadFactoryPreset(.largeHall)
        for (i, band) in eq.bands.enumerated() {
            band.filterType = i == 0 ? .lowShelf : (i == 9 ? .highShelf : .parametric)
            band.frequency = EQPreset.bands[i]
            band.bandwidth = 1.0
            band.bypass = false
        }
        _ = engine.mainMixerNode  // creates the output connection
        applySound()
        setupRemoteCommands()

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in self?.handleInterruption(typeRaw: typeRaw, optionsRaw: optionsRaw) }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in
                // Pause when headphones are unplugged / AirPods removed, like every music app.
                if reasonRaw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    self?.pause()
                }
            }
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            // Output device changed (Bluetooth, AirPlay…): the engine stops itself; restart where we were.
            Task { @MainActor in self?.recoverEngine() }
        })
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
        if file == nil { loadCurrent(autoplay: true); return }
        startEngine()
        guard engine.isRunning else { return }
        node.play()
        isPlaying = true
        startTicker()
        updateNowPlaying()
    }

    func pause() {
        updateTime()
        node.pause()
        engine.pause()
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
        guard file != nil else { return }
        schedule(from: seconds, play: isPlaying)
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
        file = nil
        queue = []
        index = 0
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: Sleep timer

    func setSleepTimer(minutes: Int?) {
        sleepTask?.cancel()
        sleepTask = nil
        sleepAfterSong = false
        guard let minutes else { sleepEnd = nil; return }
        let end = Date().addingTimeInterval(Double(minutes) * 60)
        sleepEnd = end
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
        // Leave headroom for boosted bands; the limiter catches anything left over.
        eq.globalGain = -min(6, max(0, gains.max() ?? 0) * 0.5)

        let vibe = s.enabled ? s.vibe : .normal
        timePitch.rate = vibe.rate
        timePitch.pitch = vibe.pitch
        timePitch.bypass = vibe == .normal

        let mix = s.enabled ? min(60, s.ambience + vibe.extraReverb) : 0
        reverb.wetDryMix = mix
        reverb.bypass = mix <= 0

        let boost = s.enabled ? s.boost : 0
        AudioUnitSetParameter(limiter.audioUnit, AudioUnitParameterID(kLimiterParam_PreGain),
                              kAudioUnitScope_Global, 0, AudioUnitParameterValue(boost), 0)
        if !s.spatial8D || !s.enabled { panner.pan = 0 }
        if isPlaying { startTicker() }
        updateNowPlaying()
    }

    // MARK: Engine internals

    private func connectChain(_ format: AVAudioFormat) {
        let wasRunning = engine.isRunning
        if wasRunning { engine.stop() }
        for n in [node, timePitch, eq, limiter, reverb, panner] as [AVAudioNode] {
            engine.disconnectNodeOutput(n)
        }
        engine.connect(node, to: timePitch, format: format)
        engine.connect(timePitch, to: eq, format: format)
        engine.connect(eq, to: limiter, format: format)
        engine.connect(limiter, to: reverb, format: format)
        engine.connect(reverb, to: panner, format: format)
        engine.connect(panner, to: engine.mainMixerNode, format: format)
        connectedFormat = format
    }

    private func startEngine() {
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            print("Audio engine failed to start: \(error)")
        }
    }

    private func loadCurrent(autoplay: Bool) {
        guard let track = current else { stop(); return }
        let url = LibraryStore.shared.fileURL(for: track.id)
        do {
            let f = try AVAudioFile(forReading: url)
            scheduleToken += 1
            node.stop()
            if connectedFormat == nil || connectedFormat != f.processingFormat {
                connectChain(f.processingFormat)
            }
            file = f
            duration = Double(f.length) / f.processingFormat.sampleRate
        } catch {
            print("Couldn't open \(track.id): \(error)")
            file = nil
            isPlaying = false
            return
        }
        schedule(from: 0, play: autoplay)
        if autoplay { LibraryStore.shared.markPlayed(track.id) }
        updateNowPlaying()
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
            startEngine()
            guard engine.isRunning else { isPlaying = false; return }
            node.play()
            isPlaying = true
            startTicker()
        } else {
            isPlaying = false
            stopTicker()
        }
    }

    private func segmentFinished(_ token: Int) {
        // Ignore callbacks from segments we replaced (seeking, skipping).
        guard token == scheduleToken, isPlaying else { return }
        if repeatMode == .one {
            schedule(from: 0, play: true)
            updateNowPlaying()
        } else {
            next()
        }
    }

    private func recoverEngine() {
        guard file != nil else { return }
        let wasPlaying = isPlaying
        let position = currentTime
        if let format = connectedFormat { connectChain(format) }
        schedule(from: position, play: wasPlaying)
        updateNowPlaying()
    }

    private func updateTime() {
        guard let nodeTime = node.lastRenderTime, nodeTime.isSampleTimeValid,
              let playerTime = node.playerTime(forNodeTime: nodeTime) else { return }
        let t = Double(startFrame + playerTime.sampleTime) / playerTime.sampleRate
        if t.isFinite { currentTime = min(max(t, 0), duration) }
    }

    private func startTicker() {
        stopTicker()
        let fast = SoundSettings.shared.spatial8D && SoundSettings.shared.enabled
        ticker = Timer.scheduledTimer(withTimeInterval: fast ? 1.0 / 30 : 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick(fast: fast) }
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick(fast: Bool) {
        guard isPlaying else { return }
        updateTime()
        if fast {
            // 8D: the sound slowly circles around your head (best with headphones).
            spatialPhase += (1.0 / 30) * 0.45
            panner.pan = Float(sin(spatialPhase) * 0.9)
        }
    }

    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt?) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
        switch type {
        case .began:
            updateTime()
            isPlaying = false
            stopTicker()
            updateNowPlaying()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw ?? 0)
            if options.contains(.shouldResume) {
                schedule(from: currentTime, play: true)
                updateNowPlaying()
            }
        @unknown default:
            break
        }
    }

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
        let rate = Double(timePitch.bypass ? 1 : timePitch.rate)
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

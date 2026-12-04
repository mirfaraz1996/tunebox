import AVFoundation
import Accelerate

/// What the enhancer did to a song (shown in the song's long-press menu).
struct EnhanceResult: Sendable {
    var steps: [String]
    var source: String
}

enum EnhanceError: LocalizedError {
    case unreadable
    case encoderFailed(String)

    var errorDescription: String? {
        switch self {
        case .unreadable: return "Couldn't read the downloaded audio."
        case .encoderFailed(let why): return "Couldn't save the enhanced audio (\(why))."
        }
    }
}

/// Smart Enhance, running entirely on the iPhone.
///
/// Each song is analysed first and only gets the fixes it needs:
///  1. Rumble/DC removal: a 20 Hz high-pass cleans inaudible energy that wastes headroom.
///  2. Missing highs: YouTube's encoder cuts everything above ~16–17 kHz. The exact cutoff is found
///     from the spectrum, then the band is rebuilt with spectral band replication: the octave below the
///     cutoff is copied up into the empty band, phase-coherently, at a natural, falling level.
///  3. Volume matching: integrated loudness is measured exactly like the ITU BS.1770 standard
///     (K-weighting + gating) and every song is brought to -14 LUFS.
///  4. Peak safety: a look-ahead limiter keeps peaks under -1 dBFS without audible pumping.
///  5. One clean encode: AAC 256 kbps or Apple Lossless, then the result is checked for overshoot.
///
/// Prototyped and verified in Python first (loudness matches ffmpeg's EBU R128 meter exactly).
enum AudioEnhancer {
    static let targetLUFS: Double = -14
    static let ceilingDB: Double = -1
    static let maxBoostDB: Double = 12
    static let maxSeconds: Double = 15 * 60   // longer files (mixes, podcasts) are kept as-is

    /// `enhance: false` just converts to a clean, standard file (used as a fallback for "Original").
    static func process(input: URL, output: URL, lossless: Bool, enhance: Bool = true,
                        progress: @escaping (Double) -> Void) throws -> EnhanceResult {
        let decoded = try decode(input)
        let chans = decoded.channels
        let frames = decoded.frames
        let rate = decoded.rate
        let channels = chans.count
        let source = decoded.source
        defer { for p in chans { p.deallocate() } }
        var steps: [String] = []
        progress(0.05)

        if !enhance {
            try encode(chans, frames: frames, rate: rate, to: output, lossless: false, gain: 1)
            return EnhanceResult(steps: ["Kept YouTube's original sound"], source: source)
        }

        if Double(frames) / rate > maxSeconds {
            try encode(chans, frames: frames, rate: rate, to: output, lossless: lossless, gain: 1)
            return EnhanceResult(steps: ["Long recording: kept the original sound"], source: source)
        }

        // 1. Rumble / DC removal
        for ch in chans { highPass20(ch, frames: frames, rate: rate) }
        progress(0.12)

        // 2. Missing highs
        let cutoff = spectralCutoff(chans, frames: frames, rate: rate)
        if cutoff < 19000 && rate >= 40000 {
            let fft = RealFFT(log2n: 11)
            for (i, ch) in chans.enumerated() {
                replicateBand(ch, frames: frames, rate: rate, cutoff: cutoff, fft: fft)
                progress(0.12 + 0.43 * Double(i + 1) / Double(channels))
            }
            steps.append(String(format: "Restored missing highs above %.1f kHz", cutoff / 1000))
        } else {
            steps.append("Full frequency range already present")
        }

        // 3. Volume matching
        let loudness = integratedLoudness(chans, frames: frames, rate: rate)
        progress(0.7)
        var gainDB = 0.0
        if loudness > -70 {
            gainDB = min(maxBoostDB, targetLUFS - loudness)
            steps.append(String(format: "Volume matched: %.1f → %.0f LUFS", loudness, loudness + gainDB))
        }
        var gain = Float(pow(10, gainDB / 20))
        for ch in chans { vDSP_vsmul(ch, 1, &gain, ch, 1, vDSP_Length(frames)) }

        // 4. Peak safety
        let peakBefore = peak(chans, frames: frames)
        limit(chans, frames: frames, rate: rate)
        if peakBefore > Float(pow(10, ceilingDB / 20)) {
            steps.append(String(format: "Peaks tamed (%.1f dB over the safe limit)", 20 * log10(Double(peakBefore)) - ceilingDB))
        }
        progress(0.8)

        // 5. Encode, then make sure the encoder didn't push peaks over full scale.
        try encode(chans, frames: frames, rate: rate, to: output, lossless: lossless, gain: 1)
        if !lossless, let encodedPeak = filePeak(output), encodedPeak > 0.99 {
            let trim = 0.97 / encodedPeak
            try encode(chans, frames: frames, rate: rate, to: output, lossless: lossless, gain: trim)
        }
        steps.append(lossless ? "Saved as Apple Lossless" : "Saved as AAC 256 kbps")
        progress(1)
        return EnhanceResult(steps: steps, source: source)
    }

    // MARK: - Analysis

    /// Decodes any file AVFoundation understands (including YouTube's fragmented DASH .m4a)
    /// into one float buffer per channel. The caller deallocates the buffers.
    static func decode(_ url: URL) throws -> (channels: [UnsafeMutablePointer<Float>], frames: Int, rate: Double, source: String) {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else { throw EnhanceError.unreadable }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw EnhanceError.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw EnhanceError.unreadable }

        var rate = 44100.0
        var count = 0
        var chans: [[Float]] = []
        var scratch: [Float] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            if chans.isEmpty {
                guard let fd = CMSampleBufferGetFormatDescription(sample),
                      let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fd)?.pointee else { continue }
                rate = asbd.mSampleRate
                count = max(1, Int(asbd.mChannelsPerFrame))
                let estimate = Int(CMTimeGetSeconds(asset.duration) * rate) + 4096
                chans = Array(repeating: [], count: count)
                for c in 0..<count { chans[c].reserveCapacity(max(estimate, 0)) }
            }
            let bytes = CMBlockBufferGetDataLength(block)
            let floats = bytes / MemoryLayout<Float>.size
            if scratch.count < floats { scratch = [Float](repeating: 0, count: floats) }
            let status = scratch.withUnsafeMutableBytes {
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes, destination: $0.baseAddress!)
            }
            guard status == kCMBlockBufferNoErr else { continue }
            let n = floats / count
            for c in 0..<count {
                chans[c].append(contentsOf: stride(from: c, to: n * count, by: count).lazy.map { scratch[$0] })
            }
        }
        if reader.status == .failed { throw EnhanceError.unreadable }
        guard let frames = chans.first?.count, frames > 0 else { throw EnhanceError.unreadable }

        // Move into raw buffers the DSP code can work on in place (one channel at a time to limit memory).
        var pointers: [UnsafeMutablePointer<Float>] = []
        for c in 0..<chans.count {
            let p = UnsafeMutablePointer<Float>.allocate(capacity: frames)
            chans[c].withUnsafeBufferPointer { src in
                p.initialize(from: src.baseAddress!, count: min(frames, src.count))
            }
            if chans[c].count < frames { (p + chans[c].count).initialize(repeating: 0, count: frames - chans[c].count) }
            chans[c] = []
            pointers.append(p)
        }

        let seconds = Double(frames) / rate
        var source = "YouTube AAC"
        if seconds > 0, let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
            source += " \(Int((Double(size) * 8 / seconds / 1000).rounded())) kbps"
        }
        return (pointers, frames, rate, source)
    }

    /// "Original" quality: rewraps YouTube's fragmented file as a standard .m4a without re-encoding.
    static func remux(_ input: URL, to output: URL) async -> Bool {
        try? FileManager.default.removeItem(at: output)
        let asset = AVURLAsset(url: input)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else { return false }
        session.outputURL = output
        session.outputFileType = .m4a
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { done.resume() }
        }
        return session.status == .completed && (try? AVAudioFile(forReading: output)) != nil
    }

    /// Highest frequency that still carries real content (lossy encoders leave a hard shelf).
    static func spectralCutoff(_ chans: [UnsafeMutablePointer<Float>], frames: Int, rate: Double) -> Double {
        let n = 2048
        guard frames > n * 4 else { return rate / 2 }
        let fft = RealFFT(log2n: 11)
        let window = hann(n)
        let count = min(300, frames / n)
        let starts: [Int] = (0..<count).map { i in
            count > 1 ? Int(Double(frames - n) * Double(i) / Double(count - 1)) : 0
        }

        var frame = [Float](repeating: 0, count: n)
        func fill(_ start: Int) {
            for i in 0..<n {
                var s: Float = 0
                for ch in chans { s += ch[start + i] }
                frame[i] = s / Float(chans.count) * window[i]
            }
        }

        // Ignore near-silent frames so quiet intros don't skew the result
        var energies = [Float](repeating: 0, count: count)
        for (j, s) in starts.enumerated() {
            fill(s)
            var e: Float = 0
            vDSP_measqv(frame, 1, &e, vDSP_Length(n))
            energies[j] = e
        }
        let threshold = (energies.max() ?? 0) * 1e-3

        var power = [Double](repeating: 0, count: n / 2)
        var re = [Float](repeating: 0, count: n / 2)
        var im = [Float](repeating: 0, count: n / 2)
        var used = 0
        for (j, s) in starts.enumerated() where energies[j] > threshold {
            fill(s)
            frame.withUnsafeBufferPointer { fft.forward($0.baseAddress!, re: &re, im: &im) }
            power[0] += Double(re[0] * re[0])
            for k in 1..<(n / 2) { power[k] += Double(re[k] * re[k] + im[k] * im[k]) }
            used += 1
        }
        guard used > 0 else { return rate / 2 }

        let db = power.map { 10 * log10($0 / Double(used) + 1e-20) }
        // 9-point moving average with edge padding
        var smooth = [Double](repeating: 0, count: db.count)
        for k in 0..<db.count {
            var s = 0.0
            for d in -4...4 { s += db[min(max(k + d, 0), db.count - 1)] }
            smooth[k] = s / 9
        }
        let binHz = rate / Double(n)
        let refBand = (0..<smooth.count).filter { Double($0) * binHz > 2000 && Double($0) * binHz < 8000 }.map { smooth[$0] }.sorted()
        guard !refBand.isEmpty else { return rate / 2 }
        let ref = refBand[refBand.count / 2]
        var highest = -1
        for k in 0..<smooth.count {
            let f = Double(k) * binHz
            if smooth[k] > ref - 50 && f > 4000 && f < rate / 2 - 200 { highest = k }
        }
        return highest < 0 ? rate / 2 : Double(highest) * binHz
    }

    /// ITU-R BS.1770 integrated loudness (K-weighted, 400 ms blocks, absolute + relative gating).
    static func integratedLoudness(_ chans: [UnsafeMutablePointer<Float>], frames: Int, rate: Double) -> Double {
        let seg = Int(0.1 * rate)
        let segments = frames / seg
        guard segments >= 4 else { return -70 }
        let (shelf, hp) = kWeighting(rate)
        var segSum = [Double](repeating: 0, count: segments)
        for ch in chans {
            var s1 = BiquadState(), s2 = BiquadState()
            for j in 0..<segments {
                var acc = 0.0
                let base = j * seg
                for i in 0..<seg {
                    let y = s2.process(s1.process(Double(ch[base + i]), shelf), hp)
                    acc += y * y
                }
                segSum[j] += acc
            }
        }
        let blocks = segments - 3
        var ms = [Double](repeating: 0, count: blocks)
        for i in 0..<blocks {
            ms[i] = (segSum[i] + segSum[i + 1] + segSum[i + 2] + segSum[i + 3]) / Double(4 * seg)
        }
        func lufs(_ x: Double) -> Double { -0.691 + 10 * log10(x + 1e-12) }
        let absGated = ms.filter { lufs($0) > -70 }
        guard !absGated.isEmpty else { return -70 }
        let relative = lufs(absGated.reduce(0, +) / Double(absGated.count)) - 10
        let gated = absGated.filter { lufs($0) > relative }
        guard !gated.isEmpty else { return -70 }
        return lufs(gated.reduce(0, +) / Double(gated.count))
    }

    private static func peak(_ chans: [UnsafeMutablePointer<Float>], frames: Int) -> Float {
        var best: Float = 0
        for ch in chans {
            var m: Float = 0
            vDSP_maxmgv(ch, 1, &m, vDSP_Length(frames))
            best = max(best, m)
        }
        return best
    }

    private static func filePeak(_ url: URL) -> Float? {
        guard let file = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 65536) else { return nil }
        var best: Float = 0
        while file.framePosition < file.length {
            guard (try? file.read(into: buf)) != nil, buf.frameLength > 0, let data = buf.floatChannelData else { break }
            for c in 0..<Int(buf.format.channelCount) {
                var m: Float = 0
                vDSP_maxmgv(data[c], 1, &m, vDSP_Length(buf.frameLength))
                best = max(best, m)
            }
        }
        return best
    }

    // MARK: - Processing

    private static func highPass20(_ x: UnsafeMutablePointer<Float>, frames: Int, rate: Double) {
        let w0 = 2 * Double.pi * 20 / rate
        let alpha = sin(w0) / (2 * 0.7071)
        let a0 = 1 + alpha
        let c = Biquad(b0: (1 + cos(w0)) / 2 / a0, b1: -(1 + cos(w0)) / a0, b2: (1 + cos(w0)) / 2 / a0,
                       a1: -2 * cos(w0) / a0, a2: (1 - alpha) / a0)
        var s = BiquadState()
        for i in 0..<frames { x[i] = Float(s.process(Double(x[i]), c)) }
    }

    /// Spectral band replication, added on top of the original signal.
    static func replicateBand(_ x: UnsafeMutablePointer<Float>, frames: Int, rate: Double, cutoff: Double, fft: RealFFT) {
        let n = fft.n, hop = n / 4
        let binHz = rate / Double(n)
        let c = Int((cutoff / binHz).rounded())
        // Shift by a multiple of 4 bins: with a hop of n/4 that keeps every frame's phase coherent.
        let width = (Int(min(5000, max(1500, 20000 - cutoff)) / binHz) / 4) * 4
        let top = min(n / 2 - 1, c + width)
        guard width >= 4, top > c, c - width > 1 else { return }

        var taper = [Float](repeating: 0, count: top - c)
        for i in 0..<(top - c) {
            let t = Double(i) / Double(max(1, top - c))
            let fadeIn = min(max(t / 0.08, 0), 1)
            let fadeOut = min(max((1 - t) / 0.25, 0), 1)
            let levelDB: Double = -6 - 6 * t
            let level: Double = pow(10.0, levelDB / 20)
            taper[i] = Float(fadeIn * fadeOut * level)
        }

        let window = hann(n)
        let padded = frames + 2 * n
        var out = [Float](repeating: 0, count: padded)
        var frame = [Float](repeating: 0, count: n)
        var re = [Float](repeating: 0, count: n / 2), im = [Float](repeating: 0, count: n / 2)
        var yre = [Float](repeating: 0, count: n / 2), yim = [Float](repeating: 0, count: n / 2)
        var back = [Float](repeating: 0, count: n)

        var s = 0
        while s < padded - n {
            for i in 0..<n {
                let j = s + i - n
                frame[i] = (j >= 0 && j < frames) ? x[j] * window[i] : 0
            }
            frame.withUnsafeBufferPointer { fft.forward($0.baseAddress!, re: &re, im: &im) }
            for k in 0..<(n / 2) { yre[k] = 0; yim[k] = 0 }
            for k in c..<top {
                let g = taper[k - c]
                yre[k] = re[k - width] * g
                yim[k] = im[k - width] * g
            }
            back.withUnsafeMutableBufferPointer { fft.inverse(re: &yre, im: &yim, output: $0.baseAddress!) }
            for i in 0..<n { out[s + i] += back[i] * window[i] }
            s += hop
        }
        // Hann² at 75% overlap sums to 1.5
        for i in 0..<frames { x[i] += out[i + n] / 1.5 }
    }

    /// Look-ahead peak limiter: gain is a smoothed minimum over the next 3 ms, so it's always
    /// down before a peak arrives; 80 ms release.
    private static func limit(_ chans: [UnsafeMutablePointer<Float>], frames: Int, rate: Double) {
        let ceiling = Float(pow(10, ceilingDB / 20))
        let w = max(1, Int(0.003 * rate))
        let release = Float(1 - exp(-1 / (0.08 * rate)))

        func target(_ i: Int) -> Float {
            var p: Float = 0
            for ch in chans { p = max(p, abs(ch[i])) }
            return p > ceiling ? ceiling / p : 1
        }

        // Backward pass: m[i] = min(target[i...i+w]) using a monotonic deque.
        var m = [Float](repeating: 1, count: frames)
        let cap = w + 2
        var dq = [Int](repeating: 0, count: cap)
        var dqVal = [Float](repeating: 0, count: cap)
        var head = 0, count = 0
        var i = frames - 1
        while i >= 0 {
            let t = target(i)
            while count > 0 && dqVal[(head + count - 1) % cap] >= t { count -= 1 }
            let slot = (head + count) % cap
            dq[slot] = i; dqVal[slot] = t; count += 1
            while dq[head] > i + w { head = (head + 1) % cap; count -= 1 }
            m[i] = dqVal[head]
            i -= 1
        }

        // Forward pass: moving average over w (smooth attack), then release.
        var sum = 0.0
        var g: Float = 1
        for i in 0..<frames {
            sum += Double(m[i])
            if i >= w { sum -= Double(m[i - w]) }
            let avg = Float(sum / Double(min(i + 1, w)))
            g = avg < g ? avg : g + (avg - g) * release
            if g < 0.99999 { for ch in chans { ch[i] *= g } }
        }
    }

    // MARK: - Encoding

    private static func encode(_ chans: [UnsafeMutablePointer<Float>], frames: Int, rate: Double,
                               to url: URL, lossless: Bool, gain: Float) throws {
        try? FileManager.default.removeItem(at: url)
        let settings: [String: Any] = lossless ? [
            AVFormatIDKey: kAudioFormatAppleLossless,
            AVSampleRateKey: rate,
            AVNumberOfChannelsKey: chans.count,
            AVEncoderBitDepthHintKey: 16,
        ] : [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: rate,
            AVNumberOfChannelsKey: chans.count,
            AVEncoderBitRateKey: chans.count > 1 ? 256_000 : 160_000,
            AVEncoderAudioQualityKey: AVAudioQuality.max.rawValue,
        ]
        do {
            try writeFile(chans, frames: frames, url: url, settings: settings, gain: gain)
        } catch {
            throw EnhanceError.encoderFailed(error.localizedDescription)
        }
    }

    /// Kept in its own function so the AVAudioFile is closed (deinit) as soon as it returns.
    private static func writeFile(_ chans: [UnsafeMutablePointer<Float>], frames: Int, url: URL,
                                  settings: [String: Any], gain: Float) throws {
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let chunk = 32768
        guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(chunk)),
              let dst = buf.floatChannelData else { throw EnhanceError.encoderFailed("buffer") }
        var g = gain
        var pos = 0
        while pos < frames {
            let n = min(chunk, frames - pos)
            for (c, src) in chans.enumerated() where c < Int(buf.format.channelCount) {
                vDSP_vsmul(src + pos, 1, &g, dst[c], 1, vDSP_Length(n))
            }
            buf.frameLength = AVAudioFrameCount(n)
            try file.write(from: buf)
            pos += n
        }
    }

    // MARK: - Small DSP helpers

    static func hann(_ n: Int) -> [Float] {
        (0..<n).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(n))) }  // periodic
    }

    struct Biquad {
        let b0, b1, b2, a1, a2: Double
    }

    struct BiquadState {
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        mutating func process(_ x: Double, _ c: Biquad) -> Double {
            let y = c.b0 * x + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
    }

    /// BS.1770 K-weighting filters for any sample rate.
    static func kWeighting(_ fs: Double) -> (Biquad, Biquad) {
        var f0 = 1681.974450955533, q = 0.7071752369554196
        let gDB = 3.999843853973347
        var k = tan(Double.pi * f0 / fs)
        let vh = pow(10, gDB / 20)
        let vb = pow(vh, 0.4996667741545416)
        var a0 = 1 + k / q + k * k
        let shelf = Biquad(b0: (vh + vb * k / q + k * k) / a0, b1: 2 * (k * k - vh) / a0,
                           b2: (vh - vb * k / q + k * k) / a0, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
        f0 = 38.13547087602444; q = 0.5003270373238773
        k = tan(Double.pi * f0 / fs)
        a0 = 1 + k / q + k * k
        let hp = Biquad(b0: 1, b1: -2, b2: 1, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
        return (shelf, hp)
    }
}

/// Thin wrapper around Accelerate's real FFT (packed format: re[0] = DC, im[0] = Nyquist).
final class RealFFT {
    let n: Int
    private let log2n: vDSP_Length
    private let setup: FFTSetup

    init(log2n: Int) {
        self.n = 1 << log2n
        self.log2n = vDSP_Length(log2n)
        self.setup = vDSP_create_fftsetup(vDSP_Length(log2n), FFTRadix(kFFTRadix2))!
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    func forward(_ input: UnsafePointer<Float>, re: inout [Float], im: inout [Float]) {
        let half = n / 2
        re.withUnsafeMutableBufferPointer { rp in
            im.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                input.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                    vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
            }
        }
    }

    /// Exact inverse of `forward` (including scaling).
    func inverse(re: inout [Float], im: inout [Float], output: UnsafeMutablePointer<Float>) {
        let half = n / 2
        re.withUnsafeMutableBufferPointer { rp in
            im.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_INVERSE))
                output.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                    vDSP_ztoc(&split, 1, cp, 2, vDSP_Length(half))
                }
            }
        }
        var scale = 1 / Float(2 * n)
        vDSP_vsmul(output, 1, &scale, output, 1, vDSP_Length(n))
    }
}

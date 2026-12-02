import Foundation

struct EQPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let gains: [Float]   // dB for 32, 64, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz

    static let bands: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let bandLabels = ["32", "64", "125", "250", "500", "1K", "2K", "4K", "8K", "16K"]

    static let all: [EQPreset] = [
        EQPreset(id: "flat", name: "Flat", icon: "minus", gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        EQPreset(id: "hifi", name: "Hi-Fi Headphones", icon: "headphones", gains: [2, 1.5, 0.5, 0, -0.5, 0, 0.5, 1, 1.5, 2]),
        EQPreset(id: "bass", name: "Bass Boost", icon: "speaker.wave.3.fill", gains: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
        EQPreset(id: "bassmax", name: "Bass Max", icon: "dot.radiowaves.left.and.right", gains: [9, 8, 6, 3, 0, -1, 0, 0, 0, 0]),
        EQPreset(id: "vocal", name: "Vocal Clarity", icon: "music.mic", gains: [-2, -2, -1, 0, 2, 3, 3, 2, 1, 0]),
        EQPreset(id: "treble", name: "Treble Sparkle", icon: "sparkles", gains: [0, 0, 0, 0, 0, 0, 1, 3, 4, 5]),
        EQPreset(id: "loud", name: "Loudness", icon: "speaker.zzz.fill", gains: [5, 4, 2, 0, -1, -1, 0, 2, 3, 4]),
        EQPreset(id: "acoustic", name: "Acoustic", icon: "guitars", gains: [3, 3, 2, 1, 1, 1, 2, 2, 2, 1]),
        EQPreset(id: "edm", name: "Electronic", icon: "bolt.fill", gains: [5, 4, 1, 0, -2, 1, 0, 1, 4, 5]),
        EQPreset(id: "hiphop", name: "Hip-Hop", icon: "beats.headphones", gains: [5, 4, 2, 3, -1, -1, 1, -1, 2, 3]),
        EQPreset(id: "jpop", name: "Anime & J-Pop", icon: "star.fill", gains: [3, 2, 0, -1, 0, 2, 3, 3, 3, 2]),
        EQPreset(id: "qawwali", name: "Sufi & Qawwali", icon: "hands.clap.fill", gains: [2, 2, 1, 0, 1, 2, 3, 2, 1, 0]),
        EQPreset(id: "lofi", name: "Lo-fi Warm", icon: "cup.and.saucer.fill", gains: [3, 2, 2, 1, 0, -1, -2, -3, -4, -5]),
        EQPreset(id: "night", name: "Late Night (soft)", icon: "moon.fill", gains: [-1, 0, 0, 0, 0, 0, -1, -2, -3, -4]),
        EQPreset(id: "car", name: "Car Speakers", icon: "car.fill", gains: [4, 3, 1, 0, -1, 0, 1, 2, 2, 1]),
    ]
}

enum Vibe: String, CaseIterable, Identifiable {
    case normal, nightcore, spedUp, slowedReverb, daycore
    var id: String { rawValue }

    var name: String {
        switch self {
        case .normal: return "Normal"
        case .nightcore: return "Nightcore"
        case .spedUp: return "Sped Up"
        case .slowedReverb: return "Slowed + Reverb"
        case .daycore: return "Daycore"
        }
    }

    var icon: String {
        switch self {
        case .normal: return "play.circle"
        case .nightcore: return "hare.fill"
        case .spedUp: return "forward.circle"
        case .slowedReverb: return "cloud.moon.fill"
        case .daycore: return "tortoise.fill"
        }
    }

    /// Playback rate and pitch (in cents) for AVAudioUnitTimePitch.
    var rate: Float {
        switch self {
        case .normal: return 1
        case .nightcore: return 1.25
        case .spedUp: return 1.2
        case .slowedReverb, .daycore: return 0.85
        }
    }

    var pitch: Float {
        switch self {
        case .normal, .spedUp: return 0
        case .nightcore: return 386      // speed and pitch go up together, like a sped-up record
        case .slowedReverb, .daycore: return -281
        }
    }

    var extraReverb: Float { self == .slowedReverb ? 32 : 0 }
}

/// Everything in "Sound Studio": saved on the phone and applied live by PlayerController.
@MainActor
final class SoundSettings: ObservableObject {
    static let shared = SoundSettings()

    @Published var presetID: String { didSet { save() } }
    @Published var customGains: [Float] { didSet { save() } }
    @Published var vibe: Vibe { didSet { save() } }
    @Published var ambience: Float { didSet { save() } }   // reverb mix, 0…50
    @Published var boost: Float { didSet { save() } }      // dB of clean gain into the limiter, 0…8
    @Published var spatial8D: Bool { didSet { save() } }
    @Published var enabled: Bool { didSet { save() } }

    private var loading = true

    private init() {
        let d = UserDefaults.standard
        presetID = d.string(forKey: "sound.preset") ?? "hifi"
        customGains = (d.array(forKey: "sound.custom") as? [Double])?.map(Float.init) ?? Array(repeating: 0, count: 10)
        vibe = Vibe(rawValue: d.string(forKey: "sound.vibe") ?? "") ?? .normal
        ambience = d.object(forKey: "sound.ambience") as? Float ?? 0
        boost = d.object(forKey: "sound.boost") as? Float ?? 2
        spatial8D = d.bool(forKey: "sound.8d")
        enabled = d.object(forKey: "sound.enabled") as? Bool ?? true
        loading = false
    }

    var isCustom: Bool { presetID == "custom" }

    var gains: [Float] {
        guard enabled else { return Array(repeating: 0, count: 10) }
        if isCustom { return customGains }
        return (EQPreset.all.first { $0.id == presetID } ?? EQPreset.all[0]).gains
    }

    var presetName: String {
        isCustom ? "Custom" : (EQPreset.all.first { $0.id == presetID }?.name ?? "Flat")
    }

    func setCustomGain(_ value: Float, band: Int) {
        if !isCustom {
            customGains = gains
            presetID = "custom"
        }
        guard customGains.indices.contains(band) else { return }
        customGains[band] = value
    }

    func reset() {
        presetID = "flat"
        customGains = Array(repeating: 0, count: 10)
        vibe = .normal
        ambience = 0
        boost = 2
        spatial8D = false
    }

    private func save() {
        guard !loading else { return }
        let d = UserDefaults.standard
        d.set(presetID, forKey: "sound.preset")
        d.set(customGains.map(Double.init), forKey: "sound.custom")
        d.set(vibe.rawValue, forKey: "sound.vibe")
        d.set(ambience, forKey: "sound.ambience")
        d.set(boost, forKey: "sound.boost")
        d.set(spatial8D, forKey: "sound.8d")
        d.set(enabled, forKey: "sound.enabled")
        PlayerController.shared.applySound()
    }
}

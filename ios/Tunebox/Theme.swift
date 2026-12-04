import SwiftUI
import UIKit

enum Decoration: String {
    case none, petals, stars, bubbles, sparkles, hearts
    case snow, leaves, fireflies, rain, aurora, synthwave
    // static patterns (no animation)
    case halftone, scanlines, dotgrid, waves, glow

    var isAnimated: Bool {
        switch self {
        case .halftone, .scanlines, .dotgrid, .waves, .glow, .none: return false
        default: return true
        }
    }
}

struct AppTheme: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let scheme: ColorScheme?        // nil = follow the phone
    let accent: Color
    let background: [Color]         // top -> bottom gradient
    let card: Color                 // list rows / cards
    let fontDesign: Font.Design
    let decoration: Decoration
    let decorationColor: Color
    var group: String = "Classic"

    func withAccent(_ color: Color) -> AppTheme {
        AppTheme(id: id, name: name, subtitle: subtitle, scheme: scheme, accent: color, background: background,
                 card: card, fontDesign: fontDesign, decoration: decoration, decorationColor: decorationColor, group: group)
    }

    static func rgb(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255).opacity(alpha)
    }

    static let all: [AppTheme] = [
        AppTheme(id: "midnight", name: "Midnight", subtitle: "Classic dark",
                 scheme: .dark, accent: rgb(0x1FD661),
                 background: [rgb(0x0B0B0C), rgb(0x000000)], card: Color.white.opacity(0.07),
                 fontDesign: .default, decoration: .none, decorationColor: .clear),
        AppTheme(id: "daylight", name: "Daylight", subtitle: "Clean light",
                 scheme: .light, accent: rgb(0x12A150),
                 background: [rgb(0xF4F5F7), rgb(0xEDEEF1)], card: Color.white,
                 fontDesign: .default, decoration: .none, decorationColor: .clear),
        AppTheme(id: "system", name: "Auto", subtitle: "Follows your iPhone",
                 scheme: nil, accent: rgb(0x1FD661),
                 background: [Color(.systemGroupedBackground)], card: Color(.secondarySystemGroupedBackground),
                 fontDesign: .default, decoration: .none, decorationColor: .clear),
        AppTheme(id: "sakura", name: "Sakura", subtitle: "Anime spring, falling petals",
                 scheme: .light, accent: rgb(0xF0508C),
                 background: [rgb(0xFFE4EF), rgb(0xF6E6FF), rgb(0xFFF5F8)], card: Color.white.opacity(0.72),
                 fontDesign: .rounded, decoration: .petals, decorationColor: rgb(0xFF8FB8), group: "Anime"),
        AppTheme(id: "neon", name: "Neon Tokyo", subtitle: "Anime night city",
                 scheme: .dark, accent: rgb(0xFF3DCB),
                 background: [rgb(0x1A0B3D), rgb(0x0D0624), rgb(0x05030F)], card: rgb(0x2A1660, 0.55),
                 fontDesign: .rounded, decoration: .stars, decorationColor: rgb(0x7DF9FF), group: "Anime"),
        AppTheme(id: "lavender", name: "Lavender Dream", subtitle: "Pastel magical girl",
                 scheme: .light, accent: rgb(0x8A5CF6),
                 background: [rgb(0xEDE4FF), rgb(0xFDE7F3), rgb(0xE4F1FF)], card: Color.white.opacity(0.7),
                 fontDesign: .rounded, decoration: .sparkles, decorationColor: rgb(0xB794F6), group: "Anime"),
        AppTheme(id: "kawaii", name: "Kawaii", subtitle: "Candy pink with hearts",
                 scheme: .light, accent: rgb(0xFF5FA2),
                 background: [rgb(0xFFF0F6), rgb(0xFFE3EE)], card: Color.white.opacity(0.8),
                 fontDesign: .rounded, decoration: .hearts, decorationColor: rgb(0xFF9AC4), group: "Anime"),
        AppTheme(id: "ocean", name: "Deep Ocean", subtitle: "Calm blue, rising bubbles",
                 scheme: .dark, accent: rgb(0x38D6F5),
                 background: [rgb(0x062A45), rgb(0x03182B), rgb(0x020B16)], card: rgb(0x0E3B5C, 0.55),
                 fontDesign: .default, decoration: .bubbles, decorationColor: rgb(0x7FE3FF), group: "Nature"),
        AppTheme(id: "sunset", name: "Sunset", subtitle: "Warm evening glow",
                 scheme: .dark, accent: rgb(0xFF9F43),
                 background: [rgb(0x3D1A4F), rgb(0x24112E), rgb(0x120914)], card: rgb(0x52244F, 0.5),
                 fontDesign: .default, decoration: .stars, decorationColor: rgb(0xFFD29A), group: "Nature"),
        AppTheme(id: "matcha", name: "Matcha", subtitle: "Soft green, cozy",
                 scheme: .light, accent: rgb(0x4E8A3E),
                 background: [rgb(0xEEF3E2), rgb(0xF7F5EC)], card: Color.white.opacity(0.75),
                 fontDesign: .rounded, decoration: .petals, decorationColor: rgb(0xA8C98A), group: "Nature"),

        // ---- v3 themes ----
        AppTheme(id: "lofirain", name: "Lo-fi Rain", subtitle: "Anime study night, rain on the window",
                 scheme: .dark, accent: rgb(0xFFB86B),
                 background: [rgb(0x1C1B3A), rgb(0x12122A), rgb(0x0A0A18)], card: rgb(0x2A2950, 0.55),
                 fontDesign: .rounded, decoration: .rain, decorationColor: rgb(0xA9B8FF), group: "Anime"),
        AppTheme(id: "fireflies", name: "Firefly Summer", subtitle: "Anime countryside, glowing fireflies",
                 scheme: .dark, accent: rgb(0xF7E36B),
                 background: [rgb(0x0E2A2A), rgb(0x0A1C24), rgb(0x060E16)], card: rgb(0x16403A, 0.5),
                 fontDesign: .rounded, decoration: .fireflies, decorationColor: rgb(0xF7E97A), group: "Anime"),
        AppTheme(id: "shoujo", name: "Shoujo Dream", subtitle: "Soft pink sky, floating sparkles",
                 scheme: .light, accent: rgb(0xE85D9C),
                 background: [rgb(0xFFD9E8), rgb(0xE9DFFF), rgb(0xD8F0FF)], card: Color.white.opacity(0.65),
                 fontDesign: .rounded, decoration: .sparkles, decorationColor: rgb(0xFFFFFF), group: "Anime"),
        AppTheme(id: "synthwave", name: "Synthwave", subtitle: "Retro 80s grid and sunset",
                 scheme: .dark, accent: rgb(0xFF2BD6),
                 background: [rgb(0x2B0B4F), rgb(0x1A0833), rgb(0x0B0418)], card: rgb(0x3A1466, 0.5),
                 fontDesign: .rounded, decoration: .synthwave, decorationColor: rgb(0xFF4FD8), group: "Retro"),
        AppTheme(id: "cyberpunk", name: "Cyberpunk", subtitle: "Neon yellow, digital rain",
                 scheme: .dark, accent: rgb(0xF8E71C),
                 background: [rgb(0x0B0F14), rgb(0x05070A)], card: rgb(0x16222B, 0.75),
                 fontDesign: .monospaced, decoration: .rain, decorationColor: rgb(0x00F0FF), group: "Retro"),
        AppTheme(id: "aurora", name: "Aurora", subtitle: "Northern lights dancing",
                 scheme: .dark, accent: rgb(0x5CF2C1),
                 background: [rgb(0x05202A), rgb(0x04131E), rgb(0x020A10)], card: rgb(0x0C3340, 0.5),
                 fontDesign: .default, decoration: .aurora, decorationColor: rgb(0x5CF2C1), group: "Nature"),
        AppTheme(id: "snowfall", name: "Snowfall", subtitle: "Quiet winter night",
                 scheme: .dark, accent: rgb(0x9AD8FF),
                 background: [rgb(0x1B2840), rgb(0x101827), rgb(0x080D16)], card: rgb(0x26385A, 0.5),
                 fontDesign: .rounded, decoration: .snow, decorationColor: .white, group: "Nature"),
        AppTheme(id: "autumn", name: "Autumn", subtitle: "Warm leaves drifting down",
                 scheme: .light, accent: rgb(0xD9622B),
                 background: [rgb(0xFFF1E0), rgb(0xFBE3CC)], card: Color.white.opacity(0.75),
                 fontDesign: .default, decoration: .leaves, decorationColor: rgb(0xE07B39), group: "Nature"),
        AppTheme(id: "galaxy", name: "Galaxy", subtitle: "Deep space with a nebula glow",
                 scheme: .dark, accent: rgb(0xA78BFA),
                 background: [rgb(0x140B2E), rgb(0x0A0620), rgb(0x03020A)], card: rgb(0x231650, 0.5),
                 fontDesign: .default, decoration: .stars, decorationColor: .white, group: "Nature"),
        AppTheme(id: "rosegold", name: "Rose Gold", subtitle: "Elegant blush and gold",
                 scheme: .light, accent: rgb(0xB76E79),
                 background: [rgb(0xFBEDEA), rgb(0xF3E1DC)], card: Color.white.opacity(0.8),
                 fontDesign: .serif, decoration: .sparkles, decorationColor: rgb(0xE2B77C), group: "Classic"),
        AppTheme(id: "mono", name: "Mono", subtitle: "Pure black and white",
                 scheme: .dark, accent: .white,
                 background: [rgb(0x000000)], card: Color.white.opacity(0.08),
                 fontDesign: .default, decoration: .none, decorationColor: .clear, group: "Classic"),
        AppTheme(id: "coffee", name: "Coffee House", subtitle: "Cozy browns, serif type",
                 scheme: .dark, accent: rgb(0xE0A86E),
                 background: [rgb(0x2B1D16), rgb(0x1A120D)], card: rgb(0x3D2A20, 0.6),
                 fontDesign: .serif, decoration: .none, decorationColor: .clear, group: "Classic"),

        // ---- v4 themes (static, no animation) ----
        AppTheme(id: "obsidian", name: "Obsidian Gold", subtitle: "Black glass with gold",
                 scheme: .dark, accent: rgb(0xE8B931),
                 background: [rgb(0x15130E), rgb(0x0A0906), rgb(0x000000)], card: rgb(0x2A251A, 0.6),
                 fontDesign: .serif, decoration: .glow, decorationColor: rgb(0xE8B931), group: "Bold"),
        AppTheme(id: "velvet", name: "Velvet", subtitle: "Deep wine and rose",
                 scheme: .dark, accent: rgb(0xFF4F6D),
                 background: [rgb(0x3A0A1A), rgb(0x220510), rgb(0x120208)], card: rgb(0x4A1426, 0.55),
                 fontDesign: .default, decoration: .glow, decorationColor: rgb(0xFF4F6D), group: "Bold"),
        AppTheme(id: "emerald", name: "Emerald Night", subtitle: "Rich green, calm and dark",
                 scheme: .dark, accent: rgb(0x2EE59D),
                 background: [rgb(0x05261C), rgb(0x031812), rgb(0x010A08)], card: rgb(0x0B3B2C, 0.55),
                 fontDesign: .default, decoration: .waves, decorationColor: rgb(0x2EE59D), group: "Bold"),
        AppTheme(id: "royal", name: "Royal", subtitle: "Navy blue and gold",
                 scheme: .dark, accent: rgb(0xF5C542),
                 background: [rgb(0x0E1A3D), rgb(0x081028), rgb(0x040816)], card: rgb(0x1B2A5C, 0.55),
                 fontDesign: .serif, decoration: .dotgrid, decorationColor: rgb(0xF5C542), group: "Bold"),
        AppTheme(id: "electric", name: "Electric Blue", subtitle: "Pure energy",
                 scheme: .dark, accent: rgb(0x3D8BFF),
                 background: [rgb(0x0A1230), rgb(0x050A1C), rgb(0x02040C)], card: rgb(0x13224F, 0.6),
                 fontDesign: .rounded, decoration: .glow, decorationColor: rgb(0x3D8BFF), group: "Bold"),
        AppTheme(id: "arctic", name: "Arctic", subtitle: "Crisp white and ice blue",
                 scheme: .light, accent: rgb(0x0A84FF),
                 background: [rgb(0xF2F8FF), rgb(0xE6F0FB)], card: Color.white.opacity(0.85),
                 fontDesign: .default, decoration: .waves, decorationColor: rgb(0x8EC5FF), group: "Light & Pastel"),
        AppTheme(id: "mint", name: "Mint", subtitle: "Fresh and clean",
                 scheme: .light, accent: rgb(0x00A884),
                 background: [rgb(0xE6FAF3), rgb(0xF3FCF8)], card: Color.white.opacity(0.85),
                 fontDesign: .rounded, decoration: .dotgrid, decorationColor: rgb(0x7FDCC0), group: "Light & Pastel"),
        AppTheme(id: "peach", name: "Peach Sorbet", subtitle: "Soft coral sunshine",
                 scheme: .light, accent: rgb(0xFF6F59),
                 background: [rgb(0xFFE8DE), rgb(0xFFF4EC)], card: Color.white.opacity(0.8),
                 fontDesign: .rounded, decoration: .glow, decorationColor: rgb(0xFFB199), group: "Light & Pastel"),
        AppTheme(id: "lilac", name: "Lilac", subtitle: "Gentle purple haze",
                 scheme: .light, accent: rgb(0x7C4DFF),
                 background: [rgb(0xF1EBFF), rgb(0xFAF7FF)], card: Color.white.opacity(0.8),
                 fontDesign: .rounded, decoration: .waves, decorationColor: rgb(0xC3B0FF), group: "Light & Pastel"),
        AppTheme(id: "bubblegum", name: "Bubblegum Pop", subtitle: "Candy pink meets sky blue",
                 scheme: .light, accent: rgb(0xFF3EA5),
                 background: [rgb(0xFFE3F3), rgb(0xE3F1FF)], card: Color.white.opacity(0.75),
                 fontDesign: .rounded, decoration: .dotgrid, decorationColor: rgb(0xFF9ED2), group: "Light & Pastel"),
        AppTheme(id: "sand", name: "Sand Dune", subtitle: "Warm beige, calm desert",
                 scheme: .light, accent: rgb(0xB5651D),
                 background: [rgb(0xF6EEDF), rgb(0xEFE3CC)], card: Color.white.opacity(0.7),
                 fontDesign: .serif, decoration: .waves, decorationColor: rgb(0xD9B98C), group: "Light & Pastel"),
        AppTheme(id: "manga", name: "Manga", subtitle: "Black ink, white paper, screentone",
                 scheme: .light, accent: rgb(0x111111),
                 background: [rgb(0xFAFAF7), rgb(0xF0F0EB)], card: Color.white.opacity(0.9),
                 fontDesign: .rounded, decoration: .halftone, decorationColor: rgb(0x000000), group: "Anime"),
        AppTheme(id: "matsuri", name: "Matsuri", subtitle: "Summer festival lanterns",
                 scheme: .dark, accent: rgb(0xFF7A1A),
                 background: [rgb(0x2B0F0A), rgb(0x1A0806), rgb(0x0C0303)], card: rgb(0x3D1610, 0.6),
                 fontDesign: .rounded, decoration: .glow, decorationColor: rgb(0xFF5A1F), group: "Anime"),
        AppTheme(id: "terminal", name: "Terminal", subtitle: "Green phosphor screen",
                 scheme: .dark, accent: rgb(0x39FF14),
                 background: [rgb(0x020A02), rgb(0x000000)], card: rgb(0x0B1F0B, 0.8),
                 fontDesign: .monospaced, decoration: .scanlines, decorationColor: rgb(0x39FF14), group: "Retro"),
    ]

    static let groups = ["Classic", "Bold", "Light & Pastel", "Anime", "Nature", "Retro"]
}

final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published var themeID: String {
        didSet { UserDefaults.standard.set(themeID, forKey: "themeID") }
    }
    @Published var animatedBackground: Bool {
        didSet { UserDefaults.standard.set(animatedBackground, forKey: "animatedBackground") }
    }
    /// Optional custom accent colour that overrides the theme's own (hex, e.g. "FF3DCB").
    @Published var customAccentHex: String? {
        didSet { UserDefaults.standard.set(customAccentHex, forKey: "customAccent") }
    }

    private init() {
        themeID = UserDefaults.standard.string(forKey: "themeID") ?? "midnight"
        animatedBackground = UserDefaults.standard.object(forKey: "animatedBackground") as? Bool ?? true
        customAccentHex = UserDefaults.standard.string(forKey: "customAccent")
    }

    var baseTheme: AppTheme { AppTheme.all.first { $0.id == themeID } ?? AppTheme.all[0] }

    var theme: AppTheme {
        let base = baseTheme
        if let hex = customAccentHex, let value = UInt32(hex, radix: 16) {
            return base.withAccent(AppTheme.rgb(value))
        }
        return base
    }

    /// Binding-friendly accent colour for the ColorPicker.
    var accentColor: Color {
        get { theme.accent }
        set {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(newValue).getRed(&r, green: &g, blue: &b, alpha: &a)
            let clamp = { (v: CGFloat) in UInt32(max(0, min(255, (v * 255).rounded()))) }
            customAccentHex = String(format: "%06X", (clamp(r) << 16) | (clamp(g) << 8) | clamp(b))
        }
    }
}

// MARK: - Backgrounds

struct ThemedBackground: View {
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        let t = themes.theme
        ZStack {
            LinearGradient(colors: t.background, startPoint: .top, endPoint: .bottom)
            if t.decoration != .none && (!t.decoration.isAnimated || themes.animatedBackground) {
                DecorationLayer(kind: t.decoration, color: t.decorationColor, animated: t.decoration.isAnimated)
            }
        }
        .ignoresSafeArea()
    }
}

/// Lightweight particle animation drawn with Canvas (smooth even on an iPhone 8).
struct DecorationLayer: View {
    let kind: Decoration
    let color: Color
    var animated = true
    var density: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !animated)) { timeline in
            Canvas { ctx, size in
                let t = animated ? timeline.date.timeIntervalSinceReferenceDate : 40
                draw(&ctx, size: size, t: t)
            }
        }
        .allowsHitTesting(false)
    }

    private func rnd(_ i: Int, _ k: Int) -> Double {
        let x = sin(Double(i * 127 + k * 311) * 12.9898) * 43758.5453
        return x - floor(x)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let w = Double(size.width), h = Double(size.height)
        switch kind {
        case .none:
            return
        case .petals, .hearts:
            let count = Int(22 * density)
            for i in 0..<count {
                let speed: Double = 18 + 26 * rnd(i, 1)
                let span: Double = h + 60
                let y: Double = (t * speed + rnd(i, 2) * span).truncatingRemainder(dividingBy: span) - 30
                let x: Double = rnd(i, 3) * w + sin(t * 0.7 + rnd(i, 4) * 6) * 28
                let angle: Double = t * (0.4 + rnd(i, 5)) + rnd(i, 6) * 6
                let scale: Double = 0.7 + 0.6 * rnd(i, 7)
                let shape: Path
                if kind == .hearts {
                    shape = Self.heart(size: 11 * scale)
                } else {
                    shape = Path(ellipseIn: CGRect(x: -7 * scale, y: -4 * scale, width: 14 * scale, height: 8 * scale))
                }
                let transform = CGAffineTransform(rotationAngle: kind == .hearts ? sin(angle) * 0.4 : angle)
                    .concatenating(CGAffineTransform(translationX: x, y: y))
                ctx.fill(shape.applying(transform), with: .color(color.opacity(0.35 + 0.45 * rnd(i, 8))))
            }
        case .stars:
            let count = Int(70 * density)
            for i in 0..<count {
                let x: Double = rnd(i, 1) * w
                let y: Double = rnd(i, 2) * h * 0.75
                let r: Double = 0.6 + 1.6 * rnd(i, 3)
                let twSpeed: Double = 0.4 + rnd(i, 4)
                let twWave: Double = sin(t * twSpeed + rnd(i, 5) * 10)
                let twinkle: Double = 0.15 + 0.85 * abs(twWave)
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(color.opacity(twinkle * 0.8)))
            }
            // an occasional shooting star
            let cycle: Double = t.truncatingRemainder(dividingBy: 9)
            if cycle < 1.2 {
                let p: Double = cycle / 1.2
                let sx: Double = w * (0.2 + 0.7 * p), sy: Double = h * (0.08 + 0.25 * p)
                var streak = Path()
                streak.move(to: CGPoint(x: sx, y: sy))
                streak.addLine(to: CGPoint(x: sx - 60, y: sy - 22))
                ctx.stroke(streak, with: .color(color.opacity(0.7 * (1 - p))), lineWidth: 1.5)
            }
        case .bubbles:
            let count = Int(18 * density)
            for i in 0..<count {
                let speed: Double = 14 + 22 * rnd(i, 1)
                let span: Double = h + 60
                let y: Double = h + 30 - (t * speed + rnd(i, 2) * span).truncatingRemainder(dividingBy: span)
                let x: Double = rnd(i, 3) * w + sin(t * 1.1 + rnd(i, 4) * 6) * 10
                let r: Double = 3 + 9 * rnd(i, 5)
                ctx.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                           with: .color(color.opacity(0.35)), lineWidth: 1.2)
            }
        case .snow:
            let count = Int(45 * density)
            for i in 0..<count {
                let speed: Double = 12 + 22 * rnd(i, 1)
                let span: Double = h + 20
                let y: Double = (t * speed + rnd(i, 2) * span).truncatingRemainder(dividingBy: span) - 10
                let x: Double = rnd(i, 3) * w + sin(t * 0.5 + rnd(i, 4) * 6) * 18
                let r: Double = 1 + 2.6 * rnd(i, 5)
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(color.opacity(0.35 + 0.5 * rnd(i, 6))))
            }
        case .leaves:
            let count = Int(16 * density)
            for i in 0..<count {
                let speed: Double = 22 + 30 * rnd(i, 1)
                let span: Double = h + 60
                let y: Double = (t * speed + rnd(i, 2) * span).truncatingRemainder(dividingBy: span) - 30
                let x: Double = rnd(i, 3) * w + sin(t * 0.9 + rnd(i, 4) * 6) * 40
                let angle: Double = t * (0.6 + rnd(i, 5)) + rnd(i, 6) * 6
                let leaf = Self.leaf(size: 9 + 7 * rnd(i, 7))
                let transform = CGAffineTransform(rotationAngle: angle)
                    .concatenating(CGAffineTransform(translationX: x, y: y))
                let hueShift: Double = rnd(i, 8)
                let tint = hueShift < 0.33 ? color : (hueShift < 0.66 ? Color(red: 0.85, green: 0.3, blue: 0.15) : Color(red: 0.93, green: 0.65, blue: 0.2))
                ctx.fill(leaf.applying(transform), with: .color(tint.opacity(0.55)))
            }
        case .fireflies:
            let count = Int(22 * density)
            for i in 0..<count {
                let driftX: Double = sin(t * (0.2 + 0.3 * rnd(i, 2)) + rnd(i, 3) * 6)
                let driftY: Double = cos(t * (0.15 + 0.25 * rnd(i, 5)) + rnd(i, 6) * 6)
                let x: Double = rnd(i, 1) * w + driftX * 40
                let y: Double = h * (0.25 + 0.75 * rnd(i, 4)) + driftY * 30
                let blink: Double = sin(t * (0.8 + rnd(i, 7)) + rnd(i, 8) * 10)
                let glow: Double = max(0, blink)
                let r: Double = 10.0 * (0.6 + 0.4 * glow)
                let center = CGPoint(x: x, y: y)
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [color.opacity(0.75 * glow), color.opacity(0)]),
                                               center: center, startRadius: 0, endRadius: r))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)),
                         with: .color(color.opacity(0.3 + 0.7 * glow)))
            }
        case .rain:
            let count = Int(70 * density)
            for i in 0..<count {
                let speed: Double = 380 + 260 * rnd(i, 1)
                let span: Double = h + 40
                let y: Double = (t * speed + rnd(i, 2) * span).truncatingRemainder(dividingBy: span) - 20
                let x: Double = (rnd(i, 3) * (w + 60) - 30) + y * 0.12
                let len: Double = 10 + 14 * rnd(i, 4)
                var drop = Path()
                drop.move(to: CGPoint(x: x, y: y))
                drop.addLine(to: CGPoint(x: x - len * 0.12, y: y - len))
                ctx.stroke(drop, with: .color(color.opacity(0.18 + 0.3 * rnd(i, 5))), lineWidth: 1)
            }
        case .aurora:
            for band in 0..<3 {
                let b: Double = Double(band)
                var path = Path()
                let baseY: Double = h * (0.12 + 0.1 * b)
                let thickness: Double = h * (0.12 + 0.04 * b)
                path.move(to: CGPoint(x: 0, y: baseY))
                for step in stride(from: 0.0, through: Double(w), by: 12) {
                    let slow: Double = sin(step / 90 + t * (0.25 + 0.1 * b) + b * 2)
                    let fast: Double = sin(step / 37 + t * 0.4)
                    let y: Double = baseY + slow * 22 + fast * 8
                    path.addLine(to: CGPoint(x: step, y: y))
                }
                for step in stride(from: Double(w), through: 0.0, by: -12) {
                    let wave: Double = sin(step / 110 + t * (0.2 + 0.1 * b) + b)
                    let y: Double = baseY + thickness + wave * 26
                    path.addLine(to: CGPoint(x: step, y: y))
                }
                path.closeSubpath()
                let tint = band == 1 ? Color(red: 0.55, green: 0.45, blue: 1) : color
                ctx.fill(path, with: .linearGradient(Gradient(colors: [tint.opacity(0), tint.opacity(0.28), tint.opacity(0)]),
                                                     startPoint: CGPoint(x: 0, y: baseY - 20),
                                                     endPoint: CGPoint(x: 0, y: baseY + thickness + 30)))
            }
            for i in 0..<Int(40 * density) {
                let r: Double = 0.5 + 1.2 * rnd(i, 3)
                let twWave: Double = sin(t * (0.3 + rnd(i, 4)) + rnd(i, 5) * 9)
                let tw: Double = 0.2 + 0.8 * abs(twWave)
                ctx.fill(Path(ellipseIn: CGRect(x: rnd(i, 1) * w, y: rnd(i, 2) * h * 0.6, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(0.6 * tw)))
            }
        case .synthwave:
            // Sun
            let sunR: Double = min(w, h) * 0.22
            let sunX: Double = w / 2, sunY: Double = h * 0.62
            ctx.fill(Path(ellipseIn: CGRect(x: sunX - sunR, y: sunY - sunR, width: sunR * 2, height: sunR * 2)),
                     with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.85, blue: 0.3).opacity(0.55), color.opacity(0.45)]),
                                           startPoint: CGPoint(x: sunX, y: sunY - sunR), endPoint: CGPoint(x: sunX, y: sunY + sunR)))
            // Horizon + perspective grid
            let horizon: Double = h * 0.7
            ctx.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)), with: .color(.black.opacity(0.35)))
            let scroll: Double = t.truncatingRemainder(dividingBy: 1)
            for k in 0..<12 {
                let p: Double = (Double(k) + scroll) / 12
                let y: Double = horizon + (h - horizon) * p * p
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: w, y: y))
                ctx.stroke(line, with: .color(color.opacity(0.15 + 0.35 * p)), lineWidth: 1)
            }
            for k in -8...8 {
                var line = Path()
                line.move(to: CGPoint(x: w / 2 + Double(k) * 14, y: horizon))
                let spread: Double = Double(k) * w * 0.18
                line.addLine(to: CGPoint(x: w / 2 + spread, y: h))
                ctx.stroke(line, with: .color(color.opacity(0.3)), lineWidth: 1)
            }
        case .halftone:
            // Manga screentone: dots that grow toward the bottom-right corner.
            let step: Double = 11.0
            var y = 0.0
            while y < Double(h) {
                var x = 0.0
                let row = Int(y / step)
                while x < Double(w) {
                    let fx: Double = x / Double(w), fy: Double = y / Double(h)
                    let strength: Double = max(0, (fx + fy) / 2 - 0.35) / 0.65
                    let r: Double = 0.4 + 2.6 * strength
                    let cx: Double = x + (row % 2 == 0 ? 0 : step / 2)
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(color.opacity(0.07 + 0.08 * strength)))
                    x += step
                }
                y += step
            }
        case .scanlines:
            var y = 0.0
            while y < Double(h) {
                ctx.fill(Path(CGRect(x: 0, y: y, width: Double(w), height: 1)), with: .color(color.opacity(0.06)))
                y += 3
            }
            let center = CGPoint(x: w / 2, y: h * 0.25)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)),
                     with: .radialGradient(Gradient(colors: [color.opacity(0.12), .clear]), center: center,
                                           startRadius: 0, endRadius: max(w, h) * 0.7))
        case .dotgrid:
            let step: Double = 22.0
            var y = step / 2
            while y < Double(h) {
                var x = step / 2
                while x < Double(w) {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4)),
                             with: .color(color.opacity(0.22)))
                    x += step
                }
                y += step
            }
        case .waves:
            for i in 0..<5 {
                let layer: Double = Double(i)
                let baseY: Double = h * (0.55 + 0.09 * layer)
                let amplitude: Double = 14 + 4 * layer
                var path = Path()
                path.move(to: CGPoint(x: 0, y: baseY))
                for x in stride(from: 0.0, through: w, by: 8) {
                    let wave: Double = sin(x / 70 + layer * 1.3)
                    path.addLine(to: CGPoint(x: x, y: baseY + wave * amplitude))
                }
                path.addLine(to: CGPoint(x: w, y: h))
                path.addLine(to: CGPoint(x: 0, y: h))
                path.closeSubpath()
                ctx.fill(path, with: .color(color.opacity(0.07)))
            }
        case .glow:
            // Two soft light blooms, like stage lights.
            let side: Double = max(w, h)
            let blooms: [(center: CGPoint, radius: Double, alpha: Double)] = [
                (CGPoint(x: w * 0.15, y: h * 0.08), side * 0.55, 0.30),
                (CGPoint(x: w * 0.95, y: h * 0.6), side * 0.5, 0.18),
            ]
            for bloom in blooms {
                ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)),
                         with: .radialGradient(Gradient(colors: [color.opacity(bloom.alpha), .clear]), center: bloom.center,
                                               startRadius: 0, endRadius: CGFloat(bloom.radius)))
            }
        case .sparkles:
            let count = Int(28 * density)
            for i in 0..<count {
                let x: Double = rnd(i, 1) * w + sin(t * 0.3 + rnd(i, 2) * 6) * 12
                let y: Double = rnd(i, 3) * h + cos(t * 0.25 + rnd(i, 4) * 6) * 12
                let pulseWave: Double = sin(t * (0.6 + rnd(i, 5)) + rnd(i, 6) * 10)
                let pulse: Double = abs(pulseWave)
                let s: Double = (4 + 8 * rnd(i, 7)) * (0.4 + 0.6 * pulse)
                ctx.fill(Self.sparkle(size: s).applying(CGAffineTransform(translationX: x, y: y)),
                         with: .color(color.opacity(0.25 + 0.6 * pulse)))
            }
        }
    }

    static func sparkle(size s: Double) -> Path {
        var p = Path()
        let k: Double = s * 0.22
        p.move(to: CGPoint(x: 0, y: -s))
        p.addQuadCurve(to: CGPoint(x: s, y: 0), control: CGPoint(x: k, y: -k))
        p.addQuadCurve(to: CGPoint(x: 0, y: s), control: CGPoint(x: k, y: k))
        p.addQuadCurve(to: CGPoint(x: -s, y: 0), control: CGPoint(x: -k, y: k))
        p.addQuadCurve(to: CGPoint(x: 0, y: -s), control: CGPoint(x: -k, y: -k))
        return p
    }

    static func leaf(size s: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -s))
        p.addQuadCurve(to: CGPoint(x: 0, y: s), control: CGPoint(x: s * 0.9, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0, y: -s), control: CGPoint(x: -s * 0.9, y: 0))
        return p
    }

    static func heart(size s: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: s * 0.35))
        p.addCurve(to: CGPoint(x: 0, y: -s * 0.25),
                   control1: CGPoint(x: -s * 0.9, y: -s * 0.2), control2: CGPoint(x: -s * 0.45, y: -s * 0.85))
        p.addCurve(to: CGPoint(x: 0, y: s * 0.35),
                   control1: CGPoint(x: s * 0.45, y: -s * 0.85), control2: CGPoint(x: s * 0.9, y: -s * 0.2))
        p.closeSubpath()
        return p
    }
}

// MARK: - Modifiers

struct FontDesignModifier: ViewModifier {
    let design: Font.Design
    func body(content: Content) -> some View {
        if #available(iOS 16.1, *) {
            content.fontDesign(design)
        } else {
            content
        }
    }
}

/// Transparent list on top of the theme's background.
struct ThemedListModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(ThemedBackground())
    }
}

/// Row background in the theme's card colour.
struct ThemedRowModifier: ViewModifier {
    @EnvironmentObject var themes: ThemeManager
    func body(content: Content) -> some View {
        content.listRowBackground(themes.theme.card)
    }
}

extension View {
    func themedList() -> some View { modifier(ThemedListModifier()) }
    func themedRow() -> some View { modifier(ThemedRowModifier()) }
}

@MainActor
enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

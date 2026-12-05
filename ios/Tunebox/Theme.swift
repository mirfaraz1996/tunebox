import SwiftUI
import UIKit

/// A theme is just colours + type: a static gradient background, an accent and a card colour.
/// No animation, so it costs nothing to draw.
struct AppTheme: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let scheme: ColorScheme?        // nil = follow the phone
    let accent: Color
    let background: [Color]         // top -> bottom gradient
    let card: Color                 // list rows / cards
    let fontDesign: Font.Design
    var group: String = "Essentials"

    /// Text/icon colour that stays readable on top of the accent (black on bright accents).
    var onAccent: Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(accent).getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance: CGFloat = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance > 0.6 ? .black : .white
    }

    func withAccent(_ color: Color) -> AppTheme {
        AppTheme(id: id, name: name, subtitle: subtitle, scheme: scheme, accent: color,
                 background: background, card: card, fontDesign: fontDesign, group: group)
    }

    static func rgb(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255).opacity(alpha)
    }

    private static func dark(_ id: String, _ name: String, _ subtitle: String, accent: UInt32,
                             top: UInt32, bottom: UInt32, card: UInt32, cardAlpha: Double = 0.6,
                             font: Font.Design = .default, group: String) -> AppTheme {
        AppTheme(id: id, name: name, subtitle: subtitle, scheme: .dark, accent: rgb(accent),
                 background: [rgb(top), rgb(bottom)], card: rgb(card, cardAlpha), fontDesign: font, group: group)
    }

    private static func light(_ id: String, _ name: String, _ subtitle: String, accent: UInt32,
                              top: UInt32, bottom: UInt32, cardAlpha: Double = 0.8,
                              font: Font.Design = .default, group: String) -> AppTheme {
        AppTheme(id: id, name: name, subtitle: subtitle, scheme: .light, accent: rgb(accent),
                 background: [rgb(top), rgb(bottom)], card: Color.white.opacity(cardAlpha), fontDesign: font, group: group)
    }

    static let groups = ["Essentials", "Anime", "Games"]

    static let all: [AppTheme] = [
        // ---- Essentials
        dark("midnight", "Midnight", "Classic dark, green accent", accent: 0x1FD661,
             top: 0x0C0C0E, bottom: 0x000000, card: 0xFFFFFF, cardAlpha: 0.07, group: "Essentials"),
        light("daylight", "Daylight", "Clean and bright", accent: 0x12A150,
              top: 0xF5F6F8, bottom: 0xECEDF0, cardAlpha: 1, group: "Essentials"),
        AppTheme(id: "system", name: "Auto", subtitle: "Follows your iPhone's dark/light mode",
                 scheme: nil, accent: rgb(0x1FD661), background: [Color(.systemGroupedBackground)],
                 card: Color(.secondarySystemGroupedBackground), fontDesign: .default, group: "Essentials"),
        dark("mono", "Mono", "Pure black and white", accent: 0xFFFFFF,
             top: 0x000000, bottom: 0x000000, card: 0xFFFFFF, cardAlpha: 0.08, group: "Essentials"),

        // ---- Anime
        light("sakura", "Sakura", "Cherry blossom pink", accent: 0xE84C8B,
              top: 0xFFE3EE, bottom: 0xFFF6F9, cardAlpha: 0.75, font: .rounded, group: "Anime"),
        dark("tokyonight", "Tokyo Night", "Neon city after dark", accent: 0xFF3DCB,
             top: 0x1B0F45, bottom: 0x07041A, card: 0x2B1A66, cardAlpha: 0.5, font: .rounded, group: "Anime"),
        dark("shounen", "Shounen Fire", "Never give up", accent: 0xFF6B1A,
             top: 0x2A1208, bottom: 0x0E0604, card: 0x3D1C0E, font: .rounded, group: "Anime"),
        dark("spiritforest", "Spirit Forest", "Mossy green and lantern gold", accent: 0xF2C14E,
             top: 0x0F2A1E, bottom: 0x06140E, card: 0x17402D, cardAlpha: 0.55, font: .rounded, group: "Anime"),
        light("magicalgirl", "Magical Girl", "Pastel pink and lilac", accent: 0xA55EEA,
              top: 0xF6E1FF, bottom: 0xFFE8F4, cardAlpha: 0.72, font: .rounded, group: "Anime"),
        dark("mecha", "Mecha", "Gunmetal with warning red", accent: 0xE63946,
             top: 0x1E2328, bottom: 0x0B0D10, card: 0x2C333A, cardAlpha: 0.7, group: "Anime"),
        light("mangaink", "Manga Ink", "Black ink on white paper", accent: 0x111111,
              top: 0xFAFAF7, bottom: 0xEFEFEA, cardAlpha: 0.95, font: .rounded, group: "Anime"),
        dark("ninja", "Ninja Shadow", "Deep purple, silent and sharp", accent: 0xB15CFF,
             top: 0x170C24, bottom: 0x07030D, card: 0x26163A, font: .rounded, group: "Anime"),
        dark("lofistudy", "Lo-fi Study", "Late-night homework vibes", accent: 0xFFB86B,
             top: 0x1E1D3F, bottom: 0x0D0C1E, card: 0x2C2B55, cardAlpha: 0.55, font: .rounded, group: "Anime"),

        // ---- Games
        dark("arcade", "Pixel Arcade", "Insert coin", accent: 0x00E5FF,
             top: 0x12052B, bottom: 0x05010F, card: 0x22104A, font: .monospaced, group: "Games"),
        light("pocket", "Pocket Green", "Old-school handheld screen", accent: 0x306230,
              top: 0xC4D88A, bottom: 0x9BBC0F, cardAlpha: 0.45, font: .monospaced, group: "Games"),
        dark("cyberneon", "Cyber Neon", "Neon yellow on black", accent: 0xF8E71C,
             top: 0x0D1117, bottom: 0x030406, card: 0x161D26, cardAlpha: 0.8, group: "Games"),
        dark("dungeon", "Dungeon Crawler", "Cold stone, torchlight", accent: 0xFFA62B,
             top: 0x24211E, bottom: 0x0E0D0B, card: 0x35302B, cardAlpha: 0.7, font: .serif, group: "Games"),
        dark("fantasyrpg", "Fantasy RPG", "Royal purple and gold", accent: 0xF5C542,
             top: 0x2A1449, bottom: 0x10061F, card: 0x3A1E63, cardAlpha: 0.55, font: .serif, group: "Games"),
        dark("esports", "Esports", "Arena blue, ready to play", accent: 0x3D8BFF,
             top: 0x0A1533, bottom: 0x03081A, card: 0x14244F, font: .rounded, group: "Games"),
        dark("spaceshooter", "Space Shooter", "Deep space, laser green", accent: 0x39FF14,
             top: 0x0B0F24, bottom: 0x000000, card: 0x161B38, font: .rounded, group: "Games"),
        dark("battleroyale", "Battle Royale", "Drop in. Last one standing", accent: 0xFF8A00,
             top: 0x23271A, bottom: 0x0D0F09, card: 0x343A27, cardAlpha: 0.65, group: "Games"),
        dark("racing", "Racing", "Carbon fibre and red", accent: 0xFF2D2D,
             top: 0x1A1A1C, bottom: 0x070708, card: 0x2A2A2E, cardAlpha: 0.7, group: "Games"),
        dark("terminal", "Retro Terminal", "Green phosphor screen", accent: 0x39FF14,
             top: 0x031003, bottom: 0x000000, card: 0x0B1F0B, cardAlpha: 0.8, font: .monospaced, group: "Games"),
    ]
}

final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published var themeID: String {
        didSet { UserDefaults.standard.set(themeID, forKey: "themeID") }
    }
    /// Optional custom accent colour that overrides the theme's own (hex, e.g. "FF3DCB").
    @Published var customAccentHex: String? {
        didSet { UserDefaults.standard.set(customAccentHex, forKey: "customAccent") }
    }

    private init() {
        themeID = UserDefaults.standard.string(forKey: "themeID") ?? "midnight"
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

// MARK: - Background + modifiers

/// Static gradient: drawn once, no animation.
struct ThemedBackground: View {
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        let colors = themes.theme.background
        LinearGradient(colors: colors.count > 1 ? colors : [colors[0], colors[0]],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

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
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let notify = UINotificationFeedbackGenerator()
    static func tap() { light.impactOccurred() }
    static func success() { notify.notificationOccurred(.success) }
}

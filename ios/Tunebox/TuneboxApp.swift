import SwiftUI

@main
struct TuneboxApp: App {
    @StateObject private var library = LibraryStore.shared
    @StateObject private var player = PlayerController.shared
    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var settings = AppSettings.shared
    @StateObject private var themes = ThemeManager.shared
    @StateObject private var sound = SoundSettings.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        BackgroundRefresh.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(downloads)
                .environmentObject(settings)
                .environmentObject(themes)
                .environmentObject(sound)
                .preferredColorScheme(themes.theme.scheme)
                .tint(themes.theme.accent)
                .modifier(FontDesignModifier(design: themes.theme.fontDesign))
                .animation(.easeInOut(duration: 0.4), value: themes.themeID)
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                downloads.start()
            case .background:
                library.flush()
                BackgroundRefresh.schedule()
            default:
                break
            }
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let s = Int(seconds.rounded(.down))
    if s >= 3600 {
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
    return String(format: "%d:%02d", s / 60, s % 60)
}

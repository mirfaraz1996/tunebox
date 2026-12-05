import SwiftUI

struct RootView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var downloads: DownloadManager
    @AppStorage("onboarded.v4") private var onboarded = false

    var body: some View {
        tabs
            .fullScreenCover(isPresented: Binding(get: { !onboarded },
                                                  set: { if !$0 { onboarded = true } })) {
                OnboardingView { onboarded = true }
                    .environmentObject(settings)
                    .environmentObject(themes)
            }
    }

    private var tabs: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
            SearchView()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
            LibraryView()
                .tabItem { Label("Library", systemImage: "music.note.list") }
            DownloadsView()
                .tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
                .badge(library.pending.count)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

/// Mini player bar pinned above the tab bar; tap to open the full player, swipe to skip.
struct MiniPlayerInset: ViewModifier {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var sound: SoundSettings
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var downloads: DownloadManager
    @State private var showFullPlayer = false
    @State private var dragX: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ZStack {
                    if let t = player.current {
                        bar(for: t)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: player.current?.id)
            }
            .sheet(isPresented: $showFullPlayer) {
                NowPlayingView()
                    .environmentObject(player)
                    .environmentObject(themes)
                    .environmentObject(library)
                    .environmentObject(sound)
                    .environmentObject(settings)
                    .environmentObject(downloads)
                    .presentationDragIndicator(.visible)
            }
    }

    private func bar(for t: Track) -> some View {
        HStack(spacing: 12) {
            ArtworkView(id: t.id, size: 42)
                .id(t.id)
                .transition(.scale.combined(with: .opacity))
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(t.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .id("text-\(t.id)")
            .transition(.opacity)
            Spacer(minLength: 8)
            HeartButton(track: t, size: 18)
            Button {
                Haptics.tap()
                player.togglePlay()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            Button {
                Haptics.tap()
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .bottom) {
            MiniProgress(clock: player.clock, color: themes.theme.accent)
                .frame(height: 2)
                .padding(.horizontal, 12)
        }
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        .offset(x: dragX)
        .animation(.easeInOut(duration: 0.25), value: t.id)
        .contentShape(Rectangle())
        .onTapGesture { showFullPlayer = true }
        .gesture(
            DragGesture(minimumDistance: 20)
                .onChanged { dragX = $0.translation.width * 0.6 }
                .onEnded { value in
                    let dx = value.translation.width
                    if dx < -70 { Haptics.tap(); player.next() }
                    if dx > 70 { Haptics.tap(); player.previous() }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { dragX = 0 }
                }
        )
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }
}

extension View {
    func withMiniPlayer() -> some View { modifier(MiniPlayerInset()) }
}

/// Thin progress line; it alone redraws as the song plays.
struct MiniProgress: View {
    @ObservedObject var clock: PlaybackClock
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let fraction: Double = clock.duration > 0 ? min(clock.time / clock.duration, 1) : 0
            Capsule()
                .fill(color)
                .frame(width: geo.size.width * CGFloat(fraction), height: 2)
        }
    }
}

/// Shelf title used on Home.
struct ShelfHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title2.bold())
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }
}

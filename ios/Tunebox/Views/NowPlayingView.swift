import SwiftUI
import AVKit

struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var sound: SoundSettings
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var downloads: DownloadManager

    @State private var showSound = false
    @State private var scrubValue: Double = 0
    @State private var scrubbing = false
    @State private var showQueue = false
    @State private var dragX: CGFloat = 0

    private var shownTime: Double { scrubbing ? scrubValue : player.currentTime }

    var body: some View {
        GeometryReader { geo in
            // Size the artwork from BOTH width and height, so everything fits on small phones (iPhone 8/SE).
            let compact: Bool = geo.size.height < 700
            let byWidth: CGFloat = geo.size.width - 64
            let byHeight: CGFloat = geo.size.height - (compact ? 370 : 420)
            let artSize: CGFloat = max(140, min(byWidth, byHeight, 360))
            VStack(spacing: compact ? 14 : 22) {
                    Spacer(minLength: 8)
                    if let t = player.current {
                        ArtworkView(id: t.id, size: artSize, corner: 16)
                            .id(t.id)
                            .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity),
                                                    removal: .opacity))
                            .shadow(color: .black.opacity(0.5), radius: 28, y: 14)
                            .scaleEffect(player.isPlaying ? 1 : 0.86)
                            .offset(x: dragX)
                            .rotationEffect(.degrees(Double(dragX) / 25))
                            .gesture(swipe)

                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(t.title)
                                    .font(.title3.bold())
                                    .lineLimit(2)
                                Text(t.artist)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .id("info-\(t.id)")
                            .transition(.opacity)
                            Spacer()
                            HeartButton(track: t, size: 24)
                        }

                        VStack(spacing: 4) {
                            Slider(
                                value: Binding(get: { shownTime }, set: { scrubValue = $0 }),
                                in: 0...max(player.duration, 1),
                                onEditingChanged: { editing in
                                    if editing {
                                        scrubValue = player.currentTime
                                        scrubbing = true
                                    } else {
                                        player.seek(to: scrubValue)
                                        scrubbing = false
                                    }
                                }
                            )
                            .tint(.white)
                            HStack {
                                Text(formatTime(shownTime))
                                Spacer()
                                let lib = library.track(t.id)
                                if let size = lib?.fileSize {
                                    HStack(spacing: 4) {
                                        if let badge = lib?.qualityBadge { QualityBadge(text: badge) }
                                        Text(formatBytes(size))
                                    }
                                }
                                Spacer()
                                Text("-" + formatTime(max(player.duration - shownTime, 0)))
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        }

                        controls

                        HStack {
                            AirPlayButton().frame(width: 32, height: 32)
                            Spacer()
                            Button { showSound = true } label: {
                                Image(systemName: "slider.vertical.3")
                                    .font(.title3)
                                    .foregroundColor(soundActive ? themes.theme.accent : Color.secondary)
                            }
                            Spacer()
                            sleepMenu
                            Spacer()
                            Button { showQueue = true } label: {
                                Image(systemName: "list.bullet").font(.title3)
                            }
                            .foregroundStyle(.secondary)
                        }

                        if sound.enabled && (sound.vibe != .normal || sound.spatial8D) {
                            HStack(spacing: 6) {
                                if sound.vibe != .normal { Label(sound.vibe.name, systemImage: sound.vibe.icon) }
                                if sound.spatial8D { Label("8D", systemImage: "headphones") }
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(themes.theme.accent.opacity(0.25)))
                            .transition(.scale.combined(with: .opacity))
                        }
                    } else {
                        Text("Nothing playing").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 28)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(background)
        .environment(\.colorScheme, .dark)
        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: player.current?.id)
        .animation(.spring(response: 0.45, dampingFraction: 0.65), value: player.isPlaying)
        .sheet(isPresented: $showSound) {
            NavigationStack {
                SoundStudioView(showsDone: true)
            }
            .environmentObject(sound)
            .environmentObject(themes)
            .environmentObject(settings)
            .environmentObject(player)
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showQueue) {
            QueueView()
                .environmentObject(player)
                .environmentObject(themes)
                .environmentObject(library)
        }
    }

    private var sleepOn: Bool { player.sleepEnd != nil || player.sleepAfterSong }

    private var soundActive: Bool {
        guard sound.enabled else { return false }
        return sound.presetID != "flat" || sound.vibe != .normal || sound.spatial8D
    }

    private var sleepMenu: some View {
        Menu {
            if player.sleepEnd != nil || player.sleepAfterSong {
                Button(role: .destructive) { player.setSleepTimer(minutes: nil) } label: {
                    Label("Turn off sleep timer", systemImage: "moon.zzz")
                }
            }
            Button("End of this song") { player.sleepAtEndOfSong() }
            ForEach([10, 15, 30, 45, 60, 90], id: \.self) { m in
                Button("\(m) minutes") { player.setSleepTimer(minutes: m) }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: sleepOn ? "moon.zzz.fill" : "moon.zzz")
                    .font(.title3)
                if let end = player.sleepEnd {
                    Text(end, style: .timer).font(.caption.monospacedDigit())
                }
            }
            .foregroundColor(sleepOn ? themes.theme.accent : Color.secondary)
        }
    }

    /// Blurred album art behind everything, so each song gets its own colours.
    /// Blurred artwork that FILLS the screen without changing the layout's size
    /// (a bare scaledToFill image would stretch the whole screen wider than the phone).
    private var background: some View {
        ZStack {
            Color.black
            if let t = player.current, let img = Artwork.image(t.id) {
                Color.clear
                    .overlay(
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 70)
                            .scaleEffect(1.4)
                            .opacity(0.75)
                    )
                    .clipped()
                    .id(t.id)
                    .transition(.opacity)
            } else {
                LinearGradient(colors: [themes.theme.accent.opacity(0.35), .black], startPoint: .top, endPoint: .bottom)
            }
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: player.current?.id)
    }

    private var controls: some View {
        HStack {
            Button { Haptics.tap(); player.toggleShuffle() } label: {
                Image(systemName: "shuffle")
                    .font(.title3)
                    .foregroundColor(player.shuffle ? themes.theme.accent : .secondary)
            }
            Spacer()
            Button { Haptics.tap(); player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 30))
            }
            .buttonStyle(PressableStyle())
            Spacer()
            Button { Haptics.tap(); player.togglePlay() } label: {
                ZStack {
                    Circle().fill(.white).frame(width: 74, height: 74)
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(.black)
                        .offset(x: player.isPlaying ? 0 : 2)
                }
            }
            .buttonStyle(PressableStyle())
            Spacer()
            Button { Haptics.tap(); player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 30))
            }
            .buttonStyle(PressableStyle())
            Spacer()
            Button { Haptics.tap(); player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.title3)
                    .foregroundColor(player.repeatMode == .off ? .secondary : themes.theme.accent)
            }
        }
        .foregroundStyle(.primary)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 15)
            .onChanged { dragX = $0.translation.width }
            .onEnded { value in
                let dx = value.translation.width
                if dx < -80 { Haptics.tap(); player.next() }
                if dx > 80 { Haptics.tap(); player.previous() }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { dragX = 0 }
            }
    }
}

struct QueueView: View {
    @EnvironmentObject var player: PlayerController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { i, track in
                    TrackRow(track: track, isCurrent: i == player.index)
                        .onTapGesture {
                            Haptics.tap()
                            player.jump(to: i)
                        }
                        .themedRow()
                }
            }
            .themedList()
            .navigationTitle("Up next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// System AirPlay / Bluetooth output picker.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .secondaryLabel
        view.activeTintColor = .white
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

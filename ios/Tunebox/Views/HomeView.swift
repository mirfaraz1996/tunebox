import SwiftUI

struct HomeView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var settings: AppSettings
    @StateObject private var trending = TrendingStore.shared
    @Namespace private var chipNS

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Late night vibes"
        }
    }

    private var title: String {
        let first = settings.userName.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? greeting : "\(greeting), \(first)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let hero = player.current ?? library.recentlyPlayed.first {
                        heroCard(hero)
                    }

                    statsStrip

                    if library.downloaded.isEmpty {
                        welcomeCard
                    }

                    if library.downloaded.count >= 4 {
                        mixesRow
                    }

                    let recent = Array(library.recentlyPlayed.prefix(12))
                    if !recent.isEmpty {
                        shelf("Jump back in", tracks: recent)
                    }

                    let favs = library.favorites
                    if !favs.isEmpty {
                        shelf("Your favorites", subtitle: "\(favs.count) songs you love", tracks: Array(favs.prefix(15)))
                    }

                    let top = Array(library.mostPlayed.prefix(12))
                    if top.count >= 3 {
                        shelf("On repeat", subtitle: "Your most played", tracks: top)
                    }

                    trendingSection
                }
                .padding(.vertical, 8)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: library.tracks)
            }
            .background(ThemedBackground())
            .navigationTitle(title)
            .refreshable { await trending.reload() }
            .task { await trending.refreshIfNeeded() }
            .onChange(of: downloads.status) { status in
                if status == .online { Task { await trending.refreshIfNeeded() } }
            }
        }
        .withMiniPlayer()
    }

    // MARK: Pieces

    private var statsStrip: some View {
        HStack(spacing: 10) {
            StatPill(icon: "music.note", value: "\(library.downloaded.count)", label: "songs")
            StatPill(icon: "internaldrive", value: formatBytes(library.totalSize), label: "on phone")
            StatPill(icon: "heart.fill", value: "\(library.favorites.count)", label: "favorites")
        }
        .padding(.horizontal, 16)
    }

    private var mixesRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            ShelfHeader(title: "Made for you")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    MixCard(title: "Daily Mix", subtitle: "Favourites + new picks, fresh every day",
                            icon: "sparkles", colors: [themes.theme.accent, themes.theme.accent.opacity(0.45)],
                            tracks: library.dailyMix)
                    MixCard(title: "Rediscover", subtitle: "Songs you haven't heard in a while",
                            icon: "clock.arrow.circlepath", colors: [Color(red: 0.36, green: 0.45, blue: 1), Color(red: 0.62, green: 0.3, blue: 0.95)],
                            tracks: library.rediscover)
                    MixCard(title: "Fresh downloads", subtitle: "Your newest songs",
                            icon: "arrow.down.heart.fill", colors: [Color(red: 1, green: 0.48, blue: 0.3), Color(red: 1, green: 0.3, blue: 0.55)],
                            tracks: Array(library.downloaded.prefix(25)))
                    MixCard(title: "Shuffle all", subtitle: "\(library.downloaded.count) songs",
                            icon: "shuffle", colors: [Color(red: 0.1, green: 0.7, blue: 0.6), Color(red: 0.1, green: 0.45, blue: 0.7)],
                            tracks: library.downloaded)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    /// Big "continue listening" card with the song's own artwork as a blurred backdrop.
    private func heroCard(_ t: Track) -> some View {
        let isCurrent = player.current?.id == t.id
        return Button {
            Haptics.tap()
            if isCurrent { player.togglePlay() } else { player.play(library.recentlyPlayed) }
        } label: {
            ZStack(alignment: .bottomLeading) {
                ZStack {
                    themes.theme.accent.opacity(0.35)
                    if let img = Artwork.image(t.id) {
                        Color.clear
                            .overlay(Image(uiImage: img).resizable().scaledToFill().blur(radius: 30).opacity(0.85))
                            .clipped()
                    }
                    LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                }
                HStack(alignment: .bottom, spacing: 14) {
                    ArtworkView(id: t.id, size: 96, corner: 12)
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 5)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isCurrent ? (player.isPlaying ? "NOW PLAYING" : "PAUSED") : "CONTINUE LISTENING")
                            .font(.caption2.weight(.heavy))
                            .opacity(0.8)
                        Text(t.title).font(.title3.bold()).lineLimit(2)
                        Text(t.artist).font(.subheadline).opacity(0.85).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isCurrent && player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 46))
                        .symbolRenderingMode(.hierarchical)
                }
                .foregroundColor(.white)
                .padding(16)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 16)
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Let's build your library ✨").font(.title3.bold())
            Text("Pick something from Trending below, or search for any song. It downloads once and then plays offline forever.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(themes.theme.card, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    private func shelf(_ title: String, subtitle: String? = nil, tracks: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ShelfHeader(title: title, subtitle: subtitle)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                        Button {
                            Haptics.tap()
                            player.play(tracks, startAt: i)
                        } label: {
                            SongCard(track: t)
                        }
                        .buttonStyle(PressableStyle())
                        .contextMenu { TrackMenu(track: t) }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ShelfHeader(title: "Trending now", subtitle: "What's hot on YouTube Music")

            if !trending.categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(trending.categories) { cat in
                            let on = cat.id == trending.selected
                            Button {
                                Haptics.tap()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    trending.selected = cat.id
                                }
                                Task { await trending.select(cat.id) }
                            } label: {
                                Text(cat.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(on ? .white : .primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        if on {
                                            Capsule().fill(themes.theme.accent)
                                                .matchedGeometryEffect(id: "chip", in: chipNS)
                                        } else {
                                            Capsule().fill(themes.theme.card)
                                        }
                                    }
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            if let error = trending.error, trending.current.isEmpty {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }

            if trending.loading && trending.current.isEmpty {
                VStack(spacing: 10) {
                    ForEach(0..<5, id: \.self) { _ in SkeletonRow() }
                }
                .padding(.horizontal, 16)
            }

            LazyVStack(spacing: 0) {
                ForEach(Array(trending.current.enumerated()), id: \.element.id) { i, r in
                    TrendingRow(rank: i + 1, result: r)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
            .background(themes.theme.card, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 16)
            .opacity(trending.current.isEmpty ? 0 : 1)
            .animation(.easeInOut(duration: 0.3), value: trending.selected)
        }
    }
}

struct MixCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let colors: [Color]
    let tracks: [Track]
    @EnvironmentObject var player: PlayerController

    var body: some View {
        Button {
            Haptics.tap()
            player.play(tracks, shuffled: true)
        } label: {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                HStack(spacing: -14) {
                    ForEach(Array(tracks.prefix(3).enumerated()), id: \.element.id) { i, t in
                        ArtworkView(id: t.id, size: 46, corner: 8)
                            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                            .zIndex(Double(3 - i))
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                VStack(alignment: .leading, spacing: 3) {
                    Image(systemName: icon).font(.title3.weight(.bold))
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).opacity(0.85).lineLimit(2)
                }
                .foregroundColor(.white)
                .padding(12)
            }
            .frame(width: 168, height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: colors[0].opacity(0.35), radius: 10, y: 5)
        }
        .buttonStyle(PressableStyle())
        .disabled(tracks.isEmpty)
        .opacity(tracks.isEmpty ? 0.5 : 1)
    }
}

struct StatPill: View {
    let icon: String
    let value: String
    let label: String
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: icon).font(.caption).foregroundColor(themes.theme.accent)
            Text(value).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(themes.theme.card, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct SkeletonRow: View {
    @State private var shimmer = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 4).frame(width: 170, height: 12)
                RoundedRectangle(cornerRadius: 4).frame(width: 110, height: 10)
            }
            Spacer()
        }
        .foregroundStyle(Color.primary.opacity(shimmer ? 0.14 : 0.06))
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { shimmer = true }
        }
    }
}

struct TrendingRow: View {
    let rank: Int
    let result: SearchResult
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        let track = library.track(result.id)
        Button {
            if let track, track.state == .downloaded {
                Haptics.tap()
                player.play([track])
            } else if track == nil || track?.state == .failed {
                Haptics.success()
                withAnimation { downloads.add(result) }
            }
        } label: {
            HStack(spacing: 12) {
                Text("\(rank)")
                    .font(.headline.monospacedDigit())
                    .foregroundColor(rank <= 3 ? themes.theme.accent : .secondary)
                    .frame(width: 26)
                ArtworkView(id: result.id, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(result.title).foregroundStyle(.primary).lineLimit(1)
                    Text(result.duration.map { "\(result.artist) · \(formatTime($0))" } ?? result.artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                DownloadStateIcon(id: result.id)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Download button that turns into a live progress ring, then a check mark.
struct DownloadStateIcon: View {
    let id: String
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        let state = library.track(id)?.state
        ZStack {
            switch state {
            case .none:
                Image(systemName: "arrow.down.circle")
                    .font(.title2)
                    .foregroundColor(themes.theme.accent)
            case .some(.failed):
                Image(systemName: "arrow.clockwise.circle")
                    .font(.title2)
                    .foregroundColor(.orange)
            case .some(.downloaded):
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundColor(themes.theme.accent)
                    .transition(.scale.combined(with: .opacity))
            case .some(.queued):
                Image(systemName: "clock")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            case .some(.preparing), .some(.downloading):
                ProgressRing(value: downloads.progress[id]?.overall ?? 0, color: themes.theme.accent)
                    .frame(width: 24, height: 24)
            }
        }
        .frame(width: 32, height: 32)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: state)
    }
}

struct ProgressRing: View {
    var value: Double
    var color: Color

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.15), lineWidth: 3)
            Circle()
                .trim(from: 0, to: max(0.03, min(value, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.3), value: value)
            Image(systemName: "stop.fill").font(.system(size: 8)).foregroundColor(color)
        }
    }
}

import SwiftUI

/// Little animated bars shown next to the song that's playing.
struct EqualizerBars: View {
    var animating: Bool
    var color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !animating)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: barHeight(i, t))
                }
            }
            .frame(width: 15, height: 14, alignment: .bottom)
        }
    }

    private func barHeight(_ i: Int, _ t: Double) -> CGFloat {
        guard animating else { return 4 }
        let speed: Double = 5.0 + Double(i) * 1.7
        let offset: Double = Double(i) * 1.3
        let phase: Double = sin(t * speed + offset)
        return CGFloat(5.0 + 9.0 * abs(phase))
    }
}

struct ProgressBar: View {
    var value: Double
    var color: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.75), color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.35), value: value)
    }
}

struct HeartButton: View {
    let track: Track
    var size: CGFloat = 20
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        let fav = library.track(track.id)?.isFavorite ?? false
        Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) {
                library.toggleFavorite(track.id)
            }
        } label: {
            Image(systemName: fav ? "heart.fill" : "heart")
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(fav ? themes.theme.accent : .secondary)
                .scaleEffect(fav ? 1.12 : 1)
                .frame(width: size + 18, height: size + 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }
}

struct TrackRow: View {
    let track: Track
    var isCurrent = false
    var rank: Int? = nil
    var showSize = true

    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        HStack(spacing: 12) {
            if let rank {
                Text("\(rank)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
            }
            ZStack {
                ArtworkView(id: track.id, size: 48)
                if isCurrent {
                    RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.45))
                        .frame(width: 48, height: 48)
                    EqualizerBars(animating: player.isPlaying, color: .white)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .foregroundColor(isCurrent ? themes.theme.accent : .primary)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if let badge = track.qualityBadge, track.state == .downloaded {
                        QualityBadge(text: badge)
                    }
                    if track.isFavorite {
                        Image(systemName: "heart.fill").font(.caption2).foregroundColor(themes.theme.accent)
                    }
                    Text(track.artist).lineLimit(1)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                if let d = track.duration {
                    Text(formatTime(d))
                }
                if showSize, let size = track.fileSize {
                    Text(formatBytes(size))
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .opacity(track.state == .downloaded ? 1 : 0.5)
    }
}

struct QualityBadge: View {
    let text: String
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        Text(text)
            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .foregroundColor(themes.theme.accent)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(themes.theme.accent.opacity(0.7), lineWidth: 1))
    }
}

/// Big square card for horizontal shelves on Home.
struct SongCard: View {
    let track: Track
    var size: CGFloat = 140
    @EnvironmentObject var player: PlayerController

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                ArtworkView(id: track.id, size: size, corner: 12)
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                if player.current?.id == track.id {
                    EqualizerBars(animating: player.isPlaying, color: .white)
                        .padding(6)
                        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
                        .padding(8)
                }
            }
            Text(track.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
            Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: size)
    }
}

/// Press-down scale effect for tappable cards.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Long-press menu shared by the library and playlists.
struct TrackMenu: View {
    let track: Track
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        if track.state == .downloaded {
            Button { player.playNext(track) } label: {
                Label("Play next", systemImage: "text.insert")
            }
            Button { library.toggleFavorite(track.id) } label: {
                if track.isFavorite {
                    Label("Remove from favorites", systemImage: "heart.slash")
                } else {
                    Label("Add to favorites", systemImage: "heart")
                }
            }
            Menu {
                if library.playlists.isEmpty {
                    Text("Create a playlist in Library first")
                }
                ForEach(library.playlists) { pl in
                    Button(pl.name) { library.add(track.id, to: pl.id) }
                }
            } label: {
                Label("Add to playlist", systemImage: "text.badge.plus")
            }
        }
        if track.state == .downloaded && track.quality != settings.quality.rawValue {
            Button {
                library.requeue(track.id)
                downloads.kick()
            } label: {
                Label("Re-download as \(settings.quality.title)", systemImage: settings.quality.icon)
            }
        }
        if let size = track.fileSize {
            Text("\(formatBytes(size)) · played \(track.plays)×")
        }
        if let steps = track.enhanceSteps, !steps.isEmpty {
            Section("Enhanced from \(track.enhanceSource ?? "YouTube")") {
                ForEach(steps, id: \.self) { Text($0) }
            }
        }
        Button(role: .destructive) {
            player.removeFromQueue(track.id)
            withAnimation { library.delete(track.id) }
        } label: {
            Label("Delete from phone", systemImage: "trash")
        }
    }
}

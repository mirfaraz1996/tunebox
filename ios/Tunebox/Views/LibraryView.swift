import SwiftUI

enum LibrarySection: String, CaseIterable, Identifiable {
    case songs = "Songs", favorites = "Favorites", playlists = "Playlists", artists = "Artists"
    var id: String { rawValue }
}

enum SongSort: String, CaseIterable, Identifiable {
    case recent = "Recently added", title = "Title", artist = "Artist", plays = "Most played", size = "Size"
    var id: String { rawValue }

    func sorted(_ tracks: [Track]) -> [Track] {
        switch self {
        case .recent: return tracks.sorted { $0.addedAt > $1.addedAt }
        case .title: return tracks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist: return tracks.sorted { $0.artist.localizedCaseInsensitiveCompare($1.artist) == .orderedAscending }
        case .plays: return tracks.sorted { $0.plays > $1.plays }
        case .size: return tracks.sorted { ($0.fileSize ?? 0) > ($1.fileSize ?? 0) }
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var themes: ThemeManager

    @State private var section: LibrarySection = .songs
    @State private var sort: SongSort = .recent
    @State private var filter = ""
    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""

    private func filtered(_ tracks: [Track]) -> [Track] {
        let list = sort.sorted(tracks)
        guard !filter.isEmpty else { return list }
        return list.filter {
            $0.title.localizedCaseInsensitiveContains(filter) || $0.artist.localizedCaseInsensitiveContains(filter)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Section", selection: $section.animation(.spring(response: 0.35, dampingFraction: 0.85))) {
                        ForEach(LibrarySection.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                switch section {
                case .songs:
                    songList(filtered(library.downloaded),
                             empty: "No songs yet. Find some on Home or in Search.")
                case .favorites:
                    songList(filtered(library.favorites),
                             empty: "Tap the ♥ on any song to add it here.")
                case .playlists:
                    playlistsSection
                case .artists:
                    artistsSection
                }
            }
            .themedList()
            .searchable(text: $filter, prompt: "Filter your library")
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Picker("Sort by", selection: $sort.animation()) {
                            ForEach(SongSort.allCases) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down.circle")
                    }
                }
            }
            .alert("New playlist", isPresented: $showNewPlaylist) {
                TextField("Name", text: $newPlaylistName)
                Button("Create") { withAnimation { library.createPlaylist(newPlaylistName) } }
                Button("Cancel", role: .cancel) {}
            }
        }
        .withMiniPlayer()
    }

    @ViewBuilder
    private func songList(_ songs: [Track], empty: String) -> some View {
        Section {
            if songs.isEmpty {
                Text(filter.isEmpty ? empty : "No matches.")
                    .foregroundStyle(.secondary)
                    .themedRow()
            } else {
                PlayShuffleRow(tracks: songs)
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, track in
                    TrackRow(track: track, isCurrent: player.current?.id == track.id)
                        .onTapGesture {
                            Haptics.tap()
                            player.play(songs, startAt: i)
                        }
                        .contextMenu { TrackMenu(track: track) }
                        .swipeActions(edge: .leading) {
                            Button {
                                library.toggleFavorite(track.id)
                            } label: {
                                Label("Favorite", systemImage: track.isFavorite ? "heart.slash" : "heart")
                            }
                            .tint(themes.theme.accent)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                player.removeFromQueue(track.id)
                                withAnimation { library.delete(track.id) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .themedRow()
                }
            }
        } header: {
            Text("\(songs.count) songs · \(formatBytes(songs.reduce(0) { $0 + ($1.fileSize ?? 0) }))")
        }
    }

    private var playlistsSection: some View {
        Section {
            Button {
                newPlaylistName = ""
                showNewPlaylist = true
            } label: {
                Label("New playlist", systemImage: "plus.circle.fill")
                    .font(.body.weight(.semibold))
            }
            .themedRow()

            ForEach(library.playlists) { pl in
                let tracks = library.tracks(in: pl)
                NavigationLink {
                    PlaylistView(playlistID: pl.id)
                } label: {
                    HStack(spacing: 12) {
                        PlaylistCover(trackIDs: pl.trackIDs, size: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pl.name).font(.body.weight(.semibold))
                            Text("\(tracks.count) songs · \(formatBytes(tracks.reduce(0) { $0 + ($1.fileSize ?? 0) }))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .themedRow()
            }
            .onDelete { offsets in
                let ids = offsets.map { library.playlists[$0].id }
                withAnimation { ids.forEach(library.deletePlaylist) }
            }
        }
    }

    private var artistsSection: some View {
        Section {
            ForEach(library.artists.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }) { artist in
                NavigationLink {
                    ArtistView(name: artist.name)
                } label: {
                    HStack(spacing: 12) {
                        ArtworkView(id: artist.tracks[0].id, size: 52, corner: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(artist.name).font(.body.weight(.semibold)).lineLimit(1)
                            Text("\(artist.tracks.count) songs").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .themedRow()
            }
        }
    }
}

struct PlayShuffleRow: View {
    let tracks: [Track]
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                player.play(tracks)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(themes.theme.accent, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundColor(.white)
            }
            .buttonStyle(PressableStyle())
            Button {
                Haptics.tap()
                player.play(tracks, shuffled: true)
            } label: {
                Label("Shuffle", systemImage: "shuffle")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(themes.theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundColor(themes.theme.accent)
            }
            .buttonStyle(PressableStyle())
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        .listRowSeparator(.hidden)
    }
}

/// 2x2 mosaic of the first four songs' artwork.
struct PlaylistCover: View {
    let trackIDs: [String]
    var size: CGFloat
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        let ids = Array(trackIDs.prefix(4))
        Group {
            if ids.count >= 4 {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ArtworkView(id: ids[0], size: size / 2, corner: 0)
                        ArtworkView(id: ids[1], size: size / 2, corner: 0)
                    }
                    HStack(spacing: 0) {
                        ArtworkView(id: ids[2], size: size / 2, corner: 0)
                        ArtworkView(id: ids[3], size: size / 2, corner: 0)
                    }
                }
            } else if let first = ids.first {
                ArtworkView(id: first, size: size, corner: 0)
            } else {
                ZStack {
                    LinearGradient(colors: [themes.theme.accent, themes.theme.accent.opacity(0.4)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note.list").font(.title2).foregroundColor(.white)
                }
                .frame(width: size, height: size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct PlaylistView: View {
    let playlistID: UUID
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController

    @State private var showRename = false
    @State private var newName = ""

    var body: some View {
        let playlist = library.playlist(playlistID)
        let tracks = playlist.map { library.tracks(in: $0) } ?? []

        List {
            Section {
                VStack(spacing: 12) {
                    PlaylistCover(trackIDs: playlist?.trackIDs ?? [], size: 170)
                        .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
                    Text("\(tracks.count) songs · \(formatBytes(tracks.reduce(0) { $0 + ($1.fileSize ?? 0) }))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            if tracks.isEmpty {
                Text("Empty. Long-press any song and choose “Add to playlist”.")
                    .foregroundStyle(.secondary)
                    .themedRow()
            } else {
                PlayShuffleRow(tracks: tracks)
            }

            Section {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { i, track in
                    TrackRow(track: track, isCurrent: player.current?.id == track.id)
                        .onTapGesture {
                            Haptics.tap()
                            player.play(tracks, startAt: i)
                        }
                        .contextMenu { TrackMenu(track: track) }
                        .themedRow()
                }
                .onDelete { library.removeTracks(at: $0, from: playlistID) }
                .onMove { library.moveTracks(from: $0, to: $1, in: playlistID) }
            }
        }
        .themedList()
        .navigationTitle(playlist?.name ?? "Playlist")
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    newName = playlist?.name ?? ""
                    showRename = true
                } label: {
                    Image(systemName: "pencil")
                }
                EditButton()
            }
        }
        .alert("Rename playlist", isPresented: $showRename) {
            TextField("Name", text: $newName)
            Button("Save") { library.renamePlaylist(playlistID, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct ArtistView: View {
    let name: String
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController

    var body: some View {
        let tracks = library.downloaded.filter { $0.artist == name }
        List {
            Section {
                VStack(spacing: 10) {
                    if let first = tracks.first {
                        ArtworkView(id: first.id, size: 150, corner: 75)
                            .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
                    }
                    Text("\(tracks.count) songs · \(formatBytes(tracks.reduce(0) { $0 + ($1.fileSize ?? 0) }))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            if !tracks.isEmpty { PlayShuffleRow(tracks: tracks) }
            Section {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { i, track in
                    TrackRow(track: track, isCurrent: player.current?.id == track.id)
                        .onTapGesture { player.play(tracks, startAt: i) }
                        .contextMenu { TrackMenu(track: track) }
                        .themedRow()
                }
            }
        }
        .themedList()
        .navigationTitle(name)
    }
}

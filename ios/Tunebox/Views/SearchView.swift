import SwiftUI
import UIKit

struct SearchView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var settings: AppSettings

    @State private var query = ""
    @State private var results: [SearchResult] = []
    @State private var loading = false
    @State private var message: String?
    @State private var toast: String?
    @State private var recent: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []

    var body: some View {
        NavigationStack {
            List {
                if results.isEmpty && !loading && message == nil {
                    recentSection
                }
                if let message {
                    Text(message).foregroundStyle(.secondary).themedRow()
                }
                if loading {
                    ForEach(0..<6, id: \.self) { _ in SkeletonRow().themedRow() }
                }
                ForEach(results) { r in
                    SearchRow(result: r)
                        .themedRow()
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .themedList()
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: results)
            .overlay(alignment: .bottom) {
                if let toast {
                    Label(toast, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .searchable(text: $query,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Songs, artists, or a YouTube link")
            .onSubmit(of: .search) { submit() }
            .onChange(of: query) { q in
                if q.isEmpty {
                    withAnimation { results = []; message = nil }
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        if let text = UIPasteboard.general.string {
                            query = text
                            submit()
                        }
                    } label: {
                        Label("Paste link", systemImage: "doc.on.clipboard")
                    }
                }
            }
            .navigationTitle("Search")
        }
        .withMiniPlayer()
    }

    @ViewBuilder
    private var recentSection: some View {
        if !recent.isEmpty {
            Section {
                ForEach(recent, id: \.self) { term in
                    Button {
                        query = term
                        submit()
                    } label: {
                        Label(term, systemImage: "clock.arrow.circlepath")
                            .foregroundStyle(.primary)
                    }
                    .themedRow()
                }
                .onDelete { offsets in
                    recent.remove(atOffsets: offsets)
                    UserDefaults.standard.set(recent, forKey: "recentSearches")
                }
            } header: {
                Text("Recent searches")
            }
        }
        Section {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(settings.orderedGenres) { genre in
                    Button {
                        Haptics.tap()
                        query = genre.query
                        submit()
                    } label: {
                        GenreTile(genre: genre)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
        } header: {
            Text("Browse all")
                .font(.title3.bold())
                .foregroundStyle(.primary)
                .textCase(nil)
        }
    }

    private func submit() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }

        // A YouTube link goes straight into the queue (it waits there if you're offline).
        if let id = YouTubeLink.videoID(from: q) {
            if library.enqueue(id: id) {
                Haptics.success()
                showToast(downloads.status == .online ? "Downloading…" : "Queued: downloads when you're back online")
            } else {
                showToast("Already in your library")
            }
            downloads.kick()
            query = ""
            return
        }

        remember(q)
        loading = true
        message = nil
        results = []
        Task {
            defer { loading = false }
            do {
                let found = try await YouTubeService.search(q)
                withAnimation { results = found }
                if found.isEmpty { message = "No results. Try different words." }
            } catch {
                message = downloads.status == .offline
                    ? "You're offline. Search needs internet, but everything you've downloaded still plays."
                    : "Search didn't work this time. Pull down or try again in a moment."
            }
        }
    }

    private func remember(_ term: String) {
        recent.removeAll { $0.caseInsensitiveCompare(term) == .orderedSame }
        recent.insert(term, at: 0)
        recent = Array(recent.prefix(8))
        UserDefaults.standard.set(recent, forKey: "recentSearches")
    }

    private func showToast(_ text: String) {
        withAnimation(.spring()) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

struct SearchRow: View {
    let result: SearchResult
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var player: PlayerController

    var body: some View {
        let track = library.track(result.id)
        HStack(spacing: 12) {
            AsyncImage(url: result.thumbnailURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill().transition(.opacity)
                } else {
                    Color.primary.opacity(0.08)
                }
            }
            .frame(width: 96, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(result.title).lineLimit(2)
                HStack(spacing: 4) {
                    Text(result.artist).lineLimit(1)
                    if let d = result.duration {
                        Text("· \(formatTime(d))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let p = downloads.progress[result.id] {
                    ProgressBar(value: p.overall, color: themes.theme.accent, height: 3)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 8)
            DownloadStateIcon(id: result.id)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let track, track.state == .downloaded {
                Haptics.tap()
                player.play([track])
            } else if track == nil || track?.state == .failed {
                Haptics.success()
                withAnimation { downloads.add(result) }
            }
        }
    }
}

import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var themes: ThemeManager

    private var failed: [Track] { library.pending.filter { $0.state == .failed } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    statusCard
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                } footer: {
                    Text("Songs download and get enhanced right on your iPhone. With no internet they wait here and continue automatically when you're back online. Keep Tunebox open for the fastest downloads.")
                }

                Section {
                    if library.pending.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal.fill").foregroundColor(themes.theme.accent)
                            Text("All caught up. Nothing waiting.")
                        }
                        .themedRow()
                    }
                    ForEach(library.pending) { track in
                        DownloadRow(track: track, progress: downloads.progress[track.id])
                            .themedRow()
                            .swipeActions {
                                Button(role: .destructive) {
                                    withAnimation { library.delete(track.id) }
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    HStack {
                        Text("Queue")
                        Spacer()
                        if !failed.isEmpty {
                            Button("Retry failed") {
                                failed.forEach { library.retry($0.id) }
                                downloads.kick()
                            }
                            .font(.caption.weight(.semibold))
                            .textCase(nil)
                        }
                    }
                }

                let recent = Array(library.downloaded.prefix(5))
                if !recent.isEmpty {
                    Section("Recently downloaded") {
                        ForEach(recent) { track in
                            TrackRow(track: track).themedRow()
                        }
                    }
                }
            }
            .themedList()
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: library.tracks)
            .navigationTitle("Downloads")
            .refreshable { downloads.kick() }
        }
        .withMiniPlayer()
    }

    private var statusCard: some View {
        let waiting = library.pending.filter { $0.state == .queued }.count
        let active = library.pending.filter { $0.state == .preparing || $0.state == .downloading }.count
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(statusColor.opacity(0.25)).frame(width: 22, height: 22)
                        .scaleEffect(downloads.status.canQueue ? 1.25 : 1)
                        .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true),
                                   value: downloads.status.canQueue)
                    Circle().fill(statusColor).frame(width: 10, height: 10)
                }
                Text(statusText).font(.headline)
                Spacer()
                if downloads.isWorking {
                    ProgressView()
                } else {
                    Button("Check now") {
                        Haptics.tap()
                        downloads.kick()
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                }
            }
            HStack(spacing: 10) {
                MiniStat(value: "\(active)", label: "downloading")
                MiniStat(value: "\(waiting)", label: "waiting")
                MiniStat(value: formatBytes(library.totalSize), label: "on phone")
            }
        }
        .padding(16)
        .background(themes.theme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var statusColor: Color {
        switch downloads.status {
        case .online: return themes.theme.accent
        case .offline: return .orange
        }
    }

    private var statusText: String {
        switch downloads.status {
        case .online: return downloads.isWorking ? "Downloading on your iPhone" : "Ready"
        case .offline: return "No internet · waiting"
        }
    }
}

struct MiniStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DownloadRow: View {
    let track: Track
    let progress: DownloadProgress?
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(id: track.id, size: 48)
            VStack(alignment: .leading, spacing: 5) {
                Text(track.title).lineLimit(1)
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundColor(track.state == .failed ? .orange : .secondary)
                    .lineLimit(2)
                if track.state == .preparing || track.state == .downloading {
                    ProgressBar(value: progress?.overall ?? 0, color: themes.theme.accent)
                }
            }
            Spacer(minLength: 8)
            switch track.state {
            case .queued:
                Image(systemName: track.cloudQueued == true ? "icloud.and.arrow.up" : "clock")
                    .foregroundStyle(.secondary)
            case .preparing, .downloading:
                Text("\(Int((progress?.overall ?? 0) * 100))%")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundColor(themes.theme.accent)
                    .frame(minWidth: 36, alignment: .trailing)
            case .failed:
                Button {
                    Haptics.tap()
                    library.retry(track.id)
                    downloads.kick()
                } label: {
                    Image(systemName: "arrow.clockwise.circle.fill").font(.title2).foregroundColor(.orange)
                }
                .buttonStyle(.borderless)
            case .downloaded:
                Image(systemName: "checkmark.circle.fill").foregroundColor(themes.theme.accent)
            }
        }
        .padding(.vertical, 2)
    }

    private var detail: String {
        switch track.state {
        case .queued:
            return downloads.status == .online ? "Up next" : "Waiting for internet"
        case .preparing:
            return progress?.stage ?? "Finding the best audio"
        case .downloading:
            if let p = progress, p.enhanceFraction != nil {
                return "Smart Enhance · restoring highs, matching volume"
            }
            if let p = progress, p.total > 0 {
                return "Downloading · \(formatBytes(p.received)) of \(formatBytes(p.total))"
            }
            return "Downloading…"
        case .failed:
            return track.errorMessage ?? "Failed"
        case .downloaded:
            return track.fileSize.map(formatBytes) ?? "Done"
        }
    }
}

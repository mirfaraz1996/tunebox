import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var sound: SoundSettings

    @AppStorage("onboarded.v4") private var onboardedAgain = true

    private var genreSummary: String {
        let names: [String] = settings.genres.compactMap { Genre.named($0)?.name }
        let shown: String = names.prefix(2).joined(separator: ", ")
        let extra: Int = names.count - 2
        return extra > 0 ? "\(shown) +\(extra)" : shown
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Appearance") {
                    NavigationLink {
                        ThemePickerView()
                    } label: {
                        HStack(spacing: 12) {
                            ThemeSwatch(theme: themes.theme, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Theme")
                                Text(themes.theme.name).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .themedRow()
                    Toggle("Animated backgrounds", isOn: $themes.animatedBackground.animation())
                        .tint(themes.theme.accent)
                        .themedRow()
                }

                Section("Sound") {
                    NavigationLink {
                        SoundStudioView()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "slider.vertical.3")
                                .font(.title3)
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(themes.theme.accent, in: RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Sound Studio")
                                Text(sound.enabled ? "\(sound.presetName) · \(sound.vibe.name)" : "Off")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .themedRow()
                    LabeledContent("Download quality", value: settings.quality.title).themedRow()
                }

                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.title2)
                            .foregroundColor(themes.theme.accent)
                        TextField("Your name", text: $settings.userName)
                            .textInputAutocapitalization(.words)
                    }
                    .themedRow()
                    NavigationLink {
                        GenrePickerView()
                    } label: {
                        HStack {
                            Text("Favourite genres")
                            Spacer()
                            Text(genreSummary)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .themedRow()
                    Button {
                        onboardedAgain = false
                    } label: {
                        Label("Show the welcome tour again", systemImage: "sparkles")
                    }
                    .themedRow()
                } header: {
                    Text("You")
                }

                Section("Storage") {
                    LabeledContent("Songs on this phone", value: "\(library.downloaded.count)").themedRow()
                    LabeledContent("Space used", value: formatBytes(library.totalSize)).themedRow()
                    if let biggest = library.downloaded.max(by: { ($0.fileSize ?? 0) < ($1.fileSize ?? 0) }),
                       let size = biggest.fileSize {
                        LabeledContent("Largest song", value: formatBytes(size)).themedRow()
                    }
                    LabeledContent("Favorites", value: "\(library.favorites.count)").themedRow()
                    LabeledContent("Total plays", value: "\(library.downloaded.reduce(0) { $0 + $1.plays })").themedRow()
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Everything runs on your iPhone", systemImage: "iphone")
                            .font(.subheadline.weight(.semibold))
                        Text("Search, downloads and Smart Enhance happen right here. No computer or server needed. Your songs are in the Files app under On My iPhone › Tunebox › Audio.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .themedRow()
                }
            }
            .themedList()
            .navigationTitle("Settings")
        }
        .withMiniPlayer()
    }

}

struct GenrePickerView: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Genre.all) { genre in
                    let on = settings.genres.contains(genre.id)
                    Button {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            if on { settings.genres.removeAll { $0 == genre.id } } else { settings.genres.append(genre.id) }
                        }
                    } label: {
                        GenreTile(genre: genre, height: 80, selected: on)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(16)
        }
        .background(ThemedBackground())
        .navigationTitle("Favourite genres")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Small preview tile of a theme.
struct ThemeSwatch: View {
    let theme: AppTheme
    var size: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: theme.background.count > 1 ? theme.background : [theme.background[0], theme.background[0]],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(theme.accent).frame(width: size * 0.4, height: size * 0.4)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25))
        .overlay(RoundedRectangle(cornerRadius: size * 0.25).stroke(Color.primary.opacity(0.12)))
    }
}

struct ThemePickerView: View {
    @EnvironmentObject var themes: ThemeManager
    private static let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    ColorPicker("Accent colour", selection: $themes.accentColor, supportsOpacity: false)
                        .font(.body.weight(.semibold))
                    if themes.customAccentHex != nil {
                        Button("Reset") {
                            withAnimation { themes.customAccentHex = nil }
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(14)
                .background(themes.theme.card, in: RoundedRectangle(cornerRadius: 14))

                ForEach(AppTheme.groups, id: \.self) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group).font(.title3.bold())
                        LazyVGrid(columns: Self.columns, spacing: 14) {
                            ForEach(AppTheme.all.filter { $0.group == group }) { theme in
                                Button {
                                    Haptics.tap()
                                    withAnimation(.easeInOut(duration: 0.45)) { themes.themeID = theme.id }
                                } label: {
                                    ThemeCard(theme: theme, selected: theme.id == themes.themeID)
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(ThemedBackground())
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A mini phone screen showing what a theme looks like.
struct ThemeCard: View {
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: theme.background.count > 1 ? theme.background : [theme.background[0], theme.background[0]],
                               startPoint: .top, endPoint: .bottom)
                if theme.decoration != .none {
                    DecorationLayer(kind: theme.decoration, color: theme.decorationColor, animated: selected, density: 0.45)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(theme.accent.opacity(i == 0 ? 1 : 0.45))
                                .frame(width: 18, height: 18)
                            VStack(alignment: .leading, spacing: 3) {
                                Capsule().fill(fg.opacity(0.75)).frame(width: 52, height: 5)
                                Capsule().fill(fg.opacity(0.35)).frame(width: 34, height: 4)
                            }
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.card, in: RoundedRectangle(cornerRadius: 6))
                    }
                    Spacer(minLength: 0)
                    HStack {
                        Spacer()
                        Circle().fill(theme.accent).frame(width: 22, height: 22)
                            .overlay(Image(systemName: "play.fill").font(.system(size: 9)).foregroundColor(.white))
                    }
                }
                .padding(10)
            }
            .frame(height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? theme.accent : Color.primary.opacity(0.12), lineWidth: selected ? 3 : 1)
            )
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, theme.accent)
                        .padding(8)
                        .transition(.scale.combined(with: .opacity))
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(theme.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(theme.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    /// Text colour inside the preview, matching the theme's light/dark mode.
    private var fg: Color {
        switch theme.scheme {
        case .some(.dark): return .white
        case .some(.light): return .black
        default: return .primary
        }
    }
}

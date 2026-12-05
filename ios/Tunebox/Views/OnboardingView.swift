import SwiftUI

/// First launch: welcome → pick a look → pick your music → sound quality.
struct OnboardingView: View {
    var onFinish: () -> Void

    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var themes: ThemeManager
    @State private var page = 0
    @State private var appeared = false

    private static let featuredThemes = ["midnight", "sakura", "tokyonight", "shounen", "spiritforest", "magicalgirl",
                                         "arcade", "pocket", "cyberneon", "fantasyrpg", "esports", "daylight"]

    var body: some View {
        ZStack {
            ThemedBackground()
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    welcome.tag(0)
                    lookPage.tag(1)
                    genresPage.tag(2)
                    qualityPage.tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: page)

                footer
            }
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.1)) { appeared = true } }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(spacing: 26) {
            Spacer()
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .stroke(themes.theme.accent.opacity(0.25 - Double(i) * 0.07), lineWidth: 2)
                        .frame(width: 150 + CGFloat(i) * 46, height: 150 + CGFloat(i) * 46)
                        .scaleEffect(appeared ? 1 : 0.6)
                        .opacity(appeared ? 1 : 0)
                        .animation(.spring(response: 0.9, dampingFraction: 0.6).delay(Double(i) * 0.12), value: appeared)
                }
                AppLogo(size: 128)
                    .scaleEffect(appeared ? 1 : 0.5)
                    .rotationEffect(.degrees(appeared ? 0 : -20))
            }
            .frame(height: 260)

            VStack(spacing: 10) {
                Text("Tunebox")
                    .font(.system(size: 46, weight: .black, design: .rounded))
                Text("Every song you love.\nOffline. Enhanced. Yours.")
                    .font(.title3.weight(.medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 20)

            HStack(spacing: 10) {
                FeaturePill(icon: "icloud.slash", text: "Plays offline")
                FeaturePill(icon: "wand.and.stars", text: "Smart Enhance")
                FeaturePill(icon: "paintpalette", text: "Anime & game themes")
            }
            .opacity(appeared ? 1 : 0)
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private var lookPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            header("Pick your look", "Anime and game themes, plus classics. Change it any time in Settings.")
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Self.featuredThemes.compactMap { id in AppTheme.all.first { $0.id == id } }) { theme in
                        Button {
                            Haptics.tap()
                            withAnimation(.easeInOut(duration: 0.4)) { themes.themeID = theme.id }
                        } label: {
                            ThemeCard(theme: theme, selected: themes.themeID == theme.id)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 22)
    }

    private var genresPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            header("What do you listen to?", "Pick a few. They'll lead your Trending charts on Home.")
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Genre.all) { genre in
                        let on = settings.genres.contains(genre.id)
                        Button {
                            Haptics.tap()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                if on { settings.genres.removeAll { $0 == genre.id } } else { settings.genres.append(genre.id) }
                            }
                        } label: {
                            GenreTile(genre: genre, height: 74, selected: on)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 22)
    }

    private var qualityPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            header("How should songs sound?", "Everything happens on your iPhone. No computer or server needed.")
            VStack(spacing: 12) {
                ForEach(DownloadQuality.allCases) { q in
                    Button {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.3)) { settings.quality = q }
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: q.icon)
                                .font(.title2)
                                .foregroundColor(settings.quality == q ? themes.theme.onAccent : themes.theme.accent)
                                .frame(width: 46, height: 46)
                                .background(RoundedRectangle(cornerRadius: 12)
                                    .fill(settings.quality == q ? themes.theme.accent : themes.theme.accent.opacity(0.14)))
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(q.title).font(.headline)
                                    if q == .enhanced {
                                        Text("RECOMMENDED")
                                            .font(.system(size: 9, weight: .heavy))
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Capsule().fill(themes.theme.accent.opacity(0.2)))
                                            .foregroundColor(themes.theme.accent)
                                    }
                                }
                                Text(q.detail).font(.subheadline).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(.primary)
                        .padding(14)
                        .background(themes.theme.card, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18)
                            .stroke(settings.quality == q ? themes.theme.accent : .clear, lineWidth: 2))
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle").font(.title2).foregroundStyle(.secondary)
                TextField("Your name (optional, for greetings)", text: $settings.userName)
                    .textInputAutocapitalization(.words)
            }
            .padding(14)
            .background(themes.theme.card, in: RoundedRectangle(cornerRadius: 14))
            Spacer()
        }
        .padding(.horizontal, 22)
    }

    // MARK: Pieces

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 32, weight: .heavy, design: .rounded))
            Text(subtitle).foregroundStyle(.secondary)
        }
        .padding(.top, 30)
    }

    private var footer: some View {
        VStack(spacing: 16) {
            HStack(spacing: 7) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule()
                        .fill(i == page ? themes.theme.accent : Color.primary.opacity(0.2))
                        .frame(width: i == page ? 24 : 7, height: 7)
                }
            }
            .animation(.spring(), value: page)

            Button {
                Haptics.tap()
                if page < 3 { withAnimation { page += 1 } } else { onFinish() }
            } label: {
                HStack {
                    Text(page == 0 ? "Get started" : page < 3 ? "Continue" : "Start listening")
                    Image(systemName: page < 3 ? "arrow.right" : "play.fill")
                }
                .font(.headline)
                .foregroundColor(themes.theme.onAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(
                    LinearGradient(colors: [themes.theme.accent, themes.theme.accent.opacity(0.75)],
                                   startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 18))
                .shadow(color: themes.theme.accent.opacity(0.4), radius: 14, y: 6)
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, 24)

            if page > 0 && page < 3 {
                Button("Skip") { onFinish() }
                    .foregroundStyle(.secondary)
            } else {
                Text(" ").font(.body)   // keeps the layout steady
            }
        }
        .padding(.bottom, 16)
    }
}

struct FeaturePill: View {
    let icon: String
    let text: String
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule().fill(themes.theme.card))
    }
}

/// The Tunebox mark: gradient tile with a note and sound waves.
struct AppLogo: View {
    var size: CGFloat
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27)
                .fill(LinearGradient(colors: [themes.theme.accent, themes.theme.accent.opacity(0.55)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: size * 0.27)
                .fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center))
            Image(systemName: "music.note")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundColor(themes.theme.onAccent)
                .offset(x: -size * 0.06)
            Image(systemName: "wave.3.right")
                .font(.system(size: size * 0.2, weight: .bold))
                .foregroundColor(themes.theme.onAccent.opacity(0.85))
                .offset(x: size * 0.25, y: -size * 0.08)
        }
        .frame(width: size, height: size)
        .shadow(color: themes.theme.accent.opacity(0.5), radius: size * 0.2, y: size * 0.06)
    }
}

/// Colourful genre tile (Search browse + onboarding).
struct GenreTile: View {
    let genre: Genre
    var height: CGFloat = 96
    var selected: Bool = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: genre.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: genre.icon)
                .font(.system(size: height * 0.55, weight: .bold))
                .foregroundColor(.white.opacity(0.22))
                .rotationEffect(.degrees(18))
                .offset(x: 12, y: height * 0.22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            Text(genre.name)
                .font(.headline.weight(.heavy))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .padding(12)
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white, lineWidth: selected ? 3 : 0))
        .scaleEffect(selected ? 0.97 : 1)
    }
}

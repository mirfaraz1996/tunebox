import SwiftUI

struct SoundStudioView: View {
    @EnvironmentObject var sound: SoundSettings
    @EnvironmentObject var themes: ThemeManager
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var player: PlayerController
    @Environment(\.dismiss) private var dismiss
    var showsDone = false

    var body: some View {
        List {
            Section {
                Toggle(isOn: $sound.enabled.animation()) {
                    Label("Sound Studio", systemImage: "slider.vertical.3")
                        .font(.body.weight(.semibold))
                }
                .tint(themes.theme.accent)
                .themedRow()
            } footer: {
                Text("Shapes the sound live while you listen. Switch it off to hear the file exactly as downloaded.")
            }

            Section {
                HStack(spacing: 12) {
                    Image(systemName: player.backend == .studio ? "waveform.circle.fill" : "play.circle.fill")
                        .font(.title2)
                        .foregroundColor(player.backend == .studio ? themes.theme.accent : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.backend == .studio ? "Studio player · effects on" : "Simple player · no effects")
                            .font(.subheadline.weight(.semibold))
                        if let issue = player.audioIssue {
                            Text(issue).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .themedRow()
                if player.backend == .simple && !player.forceSimple {
                    Button {
                        Haptics.tap()
                        player.retryStudio()
                    } label: {
                        Label("Try the effects engine again", systemImage: "arrow.clockwise")
                    }
                    .themedRow()
                }
                Toggle(isOn: Binding(get: { player.forceSimple }, set: { player.setForceSimple($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use simple player")
                        Text("Apple's standard player. Always works, but Sound Studio effects are off.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tint(themes.theme.accent)
                .themedRow()
            } header: {
                Text("Player")
            }

            if sound.enabled {
                Section("Equalizer · \(sound.presetName)") {
                    EQCurveView(gains: sound.gains, color: themes.theme.accent)
                        .frame(height: 90)
                        .padding(.vertical, 6)
                        .themedRow()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(EQPreset.all) { preset in
                                PresetChip(title: preset.name, icon: preset.icon,
                                           selected: sound.presetID == preset.id) {
                                    Haptics.tap()
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { sound.presetID = preset.id }
                                }
                            }
                            PresetChip(title: "Custom", icon: "slider.horizontal.3", selected: sound.isCustom) {
                                Haptics.tap()
                                withAnimation { sound.setCustomGain(sound.gains.first ?? 0, band: 0) }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                    .themedRow()
                    EQSliders()
                        .themedRow()
                }

                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(Vibe.allCases) { vibe in
                            VibeTile(vibe: vibe, selected: sound.vibe == vibe) {
                                Haptics.tap()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { sound.vibe = vibe }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                    .themedRow()
                } header: {
                    Text("Vibe")
                } footer: {
                    Text("Nightcore speeds up with higher pitch. Slowed + Reverb is the dreamy late-night version.")
                }

                Section("Space") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Ambience", systemImage: "building.columns")
                            Spacer()
                            Text(sound.ambience < 1 ? "Off" : "\(Int(sound.ambience))%")
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Slider(value: $sound.ambience, in: 0...50)
                    }
                    .themedRow()
                    Toggle(isOn: $sound.spatial8D) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("8D Audio", systemImage: "headphones.circle")
                            Text("The music slowly circles around your head. Use headphones.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tint(themes.theme.accent)
                    .themedRow()
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Volume boost", systemImage: "speaker.wave.3")
                            Spacer()
                            Text(sound.boost < 0.5 ? "Off" : "+\(String(format: "%.1f", sound.boost)) dB")
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Slider(value: $sound.boost, in: 0...8)
                    }
                    .themedRow()
                } footer: {
                    Text("Louder without distortion: a smart limiter catches the peaks, so EQ boosts never clip.")
                }

                Section {
                    Button(role: .destructive) {
                        withAnimation { sound.reset() }
                    } label: {
                        Label("Reset Sound Studio", systemImage: "arrow.counterclockwise")
                    }
                    .themedRow()
                }
            }

            Section {
                ForEach(DownloadQuality.allCases) { q in
                    Button {
                        Haptics.tap()
                        settings.quality = q
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: q.icon)
                                .font(.title3)
                                .foregroundColor(themes.theme.accent)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(q.title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                                Text(q.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if settings.quality == q {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(themes.theme.accent)
                            }
                        }
                    }
                    .themedRow()
                }
            } header: {
                Text("Download quality")
            } footer: {
                Text("Applies to new downloads. Long-press a song to re-download it in this quality.")
            }
        }
        .themedList()
        .navigationTitle("Sound Studio")
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct PresetChip: View {
    let title: String
    let icon: String
    let selected: Bool
    let action: () -> Void
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(selected ? themes.theme.onAccent : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? themes.theme.accent : Color.primary.opacity(0.08)))
        }
        .buttonStyle(PressableStyle())
    }
}

struct VibeTile: View {
    let vibe: Vibe
    let selected: Bool
    let action: () -> Void
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: vibe.icon).font(.title2)
                Text(vibe.name).font(.caption.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
            }
            .foregroundColor(selected ? themes.theme.onAccent : .primary)
            .frame(maxWidth: .infinity, minHeight: 74)
            .background(RoundedRectangle(cornerRadius: 14)
                .fill(selected ? AnyShapeStyle(LinearGradient(colors: [themes.theme.accent, themes.theme.accent.opacity(0.7)],
                                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                               : AnyShapeStyle(Color.primary.opacity(0.07))))
            .scaleEffect(selected ? 1.03 : 1)
        }
        .buttonStyle(PressableStyle())
    }
}

/// Ten vertical sliders, one per band.
struct EQSliders: View {
    @EnvironmentObject var sound: SoundSettings
    @EnvironmentObject var themes: ThemeManager

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(0..<10, id: \.self) { band in
                VStack(spacing: 6) {
                    Text(gainText(sound.gains[band]))
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                    VerticalSlider(value: Binding(
                        get: { sound.gains[band] },
                        set: { sound.setCustomGain(($0 * 2).rounded() / 2, band: band) }
                    ), color: themes.theme.accent)
                    .frame(width: 26, height: 130)
                    Text(EQPreset.bandLabels[band])
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
    }

    private func gainText(_ g: Float) -> String {
        g == 0 ? "0" : String(format: "%+.0f", g)
    }
}

struct VerticalSlider: View {
    @Binding var value: Float      // -12…+12 dB
    var color: Color
    private static let range: ClosedRange<Float> = -12...12

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let frac = CGFloat((value - Self.range.lowerBound) / (Self.range.upperBound - Self.range.lowerBound))
            let mid = h / 2
            let knobY = h - frac * h
            ZStack(alignment: .top) {
                Capsule().fill(Color.primary.opacity(0.1)).frame(width: 4)
                    .frame(maxWidth: .infinity)
                Rectangle().fill(color)
                    .frame(width: 4, height: abs(knobY - mid))
                    .offset(y: min(knobY, mid))
                    .frame(maxWidth: .infinity)
                Circle().fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .overlay(Circle().stroke(color, lineWidth: 2))
                    .frame(width: 18, height: 18)
                    .offset(y: knobY - 9)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let f = 1 - min(max(g.location.y / h, 0), 1)
                value = Self.range.lowerBound + Float(f) * (Self.range.upperBound - Self.range.lowerBound)
            })
        }
    }
}

/// Smooth curve of the current EQ.
struct EQCurveView: View {
    let gains: [Float]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let points: [CGPoint] = curvePoints(width: w, height: h)
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h / 2))
                    p.addLine(to: CGPoint(x: w, y: h / 2))
                }
                .stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                curve(points, closeTo: h)
                    .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                curve(points, closeTo: nil)
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: gains)
    }

    private func curvePoints(width w: CGFloat, height h: CGFloat) -> [CGPoint] {
        let steps: CGFloat = CGFloat(max(gains.count - 1, 1))
        let half: CGFloat = h / 2
        var pts: [CGPoint] = []
        for (i, g) in gains.enumerated() {
            let x: CGFloat = w * CGFloat(i) / steps
            let y: CGFloat = half - CGFloat(g) / 12 * (half - 6)
            pts.append(CGPoint(x: x, y: y))
        }
        return pts
    }

    private func curve(_ pts: [CGPoint], closeTo bottom: CGFloat?) -> Path {
        Path { p in
            guard let first = pts.first else { return }
            p.move(to: first)
            for i in 1..<pts.count {
                let a = pts[i - 1], b = pts[i]
                let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                p.addQuadCurve(to: mid, control: a)
                if i == pts.count - 1 { p.addQuadCurve(to: b, control: b) }
            }
            if let bottom, let last = pts.last {
                p.addLine(to: CGPoint(x: last.x, y: bottom))
                p.addLine(to: CGPoint(x: first.x, y: bottom))
                p.closeSubpath()
            }
        }
    }
}

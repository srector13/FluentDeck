import SwiftUI

/// Sound, as on Windows' quick settings: the output device, master and mic volume, and each app's
/// volume with its real icon. The medium size shows the output devices as chips over the output
/// and microphone sliders; larger sizes and the drawer add every app, two across.
struct VolumeMixerPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "audio.mixer",
        title: "Volume Mixer",
        summary: "Output and microphone volume at a glance, and which speakers play. Slide the handle up for each app’s volume.",
        symbol: "speaker.wave.2",
        requires: "audio",
        sizes: [.small, .medium, .large, .banner, .wide],
        defaultSize: .medium,
        drawer: { AnyView(VolumeMixerDrawer(ctx: $0)) },
        drawerSizes: [.small, .medium],
        view: { AnyView(VolumeMixerPanel(ctx: $0)) },
        // "· Speakers (Realtek Audio)": where the sound is going.
        subtitle: { ctx in ctx.state("audio", as: AudioState.self)?.output?.name })

    @Environment(\.theme) private var theme

    var body: some View {
        if let a = ctx.state("audio", as: AudioState.self) {
            switch ctx.size {
            case .small: small(a)
            case .medium: medium(a)
            default: full(a)
            }
        } else {
            PanelEmptyState(symbol: "speaker.slash", text: "Audio unavailable")
        }
    }

    private func small(_ a: AudioState) -> some View {
        VStack(spacing: 6) {
            if let out = a.output {
                Text("\(Int((out.volume * 100).rounded()))")
                    .font(AppFont.titleLarge)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(out.muted ? theme.textTertiary : theme.textPrimary)
                HStack(spacing: 4) {
                    IconButton(symbol: "minus", size: 15, label: "Volume down") { ctx.run("audio", "setVolume", ["volume": .number(max(0, out.volume - 0.05))]) }
                    IconButton(symbol: Self.speakerSymbol(out), size: 15, tint: out.muted ? theme.critical : nil, label: "Mute") { ctx.run("audio", "toggleMute") }
                    IconButton(symbol: "plus", size: 15, label: "Volume up") { ctx.run("audio", "setVolume", ["volume": .number(min(1, out.volume + 0.05))]) }
                }
            } else {
                PanelEmptyState(symbol: "speaker.slash", text: "No output")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The output devices as chips (the one playing lit), then the output and microphone sliders,
    /// spread down the card.
    private func medium(_ a: AudioState) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if a.devices.count > 1 {
                DeviceChips(ctx: ctx, audio: a)
                Spacer(minLength: 10)
            }
            if let out = a.output {
                SliderRow(symbol: Self.speakerSymbol(out), name: out.name, volume: out.volume, muted: out.muted,
                          onMute: { ctx.run("audio", "toggleMute") },
                          onVolume: { v in ctx.send("audio", "setVolume", ["volume": .number(v)]) })
            } else {
                Text("No output device").font(AppFont.caption).foregroundStyle(theme.textTertiary)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            }
            if let mic = a.input {
                Spacer(minLength: 10)
                SliderRow(symbol: mic.muted ? "mic.slash" : "mic", name: mic.name, volume: mic.volume, muted: mic.muted,
                          onMute: { ctx.run("audio", "toggleMicMute") },
                          onVolume: { v in ctx.send("audio", "setMicVolume", ["volume": .number(v)]) })
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Large, banner and wide: every slider two across, labelled above, with the device chips on
    /// top where there's room for them.
    private func full(_ a: AudioState) -> some View {
        let shallow = ctx.size == .banner
        return GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !shallow && a.devices.count > 1 {
                        DeviceChips(ctx: ctx, audio: a)
                    }
                    MixerRows(ctx: ctx, audio: a, columns: 2)
                }
                .padding(.top, shallow ? 0 : 4)
                // Rows sit in the middle of a shallow panel; a taller one reads from the top.
                .frame(minHeight: g.size.height, alignment: shallow ? .center : .top)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    static func speakerSymbol(_ e: AudioEndpointState) -> String {
        if e.muted || e.volume <= 0.001 { return "speaker.slash" }
        return e.volume < 0.33 ? "speaker.wave.1" : e.volume < 0.66 ? "speaker.wave.2" : "speaker.wave.3"
    }
}

/// Up to three output devices as a row of chips; the default one is lit. Tap one to play through it.
private struct DeviceChips: View {
    let ctx: PanelContext
    let audio: AudioState
    @Environment(\.theme) private var theme

    /// The first three devices, swapping in the default one if it's further down the list.
    private var shown: [AudioDevice] {
        var shown = Array(audio.devices.prefix(3))
        if let current = audio.devices.first(where: \.isDefault), !shown.contains(current), !shown.isEmpty {
            shown[shown.count - 1] = current
        }
        return shown
    }

    /// "Speakers (Realtek Audio)" → "Speakers": the chips are small.
    static func shortName(_ name: String) -> String {
        guard let open = name.firstIndex(of: "("), open > name.startIndex else { return name }
        let short = name[..<open].trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? name : short
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(shown) { d in
                Button {
                    if !d.isDefault { ctx.run("audio", "setDefaultDevice", ["id": .string(d.id)]) }
                } label: {
                    Text(Self.shortName(d.name))
                        .font(.system(size: 12, weight: d.isDefault ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(TileButtonStyle(on: d.isDefault, radius: Metrics.controlRadius))
                .frame(height: 34)
                .accessibilityLabel("Sound output: \(d.name)")
                .accessibilityAddTraits(d.isDefault ? .isSelected : [])
            }
        }
    }
}

/// One slider on a line: the icon (tap to mute), the Windows slider and the level.
private struct SliderRow: View {
    let symbol: String
    let name: String
    let volume: Double
    let muted: Bool
    let onMute: () -> Void
    let onVolume: (Double) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onMute) {
                Image(systemName: symbol)
                    .font(.system(size: 17))
                    .foregroundStyle(muted ? theme.critical : theme.textPrimary)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DimOnPress())
            .padding(.leading, -6) // the glyph, not its touch target, lines up with the edge
            .accessibilityLabel(muted ? "Unmute \(name)" : "Mute \(name)")
            RemoteSlider(remote: volume, send: onVolume)
                .frame(height: 28)
                .accessibilityLabel("\(name) volume")
            Text("\(Int((volume * 100).rounded()))")
                .font(.system(size: 12.5))
                .monospacedDigit()
                .foregroundStyle(muted ? theme.textTertiary : theme.textPrimary)
                .frame(width: 28, alignment: .trailing)
        }
    }
}

/// The slider rows: output, microphone and, if asked, one per app playing sound — each with its
/// name above it.
private struct MixerRows: View {
    let ctx: PanelContext
    let audio: AudioState
    var apps = true
    var columns = 1
    @Environment(\.theme) private var theme

    /// Height of one row and the gap under it, for views that size themselves to the rows.
    static let rowHeight: CGFloat = 72

    static func count(_ audio: AudioState, apps: Bool = true) -> Int {
        1 + (audio.input == nil ? 0 : 1) + (apps ? audio.sessions.count : 0)
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28, alignment: .top), count: columns), alignment: .leading, spacing: 18) {
            if let out = audio.output {
                VolumeRow(symbol: VolumeMixerPanel.speakerSymbol(out), icon: nil, title: out.name, volume: out.volume, muted: out.muted,
                          onMute: { ctx.run("audio", "toggleMute") },
                          onVolume: { v in ctx.send("audio", "setVolume", ["volume": .number(v)]) },
                          menu: {
                              [ActionItem.header("Sound output")] + audio.devices.map { d in
                                  ActionItem.action(d.name, checked: d.isDefault) {
                                      ctx.run("audio", "setDefaultDevice", ["id": .string(d.id)])
                                  }
                              }
                          })
            } else {
                Text("No output device").font(AppFont.caption).foregroundStyle(theme.textTertiary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget, alignment: .leading)
            }
            if let mic = audio.input {
                VolumeRow(symbol: mic.muted ? "mic.slash" : "mic", icon: nil, title: mic.name, volume: mic.volume, muted: mic.muted,
                          onMute: { ctx.run("audio", "toggleMicMute") },
                          onVolume: { v in ctx.send("audio", "setMicVolume", ["volume": .number(v)]) })
            }
            if apps {
                ForEach(audio.sessions) { s in
                    VolumeRow(symbol: s.icon == nil ? "app" : nil, icon: s.icon, title: s.name, volume: s.volume, muted: s.muted,
                              onMute: { ctx.run("audio", "toggleSessionMute", ["id": .string(s.id)]) },
                              onVolume: { v in ctx.send("audio", "setSessionVolume", ["id": .string(s.id), "volume": .number(v)]) })
                        .opacity(s.active ? 1 : 0.7)
                }
            }
        }
    }
}

/// The mixer's drawer: every slider, two across, as tall as its rows need.
struct VolumeMixerDrawer: View {
    let ctx: PanelContext

    var body: some View {
        if let audio = ctx.state("audio", as: AudioState.self) {
            let rows = (MixerRows.count(audio) + 1) / 2
            ScrollView {
                MixerRows(ctx: ctx, audio: audio, columns: 2)
                    .padding(.top, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(CGFloat(rows) * MixerRows.rowHeight + 4, 430))
        } else {
            PanelEmptyState(symbol: "speaker.slash", text: "Audio unavailable").frame(height: 120)
        }
    }
}

/// A labelled slider: the name above (the output's opens the device picker), then the icon — the
/// app's own, in a small rounded square — the slider and the level.
private struct VolumeRow: View {
    let symbol: String?
    let icon: String?
    let title: String
    let volume: Double
    let muted: Bool
    let onMute: () -> Void
    let onVolume: (Double) -> Void
    /// When set, the title opens this menu (the output device picker).
    var menu: (() -> [ActionItem])? = nil
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let menu {
                ActionMenu(items: menu) {
                    HStack(spacing: 5) {
                        Text(title).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.vertical, 10) // a taller touch target than the text
                    .contentShape(Rectangle())
                }
                .padding(.vertical, -10)
                .zIndex(1)
                .accessibilityLabel("Sound output: \(title)")
            } else {
                Text(title).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary).lineLimit(1)
            }

            HStack(spacing: 12) {
                Button(action: onMute) {
                    ZStack {
                        if let icon {
                            RemoteImage(path: icon, contentMode: .fit) {
                                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.controlFillSecondary)
                            }
                            .frame(width: 20, height: 20)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .saturation(muted ? 0 : 1)
                            .opacity(muted ? 0.5 : 1)
                        } else if let symbol {
                            Image(systemName: symbol).font(.system(size: 17))
                        }
                        if muted && icon != nil {
                            Image(systemName: "speaker.slash.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(theme.critical)
                                .offset(x: 11, y: 10)
                        }
                    }
                    .foregroundStyle(muted ? theme.critical : theme.textPrimary)
                    .frame(width: 28, height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DimOnPress())
                .padding(.leading, -4) // the icon, not its touch target, lines up with the edge
                .accessibilityLabel(muted ? "Unmute \(title)" : "Mute \(title)")

                RemoteSlider(remote: volume, send: onVolume)
                    .frame(height: 28)
                    .accessibilityLabel("\(title) volume")

                Text("\(Int((volume * 100).rounded()))")
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(muted ? theme.textTertiary : theme.textPrimary)
                    .frame(width: 28, alignment: .trailing)
            }
        }
    }
}

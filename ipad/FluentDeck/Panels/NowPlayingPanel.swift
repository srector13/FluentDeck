import SwiftUI

/// Now Playing — whatever Windows' media flyout shows (Spotify, Apple Music, browsers…).
struct NowPlayingPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "media.nowPlaying",
        title: "Now Playing",
        summary: "Album art, playback controls and a scrubber for whatever is playing on the PC.",
        symbol: "music.note",
        requires: "media",
        sizes: [.medium, .large, .tall, .wide],
        defaultSize: .tall,
        drawer: { AnyView(NowPlayingDrawer(ctx: $0)) },
        drawerSizes: [.medium],
        view: { AnyView(NowPlayingPanel(ctx: $0)) },
        // "· Spotify": the app that's playing, with the switcher at the right of the header.
        subtitle: { ctx in
            guard let m = ctx.state("media", as: MediaState.self), m.hasSession else { return nil }
            return m.source?.name
        },
        accessory: { ctx in AnyView(SourceAccessory(ctx: ctx)) })

    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings

    var body: some View {
        if let m = ctx.state("media", as: MediaState.self), m.hasSession {
            switch ctx.size {
            case .medium: medium(m)
            case .wide: wide(m)
            default: centered(m)
            }
        } else {
            VStack(spacing: 12) {
                PanelEmptyState(symbol: "music.note", text: "Nothing is playing")
                TransportRow(ctx: ctx, media: nil, prominent: false)
            }
        }
    }

    /// The app's own volume in Windows' mixer, when the PC reports one for the player.
    private func appSession(_ m: MediaState) -> AudioAppState? {
        Self.appSession(for: m, in: ctx.state("audio", as: AudioState.self))
    }

    /// The mixer session that belongs to the player: the same name, or one name inside the other
    /// ("Spotify" and "Spotify Premium"), ignoring case.
    static func appSession(for m: MediaState, in audio: AudioState?) -> AudioAppState? {
        guard let audio, let source = m.source?.name.lowercased(), !source.isEmpty else { return nil }
        if let exact = audio.sessions.first(where: { $0.name.lowercased() == source }) { return exact }
        return audio.sessions.first { s in
            let name = s.name.lowercased()
            return !name.isEmpty && (name.contains(source) || source.contains(name))
        }
    }

    /// Large and tall: everything on the centre line — cover (or record), title, artist and album,
    /// scrubber, transport and the player's own volume — spread to fill the card like a record sleeve.
    private func centered(_ m: MediaState) -> some View {
        let session = appSession(m)
        let inline = !settings.widgetHeaders
        return GeometryReader { g in
            // What sits under the cover: titles, the scrubber, the transport and the gaps between.
            let fixed: CGFloat = 50 + 20 + 56 + 3 * 12 + (inline ? 34 : 0)
            let volumeRow: CGFloat = 54
            let room = g.size.height - fixed
            // The volume row only where it leaves the cover a good size.
            let showVolume = session != nil && room - volumeRow >= g.size.width * 0.45
            let art = max(60, min(g.size.width * 0.87, room - (showVolume ? volumeRow : 0)))
            VStack(spacing: 0) {
                if inline {
                    SourcePicker(ctx: ctx, media: m).padding(.bottom, 6)
                }
                CoverArt(media: m).frame(width: art, height: art)
                Spacer(minLength: 12)
                VStack(spacing: 4) {
                    Text(m.title ?? "Unknown title")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(Self.byline(m))
                        .font(.system(size: 14))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .multilineTextAlignment(.center)
                Spacer(minLength: 12)
                Scrubber(ctx: ctx, media: m).frame(height: 20)
                Spacer(minLength: 12)
                TransportRow(ctx: ctx, media: m, prominent: true)
                if showVolume, let session {
                    Spacer(minLength: 12)
                    AppVolumeRow(ctx: ctx, session: session)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    /// A row across the board: the cover on the left, the rest beside it.
    private func medium(_ m: MediaState) -> some View {
        HStack(spacing: 16) {
            CoverArt(media: m)
            VStack(alignment: .leading, spacing: 0) {
                Text(m.title ?? "Unknown title")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(Self.byline(m))
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .padding(.top, 2)
                Spacer(minLength: 4)
                Scrubber(ctx: ctx, media: m, compact: true).frame(height: 16)
                Spacer(minLength: 4)
                TransportRow(ctx: ctx, media: m, prominent: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func wide(_ m: MediaState) -> some View {
        let session = appSession(m)
        return HStack(spacing: 24) {
            CoverArt(media: m)
            VStack(alignment: .leading, spacing: 0) {
                if !settings.widgetHeaders {
                    SourcePicker(ctx: ctx, media: m).padding(.bottom, 4)
                }
                Text(m.title ?? "Unknown title")
                    .font(AppFont.title)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(Self.byline(m))
                    .font(.system(size: 15))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .padding(.top, 4)
                Spacer(minLength: 8)
                Scrubber(ctx: ctx, media: m).frame(height: 20)
                Spacer(minLength: 8)
                TransportRow(ctx: ctx, media: m, prominent: true)
                if let session {
                    AppVolumeRow(ctx: ctx, session: session).padding(.top, 12)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "Artist — Album", leaving out what the player doesn't say.
    static func byline(_ m: MediaState) -> String {
        [m.artist, m.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " — ")
    }
}

/// The compact player's drawer: large cover, source, scrubber, the full transport and the app's volume.
struct NowPlayingDrawer: View {
    let ctx: PanelContext
    @Environment(\.theme) private var theme

    var body: some View {
        if let m = ctx.state("media", as: MediaState.self), m.hasSession {
            let session = NowPlayingPanel.appSession(for: m, in: ctx.state("audio", as: AudioState.self))
            HStack(alignment: .center, spacing: 26) {
                CoverArt(media: m).frame(width: 210, height: 210)
                VStack(alignment: .leading, spacing: 0) {
                    SourcePicker(ctx: ctx, media: m)
                    Text(m.title ?? "Unknown title")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Text(NowPlayingPanel.byline(m))
                        .font(.system(size: 14))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .padding(.top, 3)
                    Spacer(minLength: 8)
                    Scrubber(ctx: ctx, media: m).frame(height: 20)
                    Spacer(minLength: 6)
                    TransportRow(ctx: ctx, media: m, prominent: true)
                    if let session {
                        AppVolumeRow(ctx: ctx, session: session).padding(.top, 10)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: session == nil ? 220 : 250)
        } else {
            PanelEmptyState(symbol: "music.note", text: "Nothing is playing").frame(height: 120)
        }
    }
}

// MARK: - Cover art

/// The cover as the settings ask: music on a spinning record, or square art. Podcasts always
/// keep their square art.
private struct CoverArt: View {
    let media: MediaState
    @Environment(AppSettings.self) private var settings

    var body: some View {
        if settings.recordArt && !media.podcast {
            RecordArt(path: media.artwork, playing: media.isPlaying)
        } else {
            Artwork(path: media.artwork, radius: Metrics.artRadius)
                .aspectRatio(1, contentMode: .fit)
        }
    }
}

/// Square cover art with rounded corners, or a music note while there is none.
private struct Artwork: View {
    let path: String?
    var radius: CGFloat = 12
    @Environment(\.theme) private var theme

    var body: some View {
        // The clear square takes the size it's given; the picture fills it and is cut to its corners.
        Color.clear
            .overlay {
                RemoteImage(path: path) {
                    ZStack {
                        theme.controlFill
                        Image(systemName: "music.note").font(.system(size: 28, weight: .light)).foregroundStyle(theme.textTertiary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 12)
            .accessibilityHidden(true)
    }
}

/// Music as a record: the cover cut to a circle on a dark disc with a ring at its rim and a
/// spindle hole in the middle, turning once every 12 seconds while it plays.
private struct RecordArt: View {
    let path: String?
    let playing: Bool
    @Environment(\.theme) private var theme
    /// How far the record had turned when it last stopped.
    @State private var resting: Double = 0
    /// When it started turning this time; nil while stopped.
    @State private var spinningSince: Date?

    private static let degreesPerSecond = 360.0 / 12

    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            let label = d * 252 / 338
            ZStack {
                Circle().fill(Color(hex: "#111111"))
                Circle().strokeBorder(Color(hex: "#161218"), lineWidth: max(5, d * 11 / 338))
                // A couple of faint grooves between the label and the rim.
                ForEach([0.82, 0.9], id: \.self) { f in
                    Circle()
                        .stroke(Color.white.opacity(0.04), lineWidth: 1)
                        .frame(width: d * f, height: d * f)
                }
                // Only the label turns (the disc is plain black); the timeline stops while paused.
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing)) { timeline in
                    cover(label: label, hole: max(8, d * 24 / 338))
                        .rotationEffect(.degrees(turned(at: timeline.date)))
                }
            }
            .frame(width: d, height: d)
            .compositingGroup()
            .shadow(color: .black.opacity(0.5), radius: d * 0.06, y: d * 0.05)
            .frame(width: g.size.width, height: g.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .onAppear { if playing { spinningSince = .now } }
        .onChange(of: playing) { _, nowPlaying in
            if nowPlaying {
                spinningSince = .now
            } else {
                resting = turned(at: .now)
                spinningSince = nil
            }
        }
    }

    private func cover(label: CGFloat, hole: CGFloat) -> some View {
        RemoteImage(path: path) {
            ZStack {
                Color(hex: "#2A2632")
                Image(systemName: "music.note")
                    .font(.system(size: max(20, label * 0.18), weight: .light))
                    .foregroundStyle(theme.textTertiary)
                    .offset(y: -label * 0.2)
            }
        }
        .frame(width: label, height: label)
        .clipShape(Circle())
        .overlay(Circle().fill(Color(hex: "#161218")).frame(width: hole, height: hole))
    }

    private func turned(at date: Date) -> Double {
        let spun = spinningSince.map { max(0, date.timeIntervalSince($0)) * Self.degreesPerSecond } ?? 0
        return (resting + spun).truncatingRemainder(dividingBy: 360)
    }
}

// MARK: - Source

/// The header's switcher: a small chevron that lists the apps playing on the PC.
private struct SourceAccessory: View {
    let ctx: PanelContext

    var body: some View {
        if let m = ctx.state("media", as: MediaState.self), m.sessions.count > 1 {
            SourcePicker(ctx: ctx, media: m, compact: true)
        }
    }
}

/// Which app is playing — tap to switch between media sessions. Compact, it is just a chevron
/// (the header already names the app); otherwise the app's name with a chevron.
private struct SourcePicker: View {
    let ctx: PanelContext
    let media: MediaState
    var compact = false
    @Environment(\.theme) private var theme

    var body: some View {
        ActionMenu(items: {
            [ActionItem.header("Playing on the PC")] + media.sessions.map { s in
                ActionItem.action(s.name, checked: s.appId == media.source?.appId) {
                    ctx.run("media", "selectSession", ["appId": .string(s.appId)])
                }
            }
        }) {
            Group {
                if compact {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 30, height: 30)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform").font(.system(size: 12))
                        Text(media.source?.name ?? "Media").font(AppFont.caption).lineLimit(1)
                        if media.sessions.count > 1 { Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)) }
                    }
                    .frame(minHeight: 28)
                }
            }
            .foregroundStyle(theme.textSecondary)
            .contentShape(Rectangle())
        }
        .disabled(media.sessions.count < 2)
        .accessibilityLabel("Playing on \(media.source?.name ?? "the PC")")
    }
}

// MARK: - Scrubber

/// Live position (interpolated locally, at the player's speed) on a thin line you can drag, with
/// the time gone on its left and the time left on its right. Red for music, the accent for podcasts.
private struct Scrubber: View {
    let ctx: PanelContext
    let media: MediaState
    var compact = false
    @Environment(\.theme) private var theme
    @State private var scrub: Double?

    var body: some View {
        let received = ctx.box("media").receivedAt
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let live = media.isPlaying ? media.position + timeline.date.timeIntervalSince(received) * (media.rate ?? 1) : media.position
            let position = min(max(scrub ?? live, 0), max(media.duration, 0))
            HStack(spacing: compact ? 8 : 10) {
                Text(Self.format(position))
                PillSlider(
                    value: Binding(get: { position }, set: { scrub = $0 }),
                    range: 0...max(media.duration, 1),
                    enabled: media.canSeek,
                    thickness: 3,
                    tint: media.podcast ? theme.accent : theme.playback,
                    onEditingChanged: { editing in
                        guard !editing, let target = scrub else { return }
                        ctx.run("media", "seek", ["seconds": .number(target)])
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 800_000_000)
                            scrub = nil
                        }
                    })
                    .accessibilityLabel("Position")
                Text(media.duration > 0 ? "−" + Self.format(media.duration - position) : "")
            }
            .font(.system(size: compact ? 11 : 11.5))
            .monospacedDigit()
            .foregroundStyle(theme.textSecondary)
        }
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(max(seconds, 0).rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Volume

/// The player's own volume in Windows' mixer: its name, a slider and the level.
private struct AppVolumeRow: View {
    let ctx: PanelContext
    let session: AudioAppState
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Text(session.name)
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: 110, alignment: .leading)
            RemoteSlider(remote: session.volume, send: { v in
                ctx.send("audio", "setSessionVolume", ["id": .string(session.id), "volume": .number(v)])
            })
            .frame(height: 28)
            .accessibilityLabel("\(session.name) volume")
            Text("\(Int((session.volume * 100).rounded()))")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(session.muted ? theme.textTertiary : theme.textPrimary)
                .frame(width: 26, alignment: .trailing)
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(theme.divider).frame(height: 1) }
    }
}

// MARK: - Transport

/// Previous, play and next (with shuffle and repeat when there's room), or the podcast controls.
/// Prominent rows spread across the card with a large play disc; compact ones are smaller.
private struct TransportRow: View {
    let ctx: PanelContext
    let media: MediaState?
    var prominent: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        if let m = media, m.podcast {
            podcastRow(m)
        } else {
            musicRow
        }
    }

    private var musicRow: some View {
        let m = media
        let canShuffle = prominent && m?.canShuffle == true
        let canRepeat = prominent && m?.canRepeat == true
        let mode = m?.`repeat` ?? "none"
        return HStack(spacing: 0) {
            if prominent {
                // Kept in place (if invisible) when the player can't shuffle, so play stays centred.
                IconButton(symbol: "shuffle", size: 17, tint: m?.shuffle == true ? theme.accent : theme.textSecondary, label: "Shuffle") {
                    ctx.run("media", "shuffle", ["on": .bool(!(m?.shuffle ?? false))])
                }
                .disabled(!canShuffle)
                .opacity(canShuffle ? 1 : 0)
                .accessibilityHidden(!canShuffle)
                Spacer(minLength: 0)
            }
            IconButton(symbol: "backward.fill", size: prominent ? 20 : 16, label: "Previous") { ctx.run("media", "previous") }
                .disabled(m != nil && m?.canPrevious == false)
            Spacer(minLength: 0)
            PlayPauseButton(playing: m?.isPlaying ?? false, size: prominent ? 54 : 42) { ctx.run("media", "playPause") }
            Spacer(minLength: 0)
            IconButton(symbol: "forward.fill", size: prominent ? 20 : 16, label: "Next") { ctx.run("media", "next") }
                .disabled(m != nil && m?.canNext == false)
            if prominent {
                Spacer(minLength: 0)
                IconButton(symbol: mode == "track" ? "repeat.1" : "repeat", size: 17,
                           tint: mode == "none" ? theme.textSecondary : theme.accent, label: "Repeat") {
                    ctx.run("media", "repeat")
                }
                .disabled(!canRepeat)
                .opacity(canRepeat ? 1 : 0)
                .accessibilityHidden(!canRepeat)
            }
        }
        .padding(.horizontal, -10) // the outer glyphs, not their touch targets, meet the edges
        .frame(maxWidth: .infinity)
    }

    /// As in the Podcasts app: back 15 seconds, play, ahead 30, with the speed on the left and the
    /// next episode on the right.
    private func podcastRow(_ m: MediaState) -> some View {
        let skips = m.canSkip == true
        return HStack(spacing: 0) {
            if prominent {
                SpeedMenu(ctx: ctx, media: m).opacity(m.canChangeRate == true ? 1 : 0)
                Spacer(minLength: 0)
            }
            IconButton(symbol: "gobackward.15", size: prominent ? 23 : 17, label: "Back 15 seconds") {
                ctx.run("media", "skip", ["seconds": -15])
            }
            .disabled(!skips)
            Spacer(minLength: 0)
            PlayPauseButton(playing: m.isPlaying, size: prominent ? 54 : 42) { ctx.run("media", "playPause") }
            Spacer(minLength: 0)
            IconButton(symbol: "goforward.30", size: prominent ? 23 : 17, label: "Ahead 30 seconds") {
                ctx.run("media", "skip", ["seconds": 30])
            }
            .disabled(!skips)
            if prominent {
                Spacer(minLength: 0)
                IconButton(symbol: "forward.end.fill", size: 16, tint: theme.textSecondary, label: "Next episode") { ctx.run("media", "next") }
                    .disabled(!m.canNext)
                    .opacity(m.canNext ? 1 : 0)
            }
        }
        // The speed chip's edge, or the outer glyphs, meet the card's edges.
        .padding(.leading, prominent ? 0 : -10)
        .padding(.trailing, -10)
        .frame(maxWidth: .infinity)
    }
}

/// Playback speed, for players that let Windows change it: a small chip, lit when it isn't 1×.
private struct SpeedMenu: View {
    let ctx: PanelContext
    let media: MediaState
    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings

    static let speeds: [Double] = [0.8, 1, 1.2, 1.5, 1.75, 2]

    static func label(_ rate: Double) -> String {
        let text = rate == rate.rounded() ? String(format: "%.0f", rate) : String(format: "%g", rate)
        return text + "×"
    }

    var body: some View {
        let rate = media.rate ?? 1
        let changed = abs(rate - 1) >= 0.01
        let lit = settings.lit(theme)
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        ActionMenu(items: {
            [ActionItem.header("Speed")] + Self.speeds.map { speed in
                ActionItem.action(Self.label(speed), checked: abs(speed - rate) < 0.01) {
                    ctx.run("media", "rate", ["rate": .number(speed)])
                }
            }
        }) {
            Text(Self.label(rate))
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(changed ? lit.ink : theme.textPrimary)
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 28)
                .background(shape.fill(changed ? lit.fill : theme.controlFill))
                .overlay(shape.strokeBorder(changed ? lit.edge : theme.controlEdge, lineWidth: 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(media.canChangeRate != true)
        .accessibilityLabel("Playback speed \(Self.label(rate))")
    }
}

private struct PlayPauseButton: View {
    let playing: Bool
    var size: CGFloat = 54
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.36))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
        }
        .buttonStyle(CircleFillStyle())
        .accessibilityLabel(playing ? "Pause" : "Play")
    }
}

/// The play button: a white disc with a dark glyph.
private struct CircleFillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { CircleBody(configuration: configuration) }

    struct CircleBody: View {
        let configuration: ButtonStyleConfiguration
        var body: some View {
            configuration.label
                .foregroundStyle(Color(hex: "#111111"))
                .background(Circle().fill(.white.opacity(configuration.isPressed ? 0.75 : 1)))
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .animation(.snappy(duration: 0.12), value: configuration.isPressed)
        }
    }
}

import PhotosUI
import SwiftUI

/// The app's settings, laid out as a Windows 11 settings window: sections down the left, the
/// chosen section's cards on the right.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case pc, appearance, deck, boards, remote, ai, clock, about
        var id: String { rawValue }
        var title: String {
            switch self {
            case .pc: return "This PC"
            case .appearance: return "Appearance"
            case .deck: return "Deck"
            case .boards: return "Boards"
            case .remote: return "Remote desktop"
            case .ai: return "AI server"
            case .clock: return "Clock & calendar"
            case .about: return "About"
            }
        }
        var symbol: String {
            switch self {
            case .pc: return "desktopcomputer"
            case .appearance: return "paintbrush"
            case .deck: return "square.grid.3x3"
            case .boards: return "rectangle.on.rectangle"
            case .remote: return "display"
            case .ai: return "cpu"
            case .clock: return "clock"
            case .about: return "info.circle"
            }
        }
    }

    @Environment(AppModel.self) private var app
    @Environment(AppSettings.self) private var settings
    @Environment(\.theme) private var theme
    @State private var page: Page = .appearance

    private var pages: [Page] {
        let remote = app.connection.panels.first(where: { $0.id == "desktops" })?.actions.contains("configure") == true
        return Page.allCases.filter { $0 != .remote || remote }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 250)
            Rectangle().fill(theme.divider).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(page.title)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.bottom, 14)
                        .accessibilityAddTraits(.isHeader)
                    content
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(page)
            .overlay(alignment: .topTrailing) {
                Button { app.overlays.dismissDialog() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close settings")
                .padding(10)
            }
        }
        .foregroundStyle(theme.textPrimary)
        .tint(theme.accent)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("FluentDeck Settings")
                .font(.system(size: 14, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.top, 6)
                .padding(.bottom, 14)
            ForEach(pages) { p in
                let on = p == page
                Button { page = p } label: {
                    HStack(spacing: 12) {
                        Image(systemName: p.symbol)
                            .font(.system(size: 15))
                            .frame(width: 20)
                            .foregroundStyle(on ? theme.accent : theme.textSecondary)
                        Text(p.title).font(.system(size: 14))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
                        .fill(on ? theme.controlFill : .clear))
                    .overlay(alignment: .leading) {
                        if on { Capsule().fill(theme.accent).frame(width: 3, height: 18) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .pc: PCSettings()
        case .appearance: AppearanceSettings()
        case .deck: DeckSettings()
        case .boards: BoardSettings()
        case .remote: RemoteDesktopSettings()
        case .ai: AIServerSettings()
        case .clock: ClockSettings()
        case .about:
            SettingCard(title: "Version", subtitle: "FluentDeck for iPad") {
                Text(Self.version).font(.system(size: 13)).foregroundStyle(theme.textSecondary)
            }
            SettingNote("FluentDeck talks only to the PC you pair it with, on your own network. Artwork for podcasts is looked up by show name on Apple's podcast directory.")
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty || build == short ? short : "\(short) (\(build))"
    }
}

// MARK: - Pieces

/// One setting: its name and a line about it on the left, its control on the right.
private struct SettingCard<Control: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var control: Control
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            SettingText(title: title, subtitle: subtitle)
            Spacer(minLength: 0)
            control
        }
        .settingCard()
    }
}

/// A setting that is a switch: the whole card toggles it.
private struct SettingToggle: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { SettingText(title: title, subtitle: subtitle) }
            .toggleStyle(FluentToggleStyle())
            .settingCard()
    }
}

private struct SettingText: View {
    let title: String
    var subtitle: String?
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 14))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Small print under a group of cards.
private struct SettingNote: View {
    let text: String
    @Environment(\.theme) private var theme
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .padding(.top, 4)
    }
}

/// A drop-down of choices, drawn as a Windows combo box.
private struct SettingMenu<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(Value, String)]
    @Environment(\.theme) private var theme

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { i in Text(options[i].1).tag(options[i].0) }
            }
        } label: {
            HStack {
                Text(options.first { $0.0 == selection }?.1 ?? "")
                Spacer(minLength: 8)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
            }
            .font(.system(size: 13))
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 12)
            .frame(minWidth: 180, minHeight: 34)
            .fieldBox()
        }
        .accessibilityLabel(title)
        .accessibilityValue(options.first { $0.0 == selection }?.1 ?? "")
    }
}

/// A text field drawn as a Windows text box.
private struct SettingField: View {
    let placeholder: String
    @Binding var text: String
    var secure = false
    var url = false
    var onSubmit: () -> Void = {}

    var body: some View {
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
                    .keyboardType(url ? .URL : .default)
                    .textInputAutocapitalization(url ? .never : .words)
            }
        }
        .autocorrectionDisabled()
        .submitLabel(.done)
        .onSubmit(onSubmit)
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .frame(width: 240, height: 34)
        .fieldBox()
    }
}

private extension View {
    func settingCard() -> some View { modifier(SettingCardBackground()) }
    func fieldBox() -> some View { modifier(FieldBox()) }
}

private struct SettingCardBackground: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous).fill(theme.tileFill))
            .overlay(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous).strokeBorder(theme.controlEdge))
    }
}

private struct FieldBox: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).fill(theme.controlFill))
            .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).strokeBorder(theme.controlEdge))
    }
}

/// Circles of colour; the chosen one wears a ring. Ends in a picker for any other colour.
private struct SwatchPicker: View {
    let colors: [String]
    @Binding var selection: String
    let label: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(colors, id: \.self) { hex in
                let chosen = hex.caseInsensitiveCompare(selection) == .orderedSame
                Button { selection = hex } label: {
                    Circle()
                        .fill(Color(hex: hex))
                        .overlay(Circle().strokeBorder(.white.opacity(hex == "#000000" ? 0.25 : 0), lineWidth: 1))
                        .frame(width: 24, height: 24)
                        .padding(3)
                        .overlay(Circle().strokeBorder(.white.opacity(chosen ? 0.95 : 0), lineWidth: 2))
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(label) \(hex)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
            ColorPicker("Custom \(label.lowercased())", selection: Binding(
                get: { Color(hex: selection) }, set: { selection = $0.hexString }), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 44, height: 44)
        }
    }
}

// MARK: - Pages

private struct PCSettings: View {
    @Environment(AppModel.self) private var app
    @Environment(AppSettings.self) private var settings

    var body: some View {
        if let hostId = app.connection.hostId {
            SettingCard(title: "Name", subtitle: "Only this iPad uses it. Leave empty for “\(app.connection.reportedName)”.") {
                SettingField(placeholder: app.connection.reportedName, text: Binding(
                    get: { settings.pcName(for: hostId) ?? "" },
                    set: { settings.rename(pc: hostId, to: $0) }))
            }
            if let endpoint = app.connection.endpoint {
                SettingCard(title: "Address", subtitle: "Where the iPad finds the FluentDeck host") {
                    Text(verbatim: "\(endpoint.host):\(endpoint.port)").font(.system(size: 13, design: .monospaced))
                }
            }
        }
        SettingCard(title: "Switch PC", subtitle: "Pair with or connect to another PC") {
            Button("Switch PC…") {
                app.overlays.dismissDialog()
                app.switchHost()
            }
            .buttonStyle(PillButtonStyle())
        }
        SettingToggle(title: "Keep screen awake", subtitle: "While connected, the iPad doesn't lock itself",
                      isOn: Binding(get: { app.keepAwake }, set: { app.keepAwake = $0 }))
    }
}

private struct AppearanceSettings: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.theme) private var theme
    @State private var photo: PhotosPickerItem?

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                SettingText(title: "Background", subtitle: "What the board's glass sits on")
                Spacer(minLength: 0)
                PivotTabs<AppSettings.Backdrop>(items: AppSettings.Backdrop.allCases.map { .init(id: $0, title: $0.title) },
                          selection: $settings.backdrop, compact: true)
            }
            switch settings.backdrop {
            case .wallpaper:
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                    ForEach(Wallpaper.all) { w in
                        wallpaperTile(id: w.id, name: w.name) { WallpaperView(id: w.id) }
                    }
                    PhotosPicker(selection: $photo, matching: .images) {
                        ZStack {
                            if settings.wallpaper.hasPrefix("photo") {
                                WallpaperView(id: settings.wallpaper)
                                Text("Change photo…").font(.system(size: 12.5, weight: .medium))
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Capsule().fill(.black.opacity(0.45)))
                            } else {
                                RoundedRectangle(cornerRadius: Metrics.tileRadius).fill(theme.tileFill)
                                Text("Choose a photo…").font(.system(size: 12.5, weight: .medium))
                            }
                        }
                        .frame(height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
                            .strokeBorder(settings.wallpaper.hasPrefix("photo") ? theme.accent : .white.opacity(0.3),
                                          style: StrokeStyle(lineWidth: settings.wallpaper.hasPrefix("photo") ? 2 : 1,
                                                             dash: settings.wallpaper.hasPrefix("photo") ? [] : [4, 3])))
                    }
                    .buttonStyle(.plain)
                }
            case .artwork:
                Text("The board takes on the colours of whatever is playing on the PC.")
                    .font(.system(size: 12)).foregroundStyle(theme.textSecondary)
            case .color:
                SwatchPicker(colors: AppSettings.backdropSwatches, selection: $settings.backdropHex, label: "Background color")
            }
        }
        .settingCard()
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self), let id = WallpaperPhoto.save(data) {
                    settings.wallpaper = id
                }
                photo = nil
            }
        }

        SettingCard(title: "Glass", subtitle: "Acrylic lets the wallpaper glow through; Mica is calmer") {
            SettingMenu(title: "Glass", selection: $settings.glass, options: GlassStyle.allCases.map { ($0, $0.title) })
        }
        SettingCard(title: "Accent color", subtitle: "Tabs, sliders, lit keys and rings") {
            SwatchPicker(colors: Array(AppSettings.accentSwatches.prefix(7)), selection: $settings.accentHex, label: "Accent color")
        }
        SettingCard(title: "Corners", subtitle: "How round widgets are") {
            SettingMenu(title: "Corners", selection: $settings.corners, options: CornerStyle.allCases.map { ($0, $0.title) })
        }
        SettingCard(title: "Density", subtitle: "Space between widgets") {
            SettingMenu(title: "Density", selection: $settings.density, options: Density.allCases.map { ($0, $0.title) })
        }
        SettingCard(title: "Lit keys", subtitle: "How a key looks while what it controls is on") {
            SettingMenu(title: "Lit keys", selection: $settings.litStyle, options: AppSettings.LitStyle.allCases.map { ($0, $0.title) })
        }
        SettingToggle(title: "Key details", subtitle: "The second line under a key's name: its shortcut, app or desktop",
                      isOn: $settings.keyDetails)
        SettingToggle(title: "Widget headers", subtitle: "Icon, title and the ⋯ menu on every widget", isOn: $settings.widgetHeaders)
        SettingToggle(title: "Music art as a record", subtitle: "Round, spinning cover for music · square for podcasts",
                      isOn: $settings.recordArt)
    }

    private func wallpaperTile<V: View>(id: String, name: String, @ViewBuilder _ preview: () -> V) -> some View {
        let chosen = settings.wallpaper == id
        return Button { settings.wallpaper = id } label: {
            preview()
                .frame(height: 84)
                .clipShape(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
                    .strokeBorder(chosen ? theme.accent : theme.controlEdge, lineWidth: chosen ? 2 : 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Wallpaper \(name)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

private struct DeckSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingToggle(title: "Show key names", subtitle: "The name under each key's icon", isOn: $settings.keyLabels)
        SettingToggle(title: "Haptic feedback", subtitle: "A light tap when you press a key", isOn: $settings.haptics)
        SettingNote("Keys are kept in deck.json on the PC. To change one, tap Customize on the board, then the key. The PC has to allow editing from its tray menu.")
    }
}

private struct BoardSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingToggle(title: "Switch boards with the app in front",
                      subtitle: "A board set to show for an app (⋯ → Show for Apps…) comes up while that app is in front on the PC",
                      isOn: $settings.autoSwitchBoards)
        SettingNote("Swipe left or right on the board, or tap its name at the top, to move between boards.")
    }
}

/// The keys the PC presses to make a full-screen remote desktop (Omnissa Horizon, Remote
/// Desktop) let go of the keyboard before it switches desktops or apps.
private struct RemoteDesktopSettings: View {
    @Environment(AppModel.self) private var app
    @State private var keys = ""
    @State private var loaded = false

    private var saved: String {
        app.connection.store.box("desktops").decoded(DesktopsState.self)?.releaseKeys ?? ""
    }

    var body: some View {
        SettingCard(title: "Release keys", subtitle: "Pressed first, to take the keyboard back from Horizon or Remote Desktop") {
            HStack(spacing: 8) {
                SettingField(placeholder: "Ctrl+Alt", text: $keys, url: true, onSubmit: save)
                if keys != saved {
                    Button("Save Release Keys", action: save).buttonStyle(PillButtonStyle(kind: .accent))
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            keys = saved
            loaded = true
        }
        SettingNote("A full-screen remote desktop keeps the keyboard, so switching desktops or apps would go to the remote PC. Horizon uses Ctrl+Alt unless your company changed it. Leave empty to turn this off.")
    }

    private func save() {
        app.connection.run("desktops", "configure", ["releaseKeys": .string(keys.trimmingCharacters(in: .whitespaces))])
    }
}

private struct AIServerSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingCard(title: "Address", subtitle: "vLLM on the Spark; port 8000 unless you give one") {
            SettingField(placeholder: "100.64.0.1:8000", text: $settings.sparkAddress, url: true)
        }
        SettingCard(title: "API key", subtitle: "Only if vLLM runs with --api-key. Kept in the Keychain.") {
            SettingField(placeholder: "Optional", text: $settings.sparkAPIKey, secure: true)
        }
        SettingCard(title: "GPU metrics", subtitle: "A DCGM or nvidia_gpu_exporter address, for temperature, load and power") {
            SettingField(placeholder: "Optional, e.g. 100.64.0.1:9400", text: $settings.sparkGPUAddress, url: true)
        }
        SettingNote("For the Spark widget. The iPad reads vLLM's /health, /v1/models and /metrics directly; a Tailscale address works while Tailscale is on.")
    }
}

private struct ClockSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        SettingCard(title: "Time format", subtitle: "For the clock, calendar and timers") {
            SettingMenu(title: "Time format", selection: Binding(
                get: { settings.clock24Hour.map { $0 ? 24 : 12 } ?? 0 },
                set: { settings.clock24Hour = $0 == 0 ? nil : $0 == 24 }),
                options: [(0, "Automatic"), (12, "12-hour"), (24, "24-hour")])
        }
        SettingNote("Which calendars and reminder lists show is set on each widget: ⋯ → Choose Calendars… or Choose Lists….")
    }
}

/// A row of colour circles; the chosen one wears a ring. A colour picked elsewhere selects none.
struct SwatchRow: View {
    let colors: [String]
    @Binding var selection: String
    var label: String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(colors, id: \.self) { hex in
                let chosen = hex.caseInsensitiveCompare(selection) == .orderedSame
                Button { selection = hex } label: {
                    Circle()
                        .fill(Color(hex: hex))
                        .overlay(Circle().strokeBorder(.white.opacity(hex == "#000000" ? 0.25 : 0), lineWidth: 1))
                        .frame(width: 28, height: 28)
                        .padding(4)
                        .overlay(Circle().strokeBorder(.white.opacity(chosen ? 0.9 : 0), lineWidth: 2))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(label) \(hex)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}

/// Renames the PC on this iPad.
struct RenamePCDialog: View {
    let hostId: String
    @Environment(AppModel.self) private var app
    @Environment(AppSettings.self) private var settings
    @Environment(\.theme) private var theme
    @State private var name = ""

    var body: some View {
        DialogSheet(title: "Rename PC",
                    cancel: DialogAction("Cancel") { app.overlays.dismissDialog() },
                    confirm: DialogAction("Save") { save() }) {
            TextBox(placeholder: app.connection.reportedName, text: $name) { save() }
            Text("Only this iPad uses this name. Leave it empty to use the PC's own name.")
                .font(AppFont.caption)
                .foregroundStyle(theme.textSecondary)
        }
        .onAppear { name = settings.pcName(for: hostId) ?? "" }
    }

    private func save() {
        settings.rename(pc: hostId, to: name)
        app.overlays.dismissDialog()
    }
}

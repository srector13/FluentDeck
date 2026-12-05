import SwiftUI
import Observation
import UIKit

/// Preferences the user sets in Settings, kept on the iPad.
@MainActor
@Observable
final class AppSettings {
    /// What the board's glass sits on: a wallpaper (built in, or a photo), the colours of the
    /// cover art that's playing, or one colour.
    enum Backdrop: String, CaseIterable, Identifiable {
        case wallpaper, artwork, color
        var id: String { rawValue }
        var title: String {
            switch self {
            case .wallpaper: return "Wallpaper"
            case .artwork: return "Album art"
            case .color: return "Color"
            }
        }
    }

    /// How a deck key (or a tile, such as the current desktop) looks while it is on.
    enum LitStyle: String, CaseIterable, Identifiable {
        case glow, solid, white
        var id: String { rawValue }
        var title: String {
            switch self {
            case .glow: return "Accent glow"
            case .solid: return "Solid accent"
            case .white: return "White"
            }
        }
    }

    /// Tints offered as swatches: violet first, as DeskBox; then blue, pink, orange, green, teal…
    static let accentSwatches = ["#A855F7", "#3B82F6", "#EC4899", "#F97316", "#22C55E", "#14B8A6",
                                 "#EAB308", "#EF4444", "#6366F1", "#8E8E93"]
    /// Backdrop swatches: deep tones that keep white text readable.
    static let backdropSwatches = ["#000000", "#1C1C1E", "#0B1A33", "#1B1036", "#2A0F1F", "#0E2A1F", "#2B1D0E", "#132A2E"]

    var backdrop: Backdrop { didSet { save("backdrop", backdrop.rawValue) } }
    var backdropHex: String { didSet { save("backdropColor", backdropHex) } }
    var accentHex: String { didSet { save("accent", accentHex) } }
    /// Show each deck key's name under its symbol.
    var keyLabels: Bool { didSet { save("keyLabels", keyLabels) } }
    var litStyle: LitStyle { didSet { save("litStyle", litStyle.rawValue) } }
    /// A built-in wallpaper's id (Wallpapers.all), or "photo" for the one chosen from the library.
    var wallpaper: String { didSet { save("wallpaper", wallpaper) } }
    var glass: GlassStyle { didSet { save("glass", glass.rawValue) } }
    var corners: CornerStyle { didSet { save("corners", corners.rawValue) } }
    var density: Density { didSet { save("density", density.rawValue) } }
    /// The icon, title and ⋯ strip at the top of every widget.
    var widgetHeaders: Bool { didSet { save("widgetHeaders", widgetHeaders) } }
    /// The second line under a key's name: its shortcut, app or state.
    var keyDetails: Bool { didSet { save("keyDetails", keyDetails) } }
    /// Music's cover art as a spinning record (podcasts keep their square art).
    var recordArt: Bool { didSet { save("recordArt", recordArt) } }
    /// Bring up a board when one of its apps comes to the front on the PC.
    var autoSwitchBoards: Bool { didSet { save("autoSwitchBoards", autoSwitchBoards) } }
    /// A tap of feedback when a key is pressed.
    var haptics: Bool { didSet { save("haptics", haptics) } }
    /// nil follows the iPad's region; true and false force 24- or 12-hour time.
    var clock24Hour: Bool? { didSet { save("clock24Hour", clock24Hour) } }
    /// The AI server (vLLM), e.g. "100.64.1.2:8000", and an optional GPU metrics exporter.
    var sparkAddress: String { didSet { save("sparkAddress", sparkAddress) } }
    var sparkGPUAddress: String { didSet { save("sparkGPUAddress", sparkGPUAddress) } }
    /// vLLM's --api-key, if it was started with one. Kept in the Keychain.
    var sparkAPIKey: String {
        get { access(keyPath: \.sparkAPIKey); return Keychain.token(for: Self.sparkKeyID) ?? "" }
        set {
            withMutation(keyPath: \.sparkAPIKey) {
                if newValue.isEmpty { Keychain.deleteToken(for: Self.sparkKeyID) } else { Keychain.setToken(newValue, for: Self.sparkKeyID) }
            }
        }
    }
    private static let sparkKeyID = "spark-api-key"

    /// The names given to PCs on this iPad, by host id.
    private(set) var pcNames: [String: String] { didSet { save("pcNames", pcNames) } }

    private static let prefix = "fluentdeck.settings."

    init() {
        let d = UserDefaults.standard
        func value<T>(_ key: String) -> T? { d.object(forKey: Self.prefix + key) as? T }
        backdrop = Backdrop(rawValue: value("backdrop") ?? "") ?? .wallpaper
        backdropHex = value("backdropColor") ?? "#0B1A33"
        accentHex = value("accent") ?? "#A855F7"
        keyLabels = value("keyLabels") ?? true
        haptics = value("haptics") ?? true
        litStyle = LitStyle(rawValue: value("litStyle") ?? "") ?? .glow
        wallpaper = value("wallpaper") ?? "bloom"
        glass = GlassStyle(rawValue: value("glass") ?? "") ?? .acrylic
        corners = CornerStyle(rawValue: value("corners") ?? "") ?? .standard
        density = Density(rawValue: value("density") ?? "") ?? .standard
        widgetHeaders = value("widgetHeaders") ?? true
        keyDetails = value("keyDetails") ?? true
        recordArt = value("recordArt") ?? true
        autoSwitchBoards = value("autoSwitchBoards") ?? true
        clock24Hour = value("clock24Hour")
        pcNames = value("pcNames") ?? [:]
        sparkAddress = value("sparkAddress") ?? ""
        sparkGPUAddress = value("sparkGPUAddress") ?? ""
    }

    private func save(_ key: String, _ value: Any?) {
        if let value { UserDefaults.standard.set(value, forKey: Self.prefix + key) }
        else { UserDefaults.standard.removeObject(forKey: Self.prefix + key) }
    }

    var theme: Theme { Theme(accentHex: accentHex, glass: glass, corners: corners, density: density) }

    /// How something lit looks: its fill, its edge, and the colour of what's drawn on it.
    func lit(_ theme: Theme) -> (fill: Color, edge: Color, ink: Color) {
        switch litStyle {
        case .glow: return (theme.litFill, theme.litEdge, theme.textPrimary)
        case .solid: return (theme.accent, theme.accent, theme.textOnAccent)
        case .white: return (.white, .white, .black)
        }
    }

    var uses24Hour: Bool {
        clock24Hour ?? !(DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
    }

    // MARK: PC names

    func pcName(for hostId: String?) -> String? {
        hostId.flatMap { pcNames[$0] }
    }

    /// Call the PC something else on this iPad. An empty name goes back to the PC's own.
    func rename(pc hostId: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pcNames[hostId] = trimmed.isEmpty ? nil : trimmed
    }
}

extension Color {
    /// "#RRGGBB" for a colour picked in a ColorPicker.
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}

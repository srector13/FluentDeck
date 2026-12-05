import SwiftUI

// The DeskBox look, on the iPad: dark acrylic glass over a vivid wallpaper, tight corners with a
// faint light edge, a header strip on every widget, small dense type, and Windows 11-style tabs,
// sliders and toggles in the accent colour. Sheets and gestures stay the iPad's own.

enum Metrics {
    static let controlRadius: CGFloat = 6      // buttons, fields, tabs
    static let tileRadius: CGFloat = 8         // deck keys, tiles, list rows
    static let artRadius: CGFloat = 12         // cover art
    static let panelRadius: CGFloat = 10       // a widget's glass (Settings can change it: Theme.panelRadius)
    static let cardPadding: CGFloat = 16       // inside a widget
    static let gutter: CGFloat = 12            // between widgets (Theme.gutter follows Density)
    static let margin: CGFloat = 20            // screen edge
    static let headerHeight: CGFloat = 40      // a widget's header strip
    static let touchTarget: CGFloat = 44
}

/// The type ramp, in SF: small and dense, light for big numerals as on Windows.
enum AppFont {
    static let caption = Font.system(size: 12)
    static let body = Font.system(size: 14)
    static let bodyStrong = Font.system(size: 14, weight: .semibold)
    static let bodyLarge = Font.system(size: 17)
    static let subtitle = Font.system(size: 19, weight: .semibold)
    static let title = Font.system(size: 26, weight: .semibold)
    static let titleLarge = Font.system(size: 42, weight: .light)
    static let display = Font.system(size: 64, weight: .light)
}

/// How see-through the widgets' glass is.
enum GlassStyle: String, CaseIterable, Identifiable {
    /// Strongly blurred and tinted: the wallpaper glows through.
    case acrylic
    /// Nearly opaque, only faintly tinted by the wallpaper.
    case mica
    var id: String { rawValue }
    var title: String { self == .acrylic ? "Acrylic" : "Mica" }
}

/// How round widgets and keys are.
enum CornerStyle: String, CaseIterable, Identifiable {
    case square, standard, rounded
    var id: String { rawValue }
    var title: String {
        switch self {
        case .square: return "Square (6 px)"
        case .standard: return "Standard (10 px)"
        case .rounded: return "Rounded (18 px)"
        }
    }
    var radius: CGFloat { self == .square ? 6 : self == .standard ? 10 : 18 }
}

/// Spacing between and inside widgets.
enum Density: String, CaseIterable, Identifiable {
    case compact, standard, roomy
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var gutter: CGFloat { self == .compact ? 8 : self == .standard ? 12 : 16 }
}

struct Theme: Equatable {
    /// The tint, chosen in Settings; blue unless changed.
    var accent: Color
    /// Black on a light tint (yellow, mint), white on the rest.
    var textOnAccent: Color
    var glass: GlassStyle
    var panelRadius: CGFloat
    var gutter: CGFloat
    /// The board sits on a photo, whose detail the glass has to blur away. Built-in wallpapers,
    /// the artwork backdrop and plain colours are already soft, so the glass only tints them and
    /// their colour comes through, as it does in DeskBox.
    var blursBackdrop: Bool

    init(accentHex: String = "#3B82F6", glass: GlassStyle = .acrylic, corners: CornerStyle = .standard,
         density: Density = .standard, blursBackdrop: Bool = false) {
        self.blursBackdrop = blursBackdrop
        accent = Color(hex: accentHex)
        textOnAccent = Self.luminance(accentHex) > 0.6 ? .black : .white
        self.glass = glass
        panelRadius = corners.radius
        gutter = density.gutter
    }

    static let `default` = Theme()

    private static func white(_ a: Double) -> Color { Color(white: 1, opacity: a) }

    /// Relative luminance of "#RRGGBB", 0…1.
    static func luminance(_ hex: String) -> Double {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        func linear(_ c: UInt64) -> Double {
            let x = Double(c & 0xFF) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(v >> 16) + 0.7152 * linear(v >> 8) + 0.0722 * linear(v)
    }

    /// The glass's tint over the blur.
    var glassTint: Color {
        Color(red: 22 / 255, green: 23 / 255, blue: 26 / 255).opacity(glass == .mica ? 0.88 : blursBackdrop ? 0.5 : 0.56)
    }
    /// A widget's faint light edge.
    var glassEdge: Color { Self.white(0.09) }
    /// A key or tile that is lit: the accent, glowing.
    var litFill: Color { accent.opacity(0.32) }
    var litEdge: Color { accent.opacity(0.65) }

    var accentPressed: Color { accent.opacity(0.75) }

    // Labels
    var textPrimary: Color { .white }
    var textSecondary: Color { Self.white(0.62) }
    var textTertiary: Color { Self.white(0.42) }
    var textDisabled: Color { Self.white(0.25) }

    // Fills
    var controlFill: Color { Self.white(0.08) }
    var controlFillSecondary: Color { Self.white(0.13) }
    var controlFillTertiary: Color { Self.white(0.05) }
    /// The hairline edge of buttons, fields and tiles.
    var controlEdge: Color { Self.white(0.08) }
    /// An opaque chip: badges that sit on top of other content.
    var controlSolidFill: Color { Color(hex: "#3A3B3F") }
    /// A deck key or tile that is off.
    var tileFill: Color { Self.white(0.05) }
    /// The rail of a slider or progress bar.
    var trackFill: Color { Self.white(0.18) }
    var divider: Color { Self.white(0.07) }

    // Surfaces
    /// An opaque grouped cell (iOS secondarySystemBackground), for screens without a backdrop.
    var cardFill: Color { Color(hex: "#2A2B2E") }
    var smoke: Color { Color(white: 0, opacity: 0.45) }

    // Status
    var success: Color { Color(hex: "#22C55E") }
    var caution: Color { Color(hex: "#F59E0B") }
    var critical: Color { Color(hex: "#EF4444") }
    /// Music's progress bar, as in DeskBox's player.
    var playback: Color { Color(hex: "#EF4444") }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.default
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension Color {
    /// "#RRGGBB" or "#AARRGGBB".
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let a, r, g, b: Double
        if s.count == 8 {
            a = Double((v >> 24) & 0xFF) / 255; r = Double((v >> 16) & 0xFF) / 255
            g = Double((v >> 8) & 0xFF) / 255; b = Double(v & 0xFF) / 255
        } else {
            a = 1; r = Double((v >> 16) & 0xFF) / 255; g = Double((v >> 8) & 0xFF) / 255; b = Double(v & 0xFF) / 255
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

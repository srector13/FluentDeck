import SwiftUI
import UIKit

// MARK: - Buttons

/// Windows 11 buttons: a filled accent for the main action, a faint glass fill with a hairline edge
/// for the rest, and a bare one for icons in a row.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case standard, accent, subtle }
    var kind: Kind = .standard
    var compact = false
    var fill = false

    func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(configuration: configuration, kind: kind, compact: compact, fill: fill)
    }
}

private struct PillButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: PillButtonStyle.Kind
    let compact: Bool
    let fill: Bool
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        configuration.label
            .font(kind == .accent ? AppFont.bodyStrong : AppFont.body)
            .lineLimit(1)
            .foregroundStyle(kind == .accent ? theme.textOnAccent : theme.textPrimary)
            .padding(.horizontal, compact ? 8 : 16)
            .frame(minWidth: compact ? 34 : 44, maxWidth: fill ? .infinity : nil, minHeight: compact ? 34 : 38)
            .background(shape.fill(background(pressed)))
            .overlay(shape.strokeBorder(kind == .standard ? theme.controlEdge : .clear, lineWidth: 1))
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.easeOut(duration: 0.1), value: pressed)
    }

    private func background(_ pressed: Bool) -> Color {
        switch kind {
        case .accent: return pressed ? theme.accentPressed : theme.accent
        case .standard: return pressed ? theme.controlFillSecondary : theme.controlFill
        case .subtle: return pressed ? theme.controlFill : .clear
        }
    }
}

/// A top-bar control: looks like a subtle compact pill button and acts when the finger lifts
/// inside it. SwiftUI's Button cancelled some taps on the top bar's middle icons (UI tests on
/// iPadOS 26 showed its gesture reaching the cancelled state with nothing over it), so the bar's
/// controls use a plain gesture of their own instead.
struct BarControl<Label: View>: View {
    let accessibilityLabel: String
    var selected = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @Environment(\.theme) private var theme
    @GestureState private var pressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        label()
            .font(AppFont.body)
            .lineLimit(1)
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 8)
            .frame(minWidth: 34, minHeight: 34)
            .background(shape.fill(pressed ? theme.controlFill : .clear))
            .contentShape(shape)
            .animation(.easeOut(duration: 0.1), value: pressed)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .updating($pressed) { _, state, _ in state = true }
                    .onEnded { drag in
                        // A lift near where it went down is a tap; a slide away cancels.
                        if abs(drag.translation.width) < 24 && abs(drag.translation.height) < 24 { action() }
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { action() }
    }
}

/// Icon-only button with a 44 pt touch target.
struct IconButton: View {
    let symbol: String
    var size: CGFloat = 16
    var tint: Color?
    var label: String = ""
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(tint ?? theme.textPrimary)
                .frame(width: Metrics.touchTarget - 8, height: Metrics.touchTarget - 8)
        }
        .buttonStyle(PillButtonStyle(kind: .subtle, compact: true))
        .accessibilityLabel(label.isEmpty ? symbol : label)
    }
}

/// A key-like tile: faint glass with a hairline edge, or the accent glowing while it is on.
struct TileButtonStyle: ButtonStyle {
    var on = false
    var radius: CGFloat = Metrics.tileRadius

    func makeBody(configuration: Configuration) -> some View {
        TileBody(configuration: configuration, on: on, radius: radius)
    }

    private struct TileBody: View {
        let configuration: ButtonStyleConfiguration
        let on: Bool
        let radius: CGFloat
        @Environment(\.theme) private var theme
        @Environment(AppSettings.self) private var settings

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            let lit = settings.lit(theme)
            configuration.label
                .foregroundStyle(on ? lit.ink : theme.textPrimary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(shape.fill(on ? lit.fill : (configuration.isPressed ? theme.controlFillSecondary : theme.tileFill)))
                .overlay(shape.strokeBorder(on ? lit.edge : theme.controlEdge, lineWidth: 1))
                .contentShape(shape)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.snappy(duration: 0.12), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.2), value: on)
        }
    }
}

// MARK: - Module

/// The glass a widget sits on: blurred, tinted acrylic (or near-opaque mica) with a faint light
/// edge, in the spirit of Windows 11's materials.
struct ModuleSurface: View {
    var radius: CGFloat?
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? theme.panelRadius, style: .continuous)
        ZStack {
            if theme.glass == .mica {
                shape.fill(.thinMaterial)
            } else if theme.blursBackdrop {
                shape.fill(.ultraThinMaterial)
            }
            shape.fill(theme.glassTint)
            shape.strokeBorder(theme.glassEdge, lineWidth: 1)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
    }
}

/// The coloured square that marks a widget, as on DeskBox's widget headers.
struct WidgetGlyph: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 18

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.56, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(tint))
            .accessibilityHidden(true)
    }
}

// MARK: - Tabs

/// Windows 11 pivot tabs: a row of labels in a faint well, the chosen one raised with a short
/// accent bar beneath it.
struct PivotTabs<ID: Hashable>: View {
    struct Item: Identifiable { var id: ID; var title: String }
    let items: [Item]
    @Binding var selection: ID
    var compact = false
    var fill = false
    @Environment(\.theme) private var theme
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let on = item.id == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = item.id }
                } label: {
                    Text(item.title)
                        .font(.system(size: compact ? 12 : 13, weight: on ? .semibold : .medium))
                        .foregroundStyle(on ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, compact ? 10 : 14)
                        .frame(maxWidth: fill ? .infinity : nil, minHeight: compact ? 26 : 32)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
                                    .fill(theme.controlFillSecondary)
                                    .overlay(alignment: .bottom) {
                                        Capsule().fill(theme.accent).frame(width: 14, height: 3).padding(.bottom, 2)
                                    }
                                    .matchedGeometryEffect(id: "pivot", in: pill)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(compact ? 2 : 3)
        .background(RoundedRectangle(cornerRadius: Metrics.controlRadius + 2, style: .continuous).fill(theme.controlFillTertiary))
        .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius + 2, style: .continuous).strokeBorder(theme.controlEdge, lineWidth: 1))
    }
}

// MARK: - Toggle

/// The Windows 11 switch: a pill track, accent when on, with a white knob.
struct FluentToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        FluentToggleBody(configuration: configuration)
    }

    private struct FluentToggleBody: View {
        let configuration: ToggleStyleConfiguration
        @Environment(\.theme) private var theme

        var body: some View {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 0)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? theme.accent : Color.clear)
                    Capsule().strokeBorder(configuration.isOn ? Color.clear : theme.textSecondary, lineWidth: 1)
                    Circle().fill(configuration.isOn ? Color.white : theme.textSecondary)
                        .frame(width: configuration.isOn ? 14 : 12, height: configuration.isOn ? 14 : 12)
                        .padding(.horizontal, 4)
                }
                .frame(width: 42, height: 22)
                .animation(.snappy(duration: 0.18), value: configuration.isOn)
            }
            .contentShape(Rectangle())
            .onTapGesture { configuration.isOn.toggle() }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(configuration.isOn ? "On" : "Off")
        }
    }
}

extension View {
    /// Put content on a module surface, padded as a widget is.
    func module() -> some View {
        padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ModuleSurface() }
    }
}

// MARK: - Grouped cell

/// An opaque rounded cell, as in an iOS grouped list.
struct PlatterModifier: ViewModifier {
    var padding: CGFloat = Metrics.cardPadding
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous).fill(theme.controlFillTertiary))
    }
}

extension View {
    func platter(padding: CGFloat = Metrics.cardPadding) -> some View { modifier(PlatterModifier(padding: padding)) }
}

// MARK: - Progress

/// A determinate level: a soft rail with a tinted fill.
struct LevelBar: View {
    var value: Double
    var tint: Color?
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.trackFill)
                Capsule().fill(tint ?? theme.accent).frame(width: max(4, g.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 4)
        .animation(.easeOut(duration: 0.3), value: value)
    }
}

/// The system activity indicator.
struct Spinner: View {
    var size: CGFloat = 20

    var body: some View {
        ProgressView()
            .controlSize(size < 18 ? .small : .regular)
            .frame(width: size, height: size)
    }
}

/// A ring gauge for stats (CPU etc.), in the manner of the activity rings.
struct RingGauge: View {
    var value: Double
    var label: String
    var lineWidth: CGFloat = 8
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            Circle().stroke(theme.trackFill, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(value, 0), 1))
                .stroke(theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: value)
            VStack(spacing: 0) {
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(label).font(AppFont.caption).foregroundStyle(theme.textSecondary)
            }
            .foregroundStyle(theme.textPrimary)
        }
        .padding(lineWidth / 2)
    }
}

// MARK: - Banner and status dot

/// An inline notice: an icon in the severity's color, a title, and optionally a message.
struct Banner: View {
    enum Severity { case informational, success, warning, error }
    var severity: Severity = .informational
    var title: String
    var message: String? = nil
    var busy = false
    var onClose: (() -> Void)? = nil
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if busy {
                Spinner(size: 16).padding(.top, 2)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 17))
                    .foregroundStyle(tint)
                    .padding(.top, 1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppFont.bodyStrong)
                if let message { Text(message).font(AppFont.caption).foregroundStyle(theme.textSecondary) }
            }
            .foregroundStyle(theme.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onClose { IconButton(symbol: "xmark", size: 13, tint: theme.textSecondary, label: "Close", action: onClose).padding(-8) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous).fill(.regularMaterial))
        .background(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous).fill(tint.opacity(0.18)))
    }

    private var symbol: String {
        switch severity {
        case .informational: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch severity {
        case .informational: return theme.accent
        case .success: return theme.success
        case .warning: return theme.caution
        case .error: return theme.critical
        }
    }
}

struct StatusDot: View {
    var color: Color
    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
    }
}

// MARK: - Text field

/// A filled, rounded text field, like the ones in iOS search bars and forms.
struct TextBox: View {
    var placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil
    var large = false
    var onSubmit: () -> Void = {}
    @Environment(\.theme) private var theme

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .textContentType(contentType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(large ? AppFont.title : AppFont.body)
            .multilineTextAlignment(large ? .center : .leading)
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: large ? 60 : 38)
            .background(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).fill(theme.controlFill))
            .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).strokeBorder(theme.controlEdge, lineWidth: 1))
            .overlay(alignment: .bottom) {
                Rectangle().fill(theme.accent).frame(height: 2).padding(.horizontal, 3)
            }
            .onSubmit(onSubmit)
    }
}

// MARK: - Section header & empty state

struct SectionHeader: View {
    var title: String
    @Environment(\.theme) private var theme
    var body: some View {
        Text(title)
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(theme.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
    }
}

struct PanelEmptyState: View {
    var symbol: String
    var text: String
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 24, weight: .light))
            Text(text).font(AppFont.body).multilineTextAlignment(.center)
        }
        .foregroundStyle(theme.textTertiary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

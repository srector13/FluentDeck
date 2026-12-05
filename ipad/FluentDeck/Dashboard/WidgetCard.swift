import SwiftUI

/// A widget on the board: a header strip (its mark, title, details, ⋯) over its content, on
/// acrylic glass. While customizing, widgets get a dashed outline, a remove badge, a resize
/// corner and an options menu.
struct WidgetCard: View {
    let tile: TileInstance
    let spec: PanelSpec
    let ctx: PanelContext
    var editing = false
    /// In the "Add widgets" picker: shown as it will look on the board, without the board's extras.
    var preview = false
    var onResize: (TileSize) -> Void = { _ in }
    var onRemove: () -> Void = {}

    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings

    private var available: Bool {
        guard let topic = spec.requires else { return true }
        return ctx.connection.hostProvides(topic)
    }

    private var hasDrawer: Bool {
        spec.drawer != nil && available && !preview && (spec.drawerSizes?.contains(tile.size) ?? true)
    }

    private var bare: Bool { spec.bare && available }
    private var headed: Bool { settings.widgetHeaders && !bare }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous)
        VStack(spacing: 0) {
            if headed {
                header
                Rectangle().fill(theme.divider).frame(height: 1)
            }
            Group {
                if available {
                    spec.view(ctx)
                } else {
                    PanelEmptyState(symbol: "exclamationmark.triangle", text: "This PC doesn’t provide “\(spec.requires ?? "")”")
                }
            }
            .padding(.horizontal, bare ? 0 : 14)
            .padding(.top, bare ? 0 : 12)
            .padding(.bottom, bare ? 0 : (hasDrawer && !headed ? 2 : 12))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(!editing || spec.editsInPlace)
            if hasDrawer && !headed, let drawer = spec.drawer {
                DrawerHandle(title: spec.title) { openDrawer(drawer) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            if !bare {
                ZStack {
                    ModuleSurface()
                    if let background = spec.background, available { background(ctx).clipShape(shape) }
                }
            }
        }
        .contentShape(shape)
        .overlay {
            if editing {
                shape.strokeBorder(Color.white.opacity(0.42), style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) {
            if editing {
                Button(action: onRemove) {
                    Image(systemName: "minus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(theme.critical))
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: -14, y: -14)
                .accessibilityLabel("Remove \(spec.title)")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if editing && spec.sizes.count > 1 {
                ActionMenu(items: { [ActionItem.header("Size")] + spec.sizes.map { size in
                    ActionItem.action(size.title, checked: size == tile.size) { onResize(size) }
                } }) {
                    ResizeCorner()
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget, alignment: .bottomTrailing)
                        .padding(6)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Resize \(spec.title)")
            }
        }
        .overlay(alignment: .topTrailing) {
            // Without a header, the options button floats over the corner while customizing.
            if editing && !headed {
                optionsButton.offset(x: 6, y: -6)
            }
        }
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 9) {
            WidgetGlyph(symbol: spec.symbol, tint: spec.tint)
            Text(spec.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)
            if available, let subtitle = spec.subtitle?(ctx), !subtitle.isEmpty {
                Text("· \(subtitle)")
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if available, !preview, let accessory = spec.accessory {
                accessory(ctx).allowsHitTesting(!editing)
            }
            if hasDrawer, let drawer = spec.drawer, !editing {
                Button { openDrawer(drawer) } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(DragGesture(minimumDistance: 8).onEnded { drag in
                    if drag.translation.height < -12 { openDrawer(drawer) }
                })
                .accessibilityLabel("More \(spec.title) controls")
            }
            if editing || !(available ? spec.menu(ctx) : []).isEmpty {
                optionsButton
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: Metrics.headerHeight)
    }

    private var optionsButton: some View {
        ActionMenu(items: { editing ? menuItems() : spec.menu(ctx) }) {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 30, height: 30)
                .background(Circle().fill(editing && !headed ? theme.controlSolidFill : Color.clear))
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(editing ? "Options for \(spec.title)" : "\(spec.title) options")
    }

    private func openDrawer(_ drawer: @escaping @MainActor (PanelContext) -> AnyView) {
        ctx.overlays.openDrawer(title: spec.title, symbol: spec.symbol, tint: spec.tint) { drawer(ctx) }
    }

    /// The corner a widget is resized from while customizing.
    private struct ResizeCorner: View {
        @Environment(\.theme) private var theme
        var body: some View {
            Path { p in
                p.move(to: CGPoint(x: 14, y: 0))
                p.addLine(to: CGPoint(x: 14, y: 9))
                p.addQuadCurve(to: CGPoint(x: 9, y: 14), control: CGPoint(x: 14, y: 14))
                p.addLine(to: CGPoint(x: 0, y: 14))
            }
            .stroke(theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .frame(width: 14, height: 14)
            .accessibilityHidden(true)
        }
    }

    /// The grabber at the foot of a compact module. Tap it or flick it up for the widget's drawer.
    private struct DrawerHandle: View {
        let title: String
        let open: () -> Void
        @Environment(\.theme) private var theme

        var body: some View {
            Button(action: open) {
                Capsule()
                    .fill(theme.textTertiary)
                    .frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity)
                    .frame(height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                DragGesture(minimumDistance: 8).onEnded { drag in
                    if drag.translation.height < -12 { open() }
                }
            )
            .accessibilityLabel("More \(title) controls")
        }
    }

    private func menuItems() -> [ActionItem] {
        var items: [ActionItem] = [.header(spec.title)]
        if spec.sizes.count > 1 {
            items += spec.sizes.map { size in
                ActionItem.action(size.title, checked: size == tile.size) { onResize(size) }
            }
        }
        let extra = spec.menu(ctx)
        if !extra.isEmpty {
            items.append(.separator)
            items += extra
        }
        items.append(.separator)
        items.append(.action("Remove widget", symbol: "minus.circle", destructive: true) { onRemove() })
        return items
    }
}

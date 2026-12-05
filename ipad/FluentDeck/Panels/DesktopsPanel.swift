import SwiftUI

/// Windows' virtual desktops: a tile for each, the one showing lit. Tap one to go there, even
/// from a full-screen remote desktop.
struct DesktopsPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "desktops",
        title: "Desktops",
        summary: "Your PC's virtual desktops by name, with the one on screen lit. Tap one to switch to it — handy when a full-screen remote desktop lives on its own desktop.",
        symbol: "rectangle.split.3x1",
        requires: "desktops",
        sizes: [.small, .medium, .banner],
        defaultSize: .medium,
        view: { AnyView(DesktopsPanel(ctx: $0)) })

    @Environment(\.theme) private var theme

    private static let gap: CGFloat = 10

    var body: some View {
        if let state = ctx.state("desktops", as: DesktopsState.self), !state.desktops.isEmpty {
            GeometryReader { g in
                let rows = Self.rows(count: state.desktops.count, in: g.size)
                let columns = Int((Double(state.desktops.count) / Double(rows)).rounded(.up))
                let tileHeight = (g.size.height - CGFloat(rows - 1) * Self.gap) / CGFloat(rows)
                VStack(spacing: Self.gap) {
                    ForEach(0..<rows, id: \.self) { row in
                        // Blanks keep the last row's tiles the same width as the rest.
                        let missing = max(0, columns - min(columns, state.desktops.count - row * columns))
                        HStack(spacing: Self.gap) {
                            ForEach(state.desktops.dropFirst(row * columns).prefix(columns)) { desktop in
                                tile(desktop, current: desktop.index == state.current, stacked: tileHeight >= 56)
                            }
                            ForEach(0..<missing, id: \.self) { _ in
                                Color.clear.frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
            }
        } else {
            PanelEmptyState(symbol: "rectangle.split.3x1", text: "Desktops unavailable")
        }
    }

    /// How many rows lay the tiles out closest to a comfortable key shape (half as wide again as
    /// tall).
    private static func rows(count: Int, in size: CGSize) -> Int {
        guard count > 1, size.width > 0, size.height > 0 else { return 1 }
        var best = 1
        var bestScore = Double.infinity
        for rows in 1...count {
            let columns = Int((Double(count) / Double(rows)).rounded(.up))
            let w = (size.width - CGFloat(columns - 1) * gap) / CGFloat(columns)
            let h = (size.height - CGFloat(rows - 1) * gap) / CGFloat(rows)
            guard w > 0, h > 0 else { continue }
            let score = abs(log(Double(w / h) / 1.5))
            if score < bestScore {
                best = rows
                bestScore = score
            }
        }
        return best
    }

    /// A key-like tile: the desktop's number in a small badge over its name (side by side when
    /// the tiles are shallow).
    private func tile(_ desktop: DesktopsState.Desktop, current: Bool, stacked: Bool) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 7)) : AnyLayout(HStackLayout(spacing: 8))
        return Button {
            ctx.run("desktops", "switch", ["index": .number(Double(desktop.index))])
        } label: {
            layout {
                Text("\(desktop.index)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .frame(minWidth: 18, minHeight: 18)
                    .padding(.horizontal, 2)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(current ? 0.18 : 0.08)))
                    .opacity(current ? 0.9 : 0.7)
                Text(desktop.name)
                    .font(.system(size: 14, weight: current ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 10)
        }
        .buttonStyle(TileButtonStyle(on: current))
        .accessibilityLabel("Switch to \(desktop.name)")
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

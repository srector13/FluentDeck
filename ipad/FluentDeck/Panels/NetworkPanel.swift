import SwiftUI

/// The PC's network speed, down and up, with the last minute drawn as a sparkline, and (in the
/// large sizes) how full its disks are.
struct NetworkPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "network",
        title: "Network",
        summary: "Download and upload speed of the PC's main connection, with the last minute as a graph, and free space on its disks.",
        symbol: "network",
        requires: "network",
        sizes: [.small, .medium, .large, .wide],
        defaultSize: .medium,
        view: { AnyView(NetworkPanel(ctx: $0)) },
        subtitle: { ctx in
            // "Ethernet · 192.168.1.20"
            guard let n = ctx.state("network", as: NetworkState.self) else { return nil }
            let parts = [n.adapter, n.address].compactMap { $0 }.filter { !$0.isEmpty }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        })

    /// Download in light blue, upload in green, as in the mockup.
    static let downTint = Color(hex: "#60A5FA")
    static let upTint = Color(hex: "#4ADE80")

    @Environment(\.theme) private var theme

    var body: some View {
        if let n = ctx.state("network", as: NetworkState.self) {
            switch ctx.size {
            case .small: small(n)
            case .large, .tall: large(n)
            case .wide, .huge: wide(n)
            default: medium(n)
            }
        } else {
            PanelEmptyState(symbol: "network", text: "Network info unavailable")
        }
    }

    /// Both speeds, with the graph under them.
    private func small(_ n: NetworkState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Rate(down: true, value: n.downBps, size: 22)
                Rate(down: false, value: n.upBps, size: 22)
            }
            Sparkline(down: n.downHistory, up: n.upHistory)
                .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The speeds stacked on the left, the graph filling the rest.
    private func medium(_ n: NetworkState) -> some View {
        HStack(spacing: 18) {
            rates(n)
            Sparkline(down: n.downHistory, up: n.upHistory)
                .frame(maxHeight: .infinity)
        }
    }

    /// The medium layout, with the PC's disks underneath.
    private func large(_ n: NetworkState) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            medium(n)
            if !n.disks.isEmpty {
                VStack(spacing: 12) {
                    ForEach(n.disks.prefix(3)) { disk in DiskBar(disk: disk) }
                }
                .padding(.top, 12)
                .overlay(alignment: .top) { Rectangle().fill(theme.divider).frame(height: 1) }
            }
        }
    }

    /// Speeds and disks on the left, a wide graph on the right.
    private func wide(_ n: NetworkState) -> some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 16) {
                rates(n)
                Spacer(minLength: 0)
                VStack(spacing: 12) {
                    ForEach(n.disks.prefix(3)) { disk in DiskBar(disk: disk) }
                }
            }
            .frame(width: 250)
            Sparkline(down: n.downHistory, up: n.upHistory)
                .frame(maxHeight: .infinity)
        }
    }

    private func rates(_ n: NetworkState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Rate(down: true, value: n.downBps, size: 30)
            Rate(down: false, value: n.upBps, size: 30)
        }
        .fixedSize()
    }

    /// "12.4 Mb/s", the way connection speeds are quoted (bits, not bytes).
    static func format(_ bytesPerSecond: Double) -> (value: String, unit: String) {
        let bits = bytesPerSecond * 8
        switch bits {
        case ..<1_000: return (String(format: "%.0f", bits), "b/s")
        case ..<1_000_000: return (String(format: bits < 100_000 ? "%.1f" : "%.0f", bits / 1_000), "Kb/s")
        case ..<1_000_000_000: return (String(format: bits < 100_000_000 ? "%.1f" : "%.0f", bits / 1_000_000), "Mb/s")
        default: return (String(format: "%.2f", bits / 1_000_000_000), "Gb/s")
        }
    }
}

private struct Rate: View {
    let down: Bool
    let value: Double
    var size: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        let f = NetworkPanel.format(value)
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(down ? "↓" : "↑")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(down ? NetworkPanel.downTint : NetworkPanel.upTint)
            Text(f.value)
                .font(.system(size: size, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
                .contentTransition(.numericText())
            Text(f.unit)
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .animation(.easeOut(duration: 0.3), value: f.value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(down ? "Download" : "Upload") \(f.value) \(f.unit)")
    }
}

/// A disk's name, free space and how full it is.
private struct DiskBar: View {
    let disk: NetworkState.Disk
    @Environment(\.theme) private var theme

    var body: some View {
        let used = disk.totalGb > 0 ? 1 - disk.freeGb / disk.totalGb : 0
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Disk \(disk.name)").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.textPrimary)
                Spacer()
                Text(String(format: "%.0f GB free of %.0f", disk.freeGb, disk.totalGb))
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                    .monospacedDigit()
            }
            .lineLimit(1)
            LevelBar(value: used, tint: used > 0.9 ? theme.critical : .white)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Download (filled) and upload (line) over the last minute, scaled together.
private struct Sparkline: View {
    let down: [Double]
    let up: [Double]

    var body: some View {
        GeometryReader { g in
            let peak = max(1, (down + up).max() ?? 1)
            let downTint = NetworkPanel.downTint
            let upTint = NetworkPanel.upTint
            ZStack {
                area(down, peak: peak, in: g.size)
                    .fill(LinearGradient(colors: [downTint.opacity(0.32), downTint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                line(down, peak: peak, in: g.size).stroke(downTint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                line(up, peak: peak, in: g.size).stroke(upTint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(minHeight: 40)
        .accessibilityHidden(true)
    }

    private func points(_ values: [Double], peak: Double, in size: CGSize) -> [CGPoint] {
        let samples = values.isEmpty ? [0] : values
        let step = size.width / CGFloat(max(59, samples.count - 1))
        let start = size.width - step * CGFloat(samples.count - 1)
        return samples.enumerated().map { i, v in
            CGPoint(x: start + CGFloat(i) * step, y: size.height - 2 - CGFloat(v / peak) * (size.height - 4))
        }
    }

    private func line(_ values: [Double], peak: Double, in size: CGSize) -> Path {
        Path { p in p.addLines(points(values, peak: peak, in: size)) }
    }

    private func area(_ values: [Double], peak: Double, in size: CGSize) -> Path {
        Path { p in
            let pts = points(values, peak: peak, in: size)
            guard let first = pts.first, let last = pts.last else { return }
            p.move(to: CGPoint(x: first.x, y: size.height))
            for point in pts { p.addLine(to: point) } // addLines would start a new subpath
            p.addLine(to: CGPoint(x: last.x, y: size.height))
            p.closeSubpath()
        }
    }
}

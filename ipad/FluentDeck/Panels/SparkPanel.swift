import SwiftUI

/// How the AI server on the network is doing: up or down, the model it serves, how fast it's
/// generating, what's queued, how full its cache is, and (with a GPU exporter) the GPU itself.
struct SparkPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "spark",
        title: "Spark",
        summary: "Health of your AI server: online, the model it serves, tokens per second, requests and cache, and the GPU if an exporter runs. Reads vLLM straight from the iPad; set the address in Settings.",
        symbol: "cpu.fill",
        sizes: [.small, .medium, .large, .wide],
        defaultSize: .medium,
        drawer: { AnyView(SparkDetail(ctx: $0)) },
        drawerSizes: [.small, .medium],
        view: { AnyView(SparkPanel(ctx: $0)) },
        subtitle: { _ in SparkMonitor.shared.snapshot?.model },
        accessory: { _ in AnyView(SparkHeaderStatus()) })

    /// NVIDIA green, for the GPU's bar.
    static let gpuTint = Color(hex: "#76B900")

    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var app
    @State private var monitor = SparkMonitor.shared

    var body: some View {
        Group {
            if let s = monitor.snapshot {
                switch ctx.size {
                case .small: small(s)
                case .medium, .banner: medium(s)
                default: SparkDetail(ctx: ctx, embedded: true)
                }
            } else if app.settings.sparkAddress.isEmpty && LaunchOptions.spark == nil {
                VStack(spacing: 10) {
                    PanelEmptyState(symbol: "cpu", text: "Add your AI server's address").frame(maxHeight: 60)
                    Button("Open Settings") { app.showSettings() }.buttonStyle(PillButtonStyle(kind: .accent, compact: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await monitor.watch() }
    }

    /// Tokens per second, with the graph under it.
    private func small(_ s: SparkSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Generating").font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    SparkRate(value: s.generationRate, online: s.online, size: 28)
                    Text("tok/s").font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
                }
            }
            SparkGraph(values: s.history)
                .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Tokens per second, requests and cache on the left; the graph filling the rest.
    private func medium(_ s: SparkSnapshot) -> some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Generating").font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    SparkRate(value: s.generationRate, online: s.online, size: 30)
                    Text("tok/s").font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
                }
                Spacer(minLength: 6)
                if let error = s.error, !s.online {
                    Text(error)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.caution)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        SparkFigure(label: "Requests", value: s.online ? "\(Int(s.running))" : "—")
                        SparkFigure(label: "Queued", value: s.online ? "\(Int(s.waiting))" : "—", warn: s.waiting > 0)
                        SparkFigure(label: "KV cache", value: s.kvCache.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                    }
                }
            }
            .frame(width: 140, alignment: .leading)
            SparkGraph(values: s.history)
                .frame(maxHeight: .infinity)
        }
    }
}

/// Everything at once: the large widget, and the drawer of the small ones. Four figures in a row,
/// the tokens-per-second graph, then the GPU and the KV cache.
struct SparkDetail: View {
    let ctx: PanelContext
    var embedded = false
    @Environment(\.theme) private var theme
    @State private var monitor = SparkMonitor.shared

    var body: some View {
        Group {
            if let s = monitor.snapshot {
                content(s)
            } else {
                PanelEmptyState(symbol: "cpu", text: "No AI server set up").frame(height: 120)
            }
        }
        .task { if !embedded { await monitor.watch() } }
    }

    private func content(_ s: SparkSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // The drawer has no widget header, so it names the model and the state itself.
            if !embedded {
                HStack(spacing: 10) {
                    SparkHeaderStatus()
                    Spacer(minLength: 8)
                    if let model = s.model {
                        Text(model).font(AppFont.caption.weight(.semibold)).foregroundStyle(theme.textSecondary).lineLimit(1)
                    }
                }
            }
            HStack(alignment: .top, spacing: 8) {
                SparkStat(label: "Generating", value: s.online ? Self.rate(s.generationRate) : "—", unit: "tok/s")
                SparkStat(label: "Reading", value: s.online ? Self.rate(s.promptRate) : "—", unit: "tok/s")
                firstToken(s)
                SparkStat(label: "Requests", value: s.online ? "\(Int(s.running))" : "—",
                          unit: s.online ? "\(Int(s.waiting)) queued" : " ", warn: s.waiting > 0)
            }
            if let error = s.error {
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.caution)
                    .lineLimit(2)
            }
            SparkGraph(values: s.history)
                .frame(minHeight: embedded ? 60 : 110, maxHeight: embedded ? CGFloat.infinity : 110)
            VStack(alignment: .leading, spacing: 8) {
                if let gpu = s.gpu {
                    Meter(label: "GPU", detail: Self.gpuDetail(gpu), value: (gpu.utilization ?? 0) / 100, tint: SparkPanel.gpuTint)
                    if !embedded, let used = gpu.memoryUsedGB, let total = gpu.memoryTotalGB, total > 0 {
                        Meter(label: "GPU memory", detail: String(format: "%.0f of %.0f GB", used, total), value: used / total, tint: SparkPanel.gpuTint)
                    }
                }
                if let kv = s.kvCache {
                    Meter(label: "KV cache", detail: "\(Int((kv * 100).rounded()))%\(s.contextLength.map { " · \(Self.context($0)) context" } ?? "")",
                          value: kv, tint: theme.accent)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: embedded ? CGFloat.infinity : nil, alignment: .topLeading)
    }

    /// "204 ms", with the unit small after the number.
    private func firstToken(_ s: SparkSnapshot) -> some View {
        let t = s.timeToFirstToken
        let value = t.map { $0 < 1 ? "\(Int(($0 * 1000).rounded()))" : String(format: "%.1f", $0) } ?? "—"
        let unit = t.map { $0 < 1 ? " ms" : " s" } ?? ""
        return VStack(alignment: .leading, spacing: 0) {
            Text("First token").font(.system(size: 11.5)).foregroundStyle(theme.textSecondary).lineLimit(1)
            (Text(value).font(.system(size: 28, weight: .semibold)) + Text(unit).font(.system(size: 13, weight: .semibold)))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("average").font(.system(size: 11.5)).foregroundStyle(theme.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// "72% · 63°C · 112 W", from whatever the exporter reports.
    static func gpuDetail(_ gpu: SparkSnapshot.GPU) -> String {
        let parts = [gpu.utilization.map { "\(Int($0.rounded()))%" },
                     gpu.temperature.map { "\(Int($0.rounded()))°C" },
                     gpu.power.map { "\(Int($0.rounded())) W" }].compactMap { $0 }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    static func rate(_ v: Double) -> String { v >= 100 ? String(format: "%.0f", v) : String(format: "%.1f", v) }
    static func seconds(_ v: Double) -> String { v < 1 ? "\(Int((v * 1000).rounded())) ms" : String(format: "%.1f s", v) }
    static func context(_ n: Int) -> String { n >= 1024 ? "\(n / 1024)K" : "\(n)" }
}

/// The server's state in the header: a dot and "Busy", "Idle" or "Offline" in a matching colour.
private struct SparkHeaderStatus: View {
    @State private var monitor = SparkMonitor.shared
    @Environment(\.theme) private var theme

    var body: some View {
        if let s = monitor.snapshot {
            HStack(spacing: 6) {
                StatusDot(color: dot(s)).scaleEffect(0.875)
                Text(state(s))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ink(s))
                    .lineLimit(1)
            }
            .padding(.trailing, 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Spark \(state(s))")
        }
    }

    private func state(_ s: SparkSnapshot) -> String {
        if !s.online { return "Offline" }
        return s.running > 0 || s.waiting > 0 ? "Busy" : "Idle"
    }

    private func dot(_ s: SparkSnapshot) -> Color {
        if !s.online { return theme.critical }
        return s.waiting > 0 ? theme.caution : theme.success
    }

    private func ink(_ s: SparkSnapshot) -> Color {
        if !s.online { return Color(hex: "#FCA5A5") }
        if s.waiting > 0 { return Color(hex: "#FCD34D") }
        return s.running > 0 ? Color(hex: "#86EFAC") : theme.textSecondary
    }
}

private struct SparkRate: View {
    let value: Double
    let online: Bool
    var size: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        Text(online ? SparkDetail.rate(value) : "—")
            .font(.system(size: size, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(theme.textPrimary)
            .contentTransition(.numericText())
            .animation(.easeOut(duration: 0.3), value: value)
            .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// "Requests   3", a label and a figure in a compact column.
private struct SparkFigure: View {
    let label: String
    let value: String
    var warn = false
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                .foregroundStyle(warn ? theme.caution : theme.textPrimary)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// A label, a 28 pt figure and its unit, as in the row across the large widget.
private struct SparkStat: View {
    let label: String
    let value: String
    let unit: String
    var warn = false
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary).lineLimit(1)
            Text(value).font(.system(size: 28, weight: .semibold)).monospacedDigit()
                .foregroundStyle(theme.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(unit).font(.system(size: 11.5)).foregroundStyle(warn ? theme.caution : theme.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A labelled bar: "GPU" on the left, "72% · 63°C · 112 W" on the right.
private struct Meter: View {
    let label: String
    let detail: String
    let value: Double
    var tint: Color
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.textPrimary)
                Spacer()
                Text(detail).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary).monospacedDigit()
            }
            .lineLimit(1)
            LevelBar(value: value, tint: value > 0.95 ? theme.critical : tint)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Tokens per second over the last few minutes: a soft accent area under an accent line.
private struct SparkGraph: View {
    let values: [Double]
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            let peak = max(10, values.max() ?? 10)
            let step = g.size.width / 59
            let start = g.size.width - step * CGFloat(max(values.count - 1, 0))
            let points = values.enumerated().map { i, v in
                CGPoint(x: start + CGFloat(i) * step, y: g.size.height - 2 - CGFloat(v / peak) * (g.size.height - 4))
            }
            ZStack {
                if let first = points.first, let last = points.last {
                    Path { p in
                        p.move(to: CGPoint(x: first.x, y: g.size.height))
                        for point in points { p.addLine(to: point) }
                        p.addLine(to: CGPoint(x: last.x, y: g.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [theme.accent.opacity(0.3), theme.accent.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                    Path { p in
                        p.move(to: first)
                        for point in points.dropFirst() { p.addLine(to: point) }
                    }
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

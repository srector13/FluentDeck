import Observation
import SwiftUI

/// CPU, memory and disk (or battery) for the PC, plus lock / sleep / screen-off.
struct SystemPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "system",
        title: "System",
        summary: "Live CPU, memory, disk and battery for your PC, with lock, sleep and screen-off.",
        symbol: "cpu",
        requires: "system",
        sizes: [.small, .medium, .large],
        defaultSize: .medium,
        drawer: { AnyView(SystemDrawer(ctx: $0)) },
        drawerSizes: [.small, .medium],
        view: { AnyView(SystemPanel(ctx: $0)) },
        subtitle: { ctx in
            // "Studio PC · up 3 d 4 h"
            guard let s = ctx.state("system", as: SystemState.self) else { return nil }
            let up = "up \(SystemPanel.uptime(s.uptimeSeconds))"
            let name = ctx.connection.hostName
            return name.isEmpty ? up : "\(name) · \(up)"
        })

    @Environment(\.theme) private var theme
    @State private var cache = SystemDetailsCache.shared

    var body: some View {
        if let s = ctx.state("system", as: SystemState.self) {
            Group {
                switch ctx.size {
                case .small: small(s)
                case .large, .tall, .wide, .huge: large(s)
                default: medium(s)
                }
            }
            .task(id: ctx.size) { await keepDetails() }
        } else {
            PanelEmptyState(symbol: "cpu", text: "System info unavailable")
        }
    }

    // MARK: sizes

    private func small(_ s: SystemState) -> some View {
        VStack(spacing: 8) {
            RingGauge(value: s.cpu / 100, label: "CPU", lineWidth: 7).frame(width: 92, height: 92)
            Text("Memory \(Int(s.memory.rounded()))%")
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The CPU ring on the left; memory and the system disk (or the battery) on the right.
    private func medium(_ s: SystemState) -> some View {
        HStack(spacing: 18) {
            RingGauge(value: s.cpu / 100, label: "CPU", lineWidth: 7).frame(width: 86, height: 86)
            VStack(alignment: .leading, spacing: 12) {
                memory(s)
                if let disk = disks.first {
                    disk.stat
                } else if let b = s.battery {
                    battery(b)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// A bigger ring and every bar, the busiest apps when the PC can say, and the power actions.
    private func large(_ s: SystemState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 22) {
                RingGauge(value: s.cpu / 100, label: "CPU", lineWidth: 9).frame(width: 118, height: 118)
                VStack(alignment: .leading, spacing: 12) {
                    memory(s)
                    ForEach(disks.prefix(2)) { $0.stat }
                    if let b = s.battery { battery(b) }
                }
            }
            if let processes = cache.measured(for: ctx.connection.hostName)?.processes, !processes.isEmpty {
                Spacer(minLength: 12)
                ProcessTable(processes: Array(processes.prefix(3)))
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                SystemAction(ctx: ctx, title: "Lock", symbol: "lock", name: "lock")
                SystemAction(ctx: ctx, title: "Sleep", symbol: "moon", name: "sleep")
                SystemAction(ctx: ctx, title: "Screen off", symbol: "display", name: "displayOff")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: bars

    private func memory(_ s: SystemState) -> some View {
        Stat(title: "Memory", detail: String(format: "%.1f of %.0f GB", s.memoryUsedGb, s.memoryTotalGb), value: s.memory / 100,
             warnsWhenFull: true)
    }

    private func battery(_ b: BatteryState) -> some View {
        Stat(title: b.charging ? "Battery · charging" : "Battery", detail: "\(b.percent)%", value: Double(b.percent) / 100,
             tint: b.percent <= 15 && !b.charging ? theme.critical : .white)
    }

    /// The PC's disks, the system drive first: from the network topic when the PC sends it,
    /// otherwise from the last time its details were measured.
    private var disks: [DiskStat] {
        let fromNetwork = ctx.state("network", as: NetworkState.self)?.disks.map { DiskStat(name: $0.name, freeGb: $0.freeGb, totalGb: $0.totalGb) }
        let fromDetails = cache.measured(for: ctx.connection.hostName)?.disks.map { DiskStat(name: $0.name, freeGb: $0.freeGb, totalGb: $0.totalGb) }
        let all = (fromNetwork?.isEmpty == false ? fromNetwork : fromDetails) ?? []
        return all.filter { $0.name.uppercased().hasPrefix("C") } + all.filter { !$0.name.uppercased().hasPrefix("C") }
    }

    /// Without disks from the network topic, ask the PC for its details now and then: every few
    /// seconds in the large size (which lists the busiest apps), every few minutes otherwise.
    @MainActor
    private func keepDetails() async {
        guard ctx.size != .small, SystemDetailsCache.hostHasDetails(ctx) else { return }
        let listsApps = [TileSize.large, .tall, .wide, .huge].contains(ctx.size)
        while !Task.isCancelled {
            let networkDisks = ctx.state("network", as: NetworkState.self)?.disks ?? []
            if listsApps || (networkDisks.isEmpty && cache.isStale(for: ctx.connection.hostName)) {
                await cache.refresh(ctx)
            }
            try? await Task.sleep(nanoseconds: listsApps ? 5_000_000_000 : 60_000_000_000)
        }
    }

    /// "3 d 4 h", "4 h 12 m", "12 m".
    static func uptime(_ seconds: Double) -> String {
        let s = Int(seconds)
        let d = s / 86400, h = (s / 3600) % 24, m = (s / 60) % 60
        return d > 0 ? "\(d) d \(h) h" : h > 0 ? "\(h) h \(m) m" : "\(m) m"
    }
}

/// A disk as the system widget shows it.
private struct DiskStat: Identifiable {
    var name: String
    var freeGb: Double
    var totalGb: Double
    var id: String { name }

    var used: Double { totalGb > 0 ? 1 - freeGb / totalGb : 0 }

    /// "Disk C:" with "412 GB free" and how full it is.
    var stat: Stat {
        Stat(title: "Disk \(name)", detail: String(format: "%.0f GB free", freeGb), value: used, warnsWhenFull: true)
    }
}

/// The PC's disks and busiest apps as last measured, shared by the widget and its drawer so the
/// widget can show the system disk without asking every time.
@MainActor
@Observable
final class SystemDetailsCache {
    static let shared = SystemDetailsCache()

    private(set) var host = ""
    private(set) var details: SystemDetailsState?
    @ObservationIgnored private var updatedAt: Date?

    /// The details of this PC, if they were measured.
    func measured(for host: String) -> SystemDetailsState? { host == self.host ? details : nil }

    /// Older than five minutes, or of another PC.
    func isStale(for host: String) -> Bool {
        host != self.host || updatedAt.map { Date.now.timeIntervalSince($0) > 300 } ?? true
    }

    func store(_ fresh: SystemDetailsState, host: String) {
        self.host = host
        details = fresh
        updatedAt = .now
    }

    /// Ask the PC once.
    func refresh(_ ctx: PanelContext) async {
        if let result = try? await ctx.connection.invoke("system", "details"),
           let fresh = try? result.decode(SystemDetailsState.self) {
            store(fresh, host: ctx.connection.hostName)
        }
    }

    /// Older PCs don't measure details.
    static func hostHasDetails(_ ctx: PanelContext) -> Bool {
        ctx.connection.panels.first { $0.id == "system" }?.actions.contains("details") ?? false
    }
}

/// The compact system widget's drawer: load and disks on the left, the busiest apps on the right,
/// and the power actions underneath. Disks and apps are measured by the PC while this is open.
struct SystemDrawer: View {
    let ctx: PanelContext
    @Environment(\.theme) private var theme
    @State private var details: SystemDetailsState?

    private var hostHasDetails: Bool { SystemDetailsCache.hostHasDetails(ctx) }

    var body: some View {
        if let s = ctx.state("system", as: SystemState.self) {
            VStack(alignment: .leading, spacing: 18) {
                Text("\(ctx.connection.hostName) · up \(SystemPanel.uptime(Double(s.uptimeSeconds)))")
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                HStack(alignment: .top, spacing: 32) {
                    load(s).frame(maxWidth: .infinity, alignment: .topLeading)
                    busiest.frame(maxWidth: .infinity, alignment: .topLeading)
                }
                HStack(spacing: 8) {
                    SystemAction(ctx: ctx, title: "Lock", symbol: "lock", name: "lock")
                    SystemAction(ctx: ctx, title: "Sleep", symbol: "moon", name: "sleep")
                    SystemAction(ctx: ctx, title: "Screen off", symbol: "display", name: "displayOff")
                }
            }
            .task { await poll() }
        } else {
            PanelEmptyState(symbol: "cpu", text: "System info unavailable").frame(height: 120)
        }
    }

    /// The CPU ring beside the bars: memory, battery, then each disk.
    private func load(_ s: SystemState) -> some View {
        HStack(alignment: .top, spacing: 18) {
            RingGauge(value: s.cpu / 100, label: "CPU", lineWidth: 7).frame(width: 86, height: 86)
            VStack(alignment: .leading, spacing: 12) {
                Stat(title: "Memory", detail: String(format: "%.1f of %.0f GB", s.memoryUsedGb, s.memoryTotalGb), value: s.memory / 100,
                     warnsWhenFull: true)
                if let b = s.battery {
                    Stat(title: b.charging ? "Battery · charging" : "Battery", detail: "\(b.percent)%", value: Double(b.percent) / 100,
                         tint: b.percent <= 15 && !b.charging ? theme.critical : .white)
                }
                ForEach(details?.disks ?? []) { disk in
                    Stat(title: "Disk \(disk.name)", detail: String(format: "%.0f GB free of %.0f", disk.freeGb, disk.totalGb),
                         value: disk.totalGb > 0 ? 1 - disk.freeGb / disk.totalGb : 0, warnsWhenFull: true)
                }
            }
        }
    }

    @ViewBuilder
    private var busiest: some View {
        if let details {
            ProcessTable(processes: details.processes)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Busiest apps")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                if hostHasDetails {
                    Spinner(size: 18).frame(maxWidth: .infinity, minHeight: 60)
                } else {
                    Text("Update FluentDeck on the PC to see its busiest apps and disks here.")
                        .font(AppFont.caption)
                        .foregroundStyle(theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Ask the PC every two seconds while the drawer is open.
    private func poll() async {
        guard hostHasDetails else { return }
        while !Task.isCancelled {
            if let result = try? await ctx.connection.invoke("system", "details"),
               let fresh = try? result.decode(SystemDetailsState.self) {
                details = fresh
                SystemDetailsCache.shared.store(fresh, host: ctx.connection.hostName)
            }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
    }

    static func memory(_ megabytes: Double) -> String {
        megabytes >= 1024 ? String(format: "%.1f GB", megabytes / 1024) : String(format: "%.0f MB", megabytes)
    }
}

/// The busiest apps as a small table: name, then CPU and memory in right-aligned columns.
private struct ProcessTable: View {
    let processes: [SystemDetailsState.BusyProcess]
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Busiest apps").foregroundStyle(theme.textPrimary).font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 8)
                Text("CPU").frame(width: 44, alignment: .trailing)
                Text("Memory").frame(width: 72, alignment: .trailing)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(theme.textSecondary)
            .padding(.bottom, 6)
            ForEach(processes) { process in
                HStack(spacing: 10) {
                    Text(process.name).foregroundStyle(theme.textPrimary).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(String(format: "%.0f%%", process.cpu)).foregroundStyle(theme.textPrimary)
                        .frame(width: 44, alignment: .trailing)
                    Text(SystemDrawer.memory(process.memoryMb)).foregroundStyle(theme.textSecondary)
                        .frame(width: 72, alignment: .trailing)
                }
                .font(.system(size: 12.5))
                .monospacedDigit()
                .frame(minHeight: 28)
                .overlay(alignment: .top) { Rectangle().fill(theme.divider).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Lock, Sleep or Screen off: a Windows button that fills its share of the row.
private struct SystemAction: View {
    let ctx: PanelContext
    let title: String
    let symbol: String
    let name: String

    var body: some View {
        Button { ctx.run("system", name) } label: {
            Label(title, systemImage: symbol).labelStyle(.titleAndIcon).frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: .standard, fill: true))
    }
}

/// A labelled bar: the name on the left, the figure right-aligned, the level underneath.
private struct Stat: View {
    let title: String
    let detail: String
    let value: Double
    var tint: Color = .white
    /// Turns red past 90 %.
    var warnsWhenFull = false
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.textPrimary)
                Spacer(minLength: 8)
                Text(detail).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary).monospacedDigit()
            }
            .lineLimit(1)
            LevelBar(value: value, tint: warnsWhenFull && value > 0.9 ? theme.critical : tint)
        }
        .accessibilityElement(children: .combine)
    }
}

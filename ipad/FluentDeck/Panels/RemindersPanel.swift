import Observation
import SwiftUI

/// Open reminders from the lists set up on this iPad, with a tap to tick one off.
/// A client-only widget: it needs no PC.
struct RemindersPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "reminders",
        title: "Reminders",
        summary: "Open reminders from this iPad. Tap the box to tick one off; slide the handle up for the full list.",
        symbol: "checklist",
        sizes: [.small, .medium, .large],
        defaultSize: .medium,
        menu: { ctx in
            [.action("Choose Lists…", symbol: "checklist") { ctx.overlays.present(size: .page) { PlannerSourcesDialog(ctx: ctx, kind: .lists) } }]
        },
        drawer: { AnyView(RemindersDrawer(ctx: $0)) },
        view: { AnyView(RemindersPanel(ctx: $0)) },
        // "· 3 open".
        subtitle: { ctx in
            guard let planner = PlannerLink.shared.store, planner.remindersAccess == .allowed else { return nil }
            let open = planner.reminders(in: PlannerSourcesDialog.chosen(ctx, .lists)).count
            return open > 0 ? "\(open) open" : nil
        },
        // A short bar in each shown list's colour.
        accessory: { ctx in AnyView(ListColors(ctx: ctx)) })

    /// One row's height and the gap under it.
    private static let rowHeight: CGFloat = 24
    private static let rowGap: CGFloat = 10

    @Environment(PlannerStore.self) private var planner
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            switch planner.remindersAccess {
            case .allowed:
                TimelineView(.everyMinute) { timeline in
                    list(now: timeline.date)
                }
            case .unknown:
                PlannerPrompt(symbol: "checklist", text: "See your reminders and tick them off.", button: "Allow access") {
                    planner.requestRemindersAccess()
                }
            case .denied:
                PlannerPrompt(symbol: "checklist", text: "Reminders access is off for FluentDeck.", button: "Open Settings") {
                    PlannerStore.openSettings()
                }
            }
        }
        .onAppear { PlannerLink.shared.connect(planner) }
    }

    @ViewBuilder
    private func list(now: Date) -> some View {
        let open = planner.reminders(in: PlannerSourcesDialog.chosen(ctx, .lists))
        if open.isEmpty {
            PanelEmptyState(symbol: "checkmark.circle", text: "All done")
        } else if ctx.size == .small {
            let due = open.filter { PlannerFormat.isDue($0, now: now) }.count
            VStack(alignment: .leading, spacing: 2) {
                Text("\(due > 0 ? due : open.count)")
                    .font(AppFont.titleLarge)
                    .monospacedDigit()
                    .foregroundStyle(theme.textPrimary)
                Text(due > 0 ? "due today" : "open")
                    .font(AppFont.caption)
                    .foregroundStyle(theme.textSecondary)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Circle().fill(open[0].color).frame(width: 6, height: 6)
                    Text(open[0].title)
                        .font(AppFont.caption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            // As many rows as fit; when they fill the card they spread down it.
            GeometryReader { g in
                let fits = max(1, Int((g.size.height + Self.rowGap) / (Self.rowHeight + Self.rowGap)))
                let shown = Array(open.prefix(fits))
                let full = shown.count == fits
                VStack(alignment: .leading, spacing: full ? 0 : Self.rowGap) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, reminder in
                        if full && i > 0 { Spacer(minLength: 2) }
                        PlannerReminderRow(reminder: reminder, now: now)
                    }
                }
                .frame(width: g.size.width, height: g.size.height, alignment: full ? .center : .topLeading)
            }
        }
    }
}

/// Every open reminder.
struct RemindersDrawer: View {
    let ctx: PanelContext
    @Environment(PlannerStore.self) private var planner

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let open = planner.reminders(in: PlannerSourcesDialog.chosen(ctx, .lists))
            if planner.remindersAccess != .allowed {
                PanelEmptyState(symbol: "checklist", text: "Reminders access is off").frame(height: 120)
            } else if open.isEmpty {
                PanelEmptyState(symbol: "checkmark.circle", text: "All done").frame(height: 120)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(open) { reminder in
                            PlannerReminderRow(reminder: reminder, now: timeline.date)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(CGFloat(open.count) * 40 + 8, 430))
            }
        }
    }
}

/// One reminder: a Windows-style check box to tick it off, a dot in its list's colour, its title,
/// and when it's due at the right — red once it's overdue.
struct PlannerReminderRow: View {
    let reminder: PlannerReminder
    let now: Date
    @Environment(PlannerStore.self) private var planner
    @Environment(\.theme) private var theme
    /// Ticked: the box fills for a moment before the reminder leaves the list.
    @State private var ticked = false

    var body: some View {
        let overdue = PlannerFormat.isOverdue(reminder, now: now)
        HStack(spacing: 10) {
            Button(action: tick) {
                CheckBox(on: ticked)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -9) // the box, not its touch target, lines up with the widget's edge
            .padding(.trailing, -8)
            .padding(.vertical, -5)
            .disabled(ticked)
            .accessibilityLabel("Complete \(reminder.title)")
            Circle().fill(reminder.color).frame(width: 6, height: 6)
            Text(reminder.title)
                .font(.system(size: 14))
                .foregroundStyle(ticked ? theme.textTertiary : theme.textPrimary)
                .strikethrough(ticked, color: theme.textTertiary)
                .lineLimit(1)
            Spacer(minLength: 6)
            if let due = Self.due(reminder, now: now) {
                Text(due)
                    .font(.system(size: 12))
                    .foregroundStyle(overdue ? Color(hex: "#F87171") : theme.textSecondary)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
        .frame(minHeight: 24)
    }

    private func tick() {
        withAnimation(.snappy(duration: 0.2)) { ticked = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            withAnimation(.snappy) { planner.complete(reminder) }
        }
    }

    /// "Overdue", "Today", "Tomorrow, 10:00 AM", "Wed, Nov 18"; nothing when it has no date.
    static func due(_ reminder: PlannerReminder, now: Date) -> String? {
        guard let due = reminder.due else { return nil }
        if PlannerFormat.isOverdue(reminder, now: now) { return "Overdue" }
        let day = PlannerFormat.day(due, now: now)
        return reminder.dueHasTime ? "\(day), \(PlannerFormat.time(due))" : day
    }

    /// A rounded square with a hairline edge; filled with the accent and a tick when on.
    private struct CheckBox: View {
        let on: Bool
        @Environment(\.theme) private var theme

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
            ZStack {
                shape.fill(on ? theme.accent : Color.white.opacity(0.04))
                shape.strokeBorder(on ? theme.accent : theme.textSecondary, lineWidth: 1.2)
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(theme.textOnAccent)
                }
            }
            .frame(width: 17, height: 17)
        }
    }
}

/// The header's colour key: a short bar for each list the widget shows.
private struct ListColors: View {
    let ctx: PanelContext
    @Environment(PlannerStore.self) private var planner

    var body: some View {
        let chosen = PlannerSourcesDialog.chosen(ctx, .lists)
        let lists = planner.reminderLists.filter { chosen?.contains($0.id) ?? true }
        HStack(spacing: 5) {
            if ctx.size != .small && planner.remindersAccess == .allowed {
                ForEach(lists.prefix(6)) { list in
                    Capsule().fill(list.color).frame(width: 14, height: 5)
                }
            }
        }
        .padding(.trailing, 6)
        .accessibilityHidden(true)
        .onAppear { PlannerLink.shared.connect(planner) }
    }
}

/// The app's planner, for the header's "N open": a spec's subtitle is given only the widget's
/// context, so the panel hands the store over here when it first appears.
@MainActor
@Observable
final class PlannerLink {
    static let shared = PlannerLink()
    private(set) var store: PlannerStore?

    func connect(_ planner: PlannerStore) {
        if store !== planner { store = planner }
    }
}

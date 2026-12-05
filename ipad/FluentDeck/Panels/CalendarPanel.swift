import SwiftUI

/// What's next on the calendars set up on this iPad — the rest of today, or the week ahead. A
/// client-only widget: it needs no PC.
struct CalendarPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "calendar",
        title: "Calendar",
        summary: "What’s left today or the week ahead, from the calendars set up on this iPad. Slide the handle up for the whole week.",
        symbol: "calendar",
        sizes: [.small, .medium, .large],
        defaultSize: .medium,
        menu: { ctx in
            [.action("Choose Calendars…", symbol: "checklist") { ctx.overlays.present(size: .page) { PlannerSourcesDialog(ctx: ctx, kind: .calendars) } }]
        },
        drawer: { AnyView(CalendarDrawer(ctx: $0)) },
        view: { AnyView(CalendarPanel(ctx: $0)) },
        // Today / Week, kept with the widget. The small size always shows what's next.
        accessory: { ctx in
            ctx.size == .small ? AnyView(EmptyView()) : AnyView(
                PivotTabs<Span>(items: [.init(id: .today, title: "Today"), .init(id: .week, title: "Week")],
                                selection: Binding(get: { Span(ctx) }, set: { ctx.updateConfig("range", $0 == .today ? nil : $0.rawValue) }),
                                compact: true))
        })

    /// How far ahead the widget looks: the rest of today, or the next seven days.
    enum Span: String, Hashable {
        case today, week

        @MainActor init(_ ctx: PanelContext) { self = Span(rawValue: ctx.config["range"] ?? "") ?? .today }

        func contains(_ event: PlannerEvent, now: Date) -> Bool {
            let start = Calendar.current.startOfDay(for: now)
            let days = self == .today ? 1 : 7
            let end = Calendar.current.date(byAdding: .day, value: days, to: start) ?? start.addingTimeInterval(Double(days) * 86_400)
            return event.end > now && event.start < end
        }
    }

    /// One row's height: a title over its time.
    private static let rowHeight: CGFloat = 38
    private static let rowGap: CGFloat = 11

    @Environment(PlannerStore.self) private var planner
    @Environment(\.theme) private var theme

    var body: some View {
        switch planner.calendarAccess {
        case .allowed:
            TimelineView(.everyMinute) { timeline in
                agenda(now: timeline.date)
            }
        case .unknown:
            PlannerPrompt(symbol: "calendar", text: "See what’s next on your calendar.", button: "Allow access") {
                planner.requestCalendarAccess()
            }
        case .denied:
            PlannerPrompt(symbol: "calendar", text: "Calendar access is off for FluentDeck.", button: "Open Settings") {
                PlannerStore.openSettings()
            }
        }
    }

    @ViewBuilder
    private func agenda(now: Date) -> some View {
        let all = planner.events(in: PlannerSourcesDialog.chosen(ctx, .calendars)).filter { $0.end > now }
        if ctx.size == .small {
            if let next = all.first {
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(next.color).frame(width: 28, height: 4)
                    Text(next.allDay ? "All day" : (next.start <= now ? "Now" : PlannerFormat.time(next.start)))
                        .font(AppFont.subtitle)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(next.title)
                        .font(AppFont.body)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    Text(PlannerFormat.day(next.start, now: now))
                        .font(AppFont.caption)
                        .foregroundStyle(theme.textTertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                PanelEmptyState(symbol: "calendar", text: "Nothing coming up")
            }
        } else {
            let range = Span(ctx)
            let shown = all.filter { range.contains($0, now: now) }
            if shown.isEmpty {
                PanelEmptyState(symbol: "calendar", text: range == .today ? "Nothing else today" : "Nothing this week")
            } else {
                rows(shown, now: now)
            }
        }
    }

    /// As many rows as fit. When they fill the card they spread down it; a few sit at the top.
    private func rows(_ events: [PlannerEvent], now: Date) -> some View {
        GeometryReader { g in
            let fits = max(1, Int((g.size.height + Self.rowGap) / (Self.rowHeight + Self.rowGap)))
            let shown = Array(events.prefix(fits))
            let full = shown.count == fits
            VStack(alignment: .leading, spacing: full ? 0 : Self.rowGap) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, event in
                    if full && i > 0 { Spacer(minLength: 4) }
                    PlannerEventRow(event: event, now: now, badge: i == 0 ? PlannerEventRow.soon(event, now: now) : nil)
                }
            }
            .padding(.horizontal, 2)
            .frame(width: g.size.width, height: g.size.height, alignment: full ? .center : .topLeading)
        }
    }
}

/// The week ahead, day by day.
struct CalendarDrawer: View {
    let ctx: PanelContext
    @Environment(PlannerStore.self) private var planner
    @Environment(\.theme) private var theme

    private struct Day: Identifiable {
        var id: Date
        var events: [PlannerEvent]
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let now = timeline.date
            let days = Self.days(planner.events(in: PlannerSourcesDialog.chosen(ctx, .calendars)).filter { $0.end > now })
            if planner.calendarAccess != .allowed {
                PanelEmptyState(symbol: "calendar", text: "Calendar access is off").frame(height: 120)
            } else if days.isEmpty {
                PanelEmptyState(symbol: "calendar", text: "Nothing in the next week").frame(height: 120)
            } else {
                let rows = days.reduce(0) { $0 + $1.events.count }
                let first = days.first?.events.first?.id
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(days) { day in
                            Text(PlannerFormat.day(day.id, now: now))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.top, 8)
                            ForEach(day.events) { event in
                                PlannerEventRow(event: event, now: now, underDayHeading: true,
                                                badge: event.id == first ? PlannerEventRow.soon(event, now: now) : nil)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(CGFloat(rows) * 48 + CGFloat(days.count) * 34 + 8, 430))
            }
        }
    }

    private static func days(_ events: [PlannerEvent]) -> [Day] {
        let groups = Dictionary(grouping: events) { Calendar.current.startOfDay(for: $0.start) }
        return groups.keys.sorted().map { Day(id: $0, events: groups[$0] ?? []) }
    }
}

/// One event: a thin bar in its calendar's colour, its title, when (and where) it is, and for the
/// next one, how soon.
struct PlannerEventRow: View {
    let event: PlannerEvent
    let now: Date
    var underDayHeading = false
    /// "in 38 min" or "Now", at the right in light blue.
    var badge: String? = nil
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(event.color)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(event.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let badge {
                        Text(badge)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(hex: "#93C5FD"))
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                }
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// "5:30 – 6:15 PM · Room 4", with the day first when it isn't today (and isn't under a
    /// heading that says so).
    private var detail: String {
        let calendar = Calendar.current
        let day = underDayHeading || calendar.isDate(event.start, inSameDayAs: now) ? nil : PlannerFormat.day(event.start, now: now)
        var when: String
        if event.allDay {
            when = "All day"
        } else if event.start <= now {
            when = "Now, until \(PlannerFormat.time(event.end))"
        } else {
            when = "\(PlannerFormat.time(event.start)) – \(PlannerFormat.time(event.end))"
        }
        if let day, !(event.start <= now) { when = "\(day) · \(when)" }
        if let location = event.location { when += " · \(location)" }
        return when
    }

    /// How soon an event is, for the first row: "Now", "in 38 min", "in 2 h"; nothing beyond today.
    static func soon(_ event: PlannerEvent, now: Date) -> String? {
        if event.allDay { return nil }
        if event.start <= now { return "Now" }
        let minutes = Int(event.start.timeIntervalSince(now) / 60)
        if minutes < 60 { return "in \(max(minutes, 1)) min" }
        return Calendar.current.isDate(event.start, inSameDayAs: now) ? "in \(minutes / 60) h" : nil
    }
}

/// Shown until iOS has been asked for access, or when access is off.
struct PlannerPrompt: View {
    let symbol: String
    let text: String
    let button: String
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 22, weight: .light)).foregroundStyle(theme.textTertiary)
            Text(text)
                .font(AppFont.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
            Button(button, action: action)
                .buttonStyle(PillButtonStyle(kind: .standard, compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

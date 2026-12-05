import SwiftUI

/// Glance: the time in large light numerals, with the weather (when a Weather widget is set up on
/// any board) and what's next on the calendar. A client-only widget (no host topic), so it works
/// offline; it's kept under its old kind, "clock", so saved boards keep it.
struct ClockPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "clock",
        title: "Glance",
        summary: "The time in large numerals, with the weather and your next event. Runs on the iPad, so it works offline.",
        symbol: "clock",
        sizes: [.small, .medium, .large],
        defaultSize: .medium,
        view: { AnyView(ClockPanel(ctx: $0)) },
        // "· Friday, December 5". The small size shows the date itself, as its header is narrow.
        subtitle: { ctx in
            ctx.size == .small ? nil : Date().formatted(.dateTime.weekday(.wide).month(.wide).day())
        })

    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings
    @Environment(AppModel.self) private var app
    @Environment(PlannerStore.self) private var planner

    /// "1:24" or "13:24": no leading zero on a 12-hour clock.
    private static let time12: DateFormatter = formatter("h:mm")
    private static let time24: DateFormatter = formatter("HH:mm")
    private static let period: DateFormatter = formatter("a")

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let date = timeline.date
            if ctx.size == .small {
                small(date)
            } else {
                glance(date)
            }
        }
    }

    // MARK: layouts

    /// Just the time and the date, anchored bottom-left.
    private func small(_ date: Date) -> some View {
        GeometryReader { g in
            let size = max(30, min(g.size.height * 0.5, (g.size.width - 30) / 2.5))
            VStack(alignment: .leading, spacing: 4) {
                time(date, size: size)
                Text(date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomLeading)
        }
    }

    /// The time with the weather on its right, and the next event (or, in a large card, the next
    /// few) below it. The numerals grow to fill what's left.
    private func glance(_ date: Date) -> some View {
        let forecast = weather
        let events = upcoming(after: date, limit: ctx.size == .large ? 3 : 1)
        let dateLine = !settings.widgetHeaders
        return GeometryReader { g in
            let below = CGFloat(events.count) * 40 + (dateLine ? 22 : 0)
            let size = max(34, min((g.size.height - below) / 1.22, (g.size.width - (forecast == nil ? 40 : 120)) / 2.5, 128))
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    time(date, size: size)
                    Spacer(minLength: 10)
                    if let forecast {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(forecast.temp(forecast.current.temperature))
                                .font(.system(size: max(20, size * 0.27), weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                            Text(WeatherCode.describe(forecast.current.code))
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textSecondary)
                        }
                        .lineLimit(1)
                        .accessibilityElement(children: .combine)
                    }
                }
                if dateLine {
                    Text(date, format: .dateTime.weekday(.wide).month(.wide).day())
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .padding(.top, 4)
                }
                Spacer(minLength: events.isEmpty ? 0 : 8)
                VStack(spacing: 8) {
                    ForEach(events) { event in
                        EventChip(event: event, now: date)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .padding(.horizontal, 4)
    }

    /// The time, light and large, with AM or PM after it on a 12-hour clock.
    private func time(_ date: Date, size: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: size * 0.08) {
            Text((settings.uses24Hour ? Self.time24 : Self.time12).string(from: date))
                .font(.system(size: size, weight: .light))
                .tracking(-size * 0.025)
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
            if !settings.uses24Hour {
                Text(Self.period.string(from: date))
                    .font(.system(size: max(12, size * 0.21)))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }

    // MARK: data

    /// The current weather from a Weather widget on any board, if one has a forecast cached. Nothing
    /// is fetched here: the Weather widget keeps it fresh.
    private var weather: Forecast? {
        for board in app.layout.boards {
            for tile in board.tiles where tile.kind == WeatherPanel.spec.kind {
                let place: WeatherPlace?
                if let lat = tile.config["lat"].flatMap(Double.init), let lon = tile.config["lon"].flatMap(Double.init) {
                    place = WeatherPlace(name: tile.config["place"] ?? "", latitude: lat, longitude: lon)
                } else {
                    place = LaunchOptions.demoPlanner ? WeatherDemo.place : nil
                }
                guard let place else { continue }
                if let forecast = WeatherStore.shared.forecasts[place.key] { return forecast }
                if LaunchOptions.demoPlanner { return WeatherDemo.forecast(fahrenheit: WeatherStore.fahrenheit) }
            }
        }
        return nil
    }

    /// The next events with a time that haven't started yet, from every calendar.
    private func upcoming(after now: Date, limit: Int) -> [PlannerEvent] {
        guard planner.calendarAccess == .allowed else { return [] }
        return Array(planner.events.filter { !$0.allDay && $0.start > now }.prefix(limit))
    }
}

/// "● Design review at 5:30 PM ··· in 38 min", on a faint chip.
private struct EventChip: View {
    let event: PlannerEvent
    let now: Date
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        HStack(spacing: 8) {
            Circle().fill(event.color).frame(width: 6, height: 6)
            Text("\(event.title) at \(PlannerFormat.time(event.start))")
                .font(.system(size: 12.5))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(Self.countdown(to: event.start, from: now))
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .layoutPriority(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(shape.fill(theme.controlFillTertiary))
        .overlay(shape.strokeBorder(theme.controlEdge, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// "in 38 min", "in 3 h", or the day for anything after today.
    static func countdown(to start: Date, from now: Date) -> String {
        let minutes = Int(start.timeIntervalSince(now) / 60)
        if minutes < 60 { return "in \(max(minutes, 1)) min" }
        if Calendar.current.isDate(start, inSameDayAs: now) { return "in \(minutes / 60) h" }
        return PlannerFormat.day(start, now: now)
    }
}

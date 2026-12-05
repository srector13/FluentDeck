import CoreLocation
import Observation
import SwiftUI

/// The weather where you are, from Open-Meteo (free, no account). The place is one you search for,
/// or the iPad's location. Runs on the iPad, so it works without the PC.
struct WeatherPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "weather",
        title: "Weather",
        summary: "Current conditions, the hours and days ahead, sunrise and sunset, and air quality, for a place you choose or where the iPad is. Forecasts from Open-Meteo.",
        symbol: "cloud.sun",
        sizes: [.small, .medium, .large, .tall, .wide],
        defaultSize: .medium,
        menu: { ctx in
            [.action("Choose Location…", symbol: "magnifyingglass") { WeatherPanel.chooseLocation(ctx) },
             .action("Use Current Location", symbol: "location") { WeatherPanel.useCurrentLocation(ctx) }]
        },
        view: { AnyView(WeatherPanel(ctx: $0)) },
        subtitle: { WeatherPanel.place(for: $0)?.name },
        accessory: { AnyView(WeatherTabs(ctx: $0)) })

    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings
    @State private var store = WeatherStore.shared

    /// The light blue of rain chances, as in the mockup.
    static let rainBlue = Color(hex: "#60A5FA")

    /// The place chosen for this widget (or the stand-in one for screenshots).
    static func place(for ctx: PanelContext) -> WeatherPlace? {
        if let lat = ctx.config["lat"].flatMap(Double.init), let lon = ctx.config["lon"].flatMap(Double.init) {
            return WeatherPlace(name: ctx.config["place"] ?? "", latitude: lat, longitude: lon)
        }
        return LaunchOptions.demoPlanner ? WeatherDemo.place : nil
    }

    /// The sizes roomy enough to switch between today and the week.
    static func showsTabs(_ size: TileSize) -> Bool { [.large, .tall, .wide, .huge].contains(size) }

    /// The widget shows the week instead of today.
    static func showsWeek(_ ctx: PanelContext) -> Bool { ctx.config["view"] == "week" }

    var body: some View {
        if let place = Self.place(for: ctx) {
            Group {
                if let f = store.forecasts[place.key] {
                    layout(f)
                } else if let error = store.errors[place.key] {
                    PanelEmptyState(symbol: "exclamationmark.icloud", text: error)
                } else {
                    Spinner().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .task(id: place.key) {
                while !Task.isCancelled {
                    await store.load(place)
                    try? await Task.sleep(nanoseconds: 15 * 60 * 1_000_000_000)
                }
            }
        } else {
            VStack(spacing: 10) {
                PanelEmptyState(symbol: "cloud.sun", text: "Where should the weather be for?").frame(maxHeight: 70)
                HStack(spacing: 8) {
                    Button("Search…") { Self.chooseLocation(ctx) }.buttonStyle(PillButtonStyle(compact: true))
                    Button { Self.useCurrentLocation(ctx) } label: { Label("Here", systemImage: "location.fill") }
                        .buttonStyle(PillButtonStyle(kind: .accent, compact: true))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func layout(_ f: Forecast) -> some View {
        let week = Self.showsWeek(ctx)
        switch ctx.size {
        case .small:
            small(f)
        case .medium, .banner:
            medium(f)
        case .large:
            if week { weekList(f, days: Array(f.days.prefix(6))) } else { largeDay(f) }
        case .tall:
            if week { tallWeek(f) } else { tallDay(f) }
        case .wide, .huge:
            if week { wideWeek(f) } else { wideDay(f) }
        }
    }

    // MARK: small and medium

    private func small(_ f: Forecast) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            WeatherIcon(code: f.current.code, isDay: f.current.isDay, size: 34)
            Spacer(minLength: 0)
            Text(f.temp(f.current.temperature))
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(f.highLow ?? WeatherCode.describe(f.current.code))
                .font(AppFont.caption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ f: Forecast) -> some View {
        // With room, the next few hours sit on the right; otherwise just now.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                mediumNow(f)
                Spacer(minLength: 12)
                hourly(f, count: 4, icon: 20, columnWidth: 44)
            }
            HStack(spacing: 14) {
                mediumNow(f)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func mediumNow(_ f: Forecast) -> some View {
        HStack(spacing: 12) {
            WeatherIcon(code: f.current.code, isDay: f.current.isDay, size: 44)
                .frame(width: 56)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.temp(f.current.temperature))
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(WeatherCode.describe(f.current.code))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                if let highLow = f.highLow {
                    Text(highLow).font(AppFont.caption).foregroundStyle(theme.textSecondary).lineLimit(1)
                }
            }
            .fixedSize()
        }
    }

    // MARK: today

    /// The tall card: everything about today, spaced out to fill it. Drops the lower sections
    /// when a board's cells are shorter than usual.
    private func tallDay(_ f: Forecast) -> some View {
        ViewThatFits(in: .vertical) {
            daySections(f, icon: 76, temp: 64, sun: true, hours: true, days: 4)
            daySections(f, icon: 64, temp: 56, sun: true, hours: true, days: 2)
            daySections(f, icon: 64, temp: 56, sun: false, hours: true, days: 0)
            daySections(f, icon: 56, temp: 48, sun: false, hours: false, days: 0)
        }
    }

    private func largeDay(_ f: Forecast) -> some View {
        ViewThatFits(in: .vertical) {
            daySections(f, icon: 62, temp: 56, sun: true, hours: true, days: 0)
            daySections(f, icon: 62, temp: 56, sun: false, hours: true, days: 0)
            daySections(f, icon: 52, temp: 48, sun: false, hours: false, days: 0)
        }
    }

    private func daySections(_ f: Forecast, icon: CGFloat, temp: CGFloat, sun: Bool, hours: Bool, days: Int) -> some View {
        let today = f.days.first
        let upcoming = f.upcomingHours(5)
        let ahead = Array(f.days.dropFirst().prefix(days))
        return VStack(alignment: .leading, spacing: 0) {
            hero(f, icon: icon, temp: temp)
            Spacer(minLength: 12)
            stats(f)
            if sun, let rise = today?.sunrise, let fall = today?.sunset {
                Spacer(minLength: 12)
                sunRow(f, rise: rise, fall: fall)
            }
            if hours && !upcoming.isEmpty {
                Spacer(minLength: 12)
                hourly(f, count: 5, icon: 22)
            }
            if !ahead.isEmpty {
                Spacer(minLength: 12)
                VStack(spacing: 2) {
                    let range = Forecast.range(of: f.days)
                    ForEach(ahead) { day in
                        dayRow(f, day, range: range, roomy: false).frame(height: 34)
                    }
                }
                .padding(.top, 8)
                .overlay(alignment: .top) { hairline }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// The big icon, the temperature and the condition, and how it feels with today's range.
    private func hero(_ f: Forecast, icon: CGFloat, temp: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 16) {
            WeatherIcon(code: f.current.code, isDay: f.current.isDay, size: icon)
                .frame(width: icon * 1.2, height: icon)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(f.temp(f.current.temperature))
                        .font(.system(size: temp, weight: .light))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                    Text(WeatherCode.describe(f.current.code))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                if let feels = f.feelsLine {
                    Text(feels)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    /// Humidity, wind and rain; UV, air quality and visibility. Hairlines above and below.
    private func stats(_ f: Forecast) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                stat("Humidity", f.humidityText)
                stat("Wind", f.windText)
                stat("Rain", f.rainText)
            }
            HStack(spacing: 0) {
                stat("UV index", f.uvText)
                stat("Air quality", f.airText)
                stat("Visibility", f.visibilityText)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { hairline }
        .overlay(alignment: .bottom) { hairline }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var hairline: some View {
        Rectangle().fill(theme.divider).frame(height: 1)
    }

    /// Sunrise ➝ sunset as an arc, the sun along it by the time of day.
    private func sunRow(_ f: Forecast, rise: Date, fall: Date) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            sunEnd("Sunrise", f.time(rise, settings.uses24Hour ? "HH:mm" : "h:mm"))
            SunArc(sunrise: rise, sunset: fall, now: .now)
                .frame(height: 50)
                .frame(maxWidth: .infinity)
            sunEnd("Sunset", f.time(fall, settings.uses24Hour ? "HH:mm" : "h:mm"))
        }
        .accessibilityElement(children: .combine)
    }

    private func sunEnd(_ label: String, _ time: String) -> some View {
        VStack(spacing: 1) {
            Text(label).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
            Text(time).font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.textPrimary).monospacedDigit()
        }
        .fixedSize()
    }

    /// The next few hours: time, icon, temperature and the chance of rain. With `columnWidth`, each
    /// hour has a fixed width (so the medium size can tell whether it fits).
    private func hourly(_ f: Forecast, count: Int, icon: CGFloat, columnWidth: CGFloat? = nil) -> some View {
        let hours = f.upcomingHours(count)
        return HStack(spacing: 4) {
            ForEach(Array(hours.enumerated()), id: \.element.id) { i, hour in
                VStack(spacing: 6) {
                    Text(i == 0 ? "Now" : f.time(hour.date, settings.uses24Hour ? "HH:mm" : "h a"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    WeatherIcon(code: hour.code, isDay: hour.isDay, size: icon)
                        .frame(height: icon + 4)
                    Text(f.temp(hour.temperature))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text(hour.precipitation.map { "\(Int($0.rounded()))%" } ?? " ")
                        .font(.system(size: 11))
                        .foregroundStyle(Self.rainBlue)
                }
                .frame(width: columnWidth)
                .frame(maxWidth: columnWidth == nil ? CGFloat.infinity : nil)
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: the week

    /// One day: name, icon, (roomy: chance of rain), low, its span against the week's, high.
    private func dayRow(_ f: Forecast, _ day: Forecast.Day, range: ClosedRange<Double>, roomy: Bool) -> some View {
        HStack(spacing: 10) {
            Text(day.isToday ? "Today" : day.weekday)
                .font(.system(size: roomy ? 15 : 13.5, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .frame(width: roomy ? 56 : 44, alignment: .leading)
            WeatherIcon(code: day.code, isDay: true, size: roomy ? 20 : 16)
                .frame(width: roomy ? 30 : 24)
            if roomy {
                Text(day.precipitation.map { $0 >= 10 ? "\(Int($0.rounded()))%" : "" } ?? "")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Self.rainBlue)
                    .frame(width: 34, alignment: .leading)
            }
            Text(f.temp(day.low))
                .font(.system(size: roomy ? 15 : 13.5))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 34, alignment: .trailing)
            TempBar(low: day.low, high: day.high, range: range)
            Text(f.temp(day.high))
                .font(.system(size: roomy ? 15 : 13.5, weight: roomy ? .semibold : .regular))
                .foregroundStyle(theme.textPrimary)
                .frame(width: 34, alignment: .leading)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    /// Six days, each row taking an equal share of the height.
    private func weekList(_ f: Forecast, days: [Forecast.Day]) -> some View {
        let range = Forecast.range(of: days)
        return VStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.id) { i, day in
                dayRow(f, day, range: range, roomy: true)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .top) { if i > 0 { hairline } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tallWeek(_ f: Forecast) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            hero(f, icon: 50, temp: 48)
            Rectangle().fill(theme.divider).frame(height: 1)
            weekList(f, days: Array(f.days.prefix(6)))
        }
    }

    // MARK: wide

    private func wideDay(_ f: Forecast) -> some View {
        let today = f.days.first
        let ahead = Array(f.days.dropFirst().prefix(4))
        return HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                hero(f, icon: 64, temp: 64)
                Spacer(minLength: 12)
                stats(f)
                if let rise = today?.sunrise, let fall = today?.sunset {
                    Spacer(minLength: 12)
                    sunRow(f, rise: rise, fall: fall)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Rectangle().fill(theme.divider).frame(width: 1)
            VStack(spacing: 0) {
                hourly(f, count: 6, icon: 22)
                Spacer(minLength: 12)
                VStack(spacing: 2) {
                    let range = Forecast.range(of: f.days)
                    ForEach(ahead) { day in
                        dayRow(f, day, range: range, roomy: false).frame(height: 34)
                    }
                }
                .padding(.top, 8)
                .overlay(alignment: .top) { hairline }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func wideWeek(_ f: Forecast) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                WeatherIcon(code: f.current.code, isDay: f.current.isDay, size: 56)
                    .frame(height: 60)
                Text(f.temp(f.current.temperature))
                    .font(AppFont.display)
                    .foregroundStyle(theme.textPrimary)
                Text(WeatherCode.describe(f.current.code))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                if let feels = f.feelsLine {
                    Text(feels).font(AppFont.caption).foregroundStyle(theme.textSecondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: 200, alignment: .leading)
            Rectangle().fill(theme.divider).frame(width: 1)
            HStack(spacing: 0) {
                ForEach(f.days.prefix(6)) { day in
                    VStack(spacing: 0) {
                        Text(day.isToday ? "Today" : day.weekday)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        Text(day.date.formatted(.dateTime.day().month(.abbreviated)))
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.top, 2)
                        Spacer(minLength: 8)
                        WeatherIcon(code: day.code, isDay: true, size: 30).frame(height: 36)
                        Spacer(minLength: 8)
                        Text(f.temp(day.high))
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        Text(f.temp(day.low))
                            .font(.system(size: 15))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.top, 2)
                        Spacer(minLength: 8)
                        Text(day.precipitation.map { "\(Int($0.rounded()))%" } ?? " ")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Self.rainBlue)
                    }
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: choosing a place

    static func chooseLocation(_ ctx: PanelContext) {
        ctx.overlays.present { WeatherSearchDialog(ctx: ctx) }
    }

    static func useCurrentLocation(_ ctx: PanelContext) {
        Task { @MainActor in
            do {
                let place = try await LocationOnce.current()
                ctx.updateConfig("lat", String(place.latitude))
                ctx.updateConfig("lon", String(place.longitude))
                ctx.updateConfig("place", place.name)
                ctx.updateConfig("auto", "1")
            } catch {
                ctx.connection.report(HostError.action((error as? LocalizedError)?.errorDescription ?? "Couldn't find where the iPad is."))
            }
        }
    }
}

/// Day / Week in the header, for the sizes that have room for both.
private struct WeatherTabs: View {
    let ctx: PanelContext

    var body: some View {
        if WeatherPanel.showsTabs(ctx.size), WeatherPanel.place(for: ctx) != nil {
            PivotTabs(items: [PivotTabs<String>.Item(id: "day", title: "Day"), PivotTabs<String>.Item(id: "week", title: "Week")],
                      selection: Binding(get: { WeatherPanel.showsWeek(ctx) ? "week" : "day" },
                                         set: { ctx.updateConfig("view", $0) }),
                      compact: true)
        }
    }
}

/// The sun's path from sunrise to sunset, with the sun where it is now. Before sunrise and after
/// sunset it waits, dimmed, at the end of the arc.
private struct SunArc: View {
    let sunrise: Date
    let sunset: Date
    let now: Date
    private let amber = Color(hex: "#FBBF24")

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let start = CGPoint(x: 4, y: h - 3)
            let end = CGPoint(x: w - 4, y: h - 3)
            // The control point puts the top of the arc about 6 pt below the top edge.
            let control = CGPoint(x: w / 2, y: 15 - h)
            let length = max(1, sunset.timeIntervalSince(sunrise))
            let t = min(max(now.timeIntervalSince(sunrise) / length, 0), 1)
            let up = now >= sunrise && now <= sunset
            let sun = CGPoint(x: Self.bezier(t, start.x, control.x, end.x), y: Self.bezier(t, start.y, control.y, end.y))
            ZStack {
                Path { p in
                    p.move(to: start)
                    p.addQuadCurve(to: end, control: control)
                }
                .stroke(amber.opacity(0.7), lineWidth: 1.6)
                Circle()
                    .fill(amber)
                    .frame(width: 10, height: 10)
                    .shadow(color: amber.opacity(up ? 0.7 : 0), radius: 6)
                    .opacity(up ? 1 : 0.35)
                    .position(sun)
            }
        }
        .accessibilityHidden(true)
    }

    private static func bezier(_ t: Double, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat) -> CGFloat {
        let u = 1 - t
        return CGFloat(u * u) * a + CGFloat(2 * u * t) * b + CGFloat(t * t) * c
    }
}

/// A day's low-to-high span against the whole week's, as in the Weather app.
private struct TempBar: View {
    let low: Double
    let high: Double
    let range: ClosedRange<Double>
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            let span = max(1, range.upperBound - range.lowerBound)
            let x0 = (low - range.lowerBound) / span * g.size.width
            let x1 = (high - range.lowerBound) / span * g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: "#60A5FA"), Color(hex: "#FBBF24"), Color(hex: "#F97316")], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, x1 - x0))
                    .offset(x: x0)
            }
        }
        .frame(height: 4)
    }
}

struct WeatherIcon: View {
    let code: Int
    let isDay: Bool
    var size: CGFloat

    var body: some View {
        Image(systemName: WeatherCode.symbol(code, isDay: isDay))
            .symbolRenderingMode(.multicolor)
            .font(.system(size: size))
            .accessibilityLabel(WeatherCode.describe(code))
    }
}

// MARK: - Data

struct WeatherPlace: Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    var key: String { String(format: "%.3f,%.3f", latitude, longitude) }
}

struct Forecast: Equatable {
    struct Now: Equatable {
        var temperature: Double
        var code: Int
        var isDay: Bool
        // Missing from older or partial responses, so each is optional.
        var feelsLike: Double? = nil
        /// Percent.
        var humidity: Double? = nil
        /// mph with Fahrenheit, km/h with Celsius.
        var windSpeed: Double? = nil
        /// Degrees the wind blows from.
        var windDirection: Double? = nil
        var uvIndex: Double? = nil
        /// Metres.
        var visibility: Double? = nil
    }
    struct Hour: Equatable, Identifiable {
        var date: Date
        var temperature: Double
        var code: Int
        var isDay: Bool
        /// Chance of rain, percent.
        var precipitation: Double?
        var id: Date { date }
    }
    struct Day: Equatable, Identifiable {
        var date: Date
        var code: Int
        var high: Double
        var low: Double
        var sunrise: Date? = nil
        var sunset: Date? = nil
        /// Highest chance of rain in the day, percent.
        var precipitation: Double? = nil
        var id: Date { date }
        var weekday: String { date.formatted(.dateTime.weekday(.abbreviated)) }
        var isToday: Bool { Calendar.current.isDateInToday(date) }
    }
    var current: Now
    var days: [Day]
    var fahrenheit: Bool
    /// The coming hours, starting with the one under way.
    var hours: [Hour] = []
    /// US AQI; nil when the air-quality service didn't answer.
    var airQuality: Int? = nil
    /// The place's own time zone, for its sunrise, sunset and hours.
    var timeZone: TimeZone? = nil

    func temp(_ value: Double) -> String { "\(Int(value.rounded()))°" }

    var weekRange: ClosedRange<Double> { Self.range(of: Array(days.prefix(5))) }

    /// The lowest low to the highest high of these days, for their bars.
    static func range(of days: [Day]) -> ClosedRange<Double> {
        let lo = days.map(\.low).min() ?? 0, hi = days.map(\.high).max() ?? 1
        return lo...max(hi, lo + 1)
    }

    /// The hour under way and the ones after it.
    func upcomingHours(_ count: Int, from now: Date = .now) -> [Hour] {
        Array(hours.filter { $0.date.addingTimeInterval(3600) > now }.prefix(count))
    }

    /// A time at the place: "7:41", "6 PM", "18:00".
    func time(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.timeZone = timeZone ?? .current
        return formatter.string(from: date)
    }

    // MARK: details as shown

    /// "H 54° L 43°".
    var highLow: String? {
        days.first.map { "H \(temp($0.high)) L \(temp($0.low))" }
    }

    /// "Feels 48° · H 54° L 43°".
    var feelsLine: String? {
        let parts = [current.feelsLike.map { "Feels \(temp($0))" }, highLow].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var humidityText: String { current.humidity.map { "\(Int($0.rounded()))%" } ?? "—" }

    /// "9 mph SW".
    var windText: String {
        guard let speed = current.windSpeed else { return "—" }
        let direction = current.windDirection.map { " " + Self.compass($0) } ?? ""
        return "\(Int(speed.rounded())) \(fahrenheit ? "mph" : "km/h")\(direction)"
    }

    var rainText: String { days.first?.precipitation.map { "\(Int($0.rounded()))%" } ?? "—" }

    /// "1 Low".
    var uvText: String {
        guard let uv = current.uvIndex else { return "—" }
        let level: String
        switch uv {
        case ..<3: level = "Low"
        case ..<6: level = "Moderate"
        case ..<8: level = "High"
        case ..<11: level = "Very high"
        default: level = "Extreme"
        }
        return "\(Int(uv.rounded())) \(level)"
    }

    /// "24 Good", by the US AQI's bands.
    var airText: String {
        guard let aqi = airQuality else { return "—" }
        let level: String
        switch aqi {
        case ..<51: level = "Good"
        case ..<101: level = "Moderate"
        case ..<151: level = "Unhealthy for some"
        case ..<201: level = "Unhealthy"
        case ..<301: level = "Very unhealthy"
        default: level = "Hazardous"
        }
        return "\(aqi) \(level)"
    }

    /// "10 mi" or "16 km"; Open-Meteo reports metres.
    var visibilityText: String {
        guard let metres = current.visibility else { return "—" }
        let value = fahrenheit ? metres / 1609.344 : metres / 1000
        let unit = fahrenheit ? "mi" : "km"
        return value < 10 ? String(format: "%.1f %@", value, unit).replacingOccurrences(of: ".0 ", with: " ") : "\(Int(value.rounded())) \(unit)"
    }

    /// "SW" for a wind from 225°.
    static func compass(_ degrees: Double) -> String {
        let points = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int(((degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) + 22.5) / 45) % 8
        return points[index]
    }
}

/// Fetches and caches forecasts, refreshed at most every 15 minutes per place.
@MainActor
@Observable
final class WeatherStore {
    static let shared = WeatherStore()

    private(set) var forecasts: [String: Forecast] = [:]
    private(set) var errors: [String: String] = [:]
    @ObservationIgnored private var fetchedAt: [String: Date] = [:]

    static var fahrenheit: Bool { Locale.current.measurementSystem == .us }

    func load(_ place: WeatherPlace) async {
        if let at = fetchedAt[place.key], Date.now.timeIntervalSince(at) < 14 * 60, forecasts[place.key] != nil { return }
        if LaunchOptions.demoPlanner {
            forecasts[place.key] = WeatherDemo.forecast(fahrenheit: Self.fahrenheit)
            return
        }
        let fahrenheit = Self.fahrenheit
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        parts.queryItems = [
            .init(name: "latitude", value: String(place.latitude)),
            .init(name: "longitude", value: String(place.longitude)),
            .init(name: "current", value: "temperature_2m,weather_code,is_day,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,uv_index,visibility"),
            .init(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability,is_day"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max"),
            .init(name: "timezone", value: "auto"),
            .init(name: "forecast_days", value: "6"),
            .init(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
            .init(name: "wind_speed_unit", value: fahrenheit ? "mph" : "kmh"),
        ]
        // Air quality comes from a separate service; the forecast doesn't wait on it failing.
        async let air = Self.airQuality(place)
        do {
            let (data, response) = try await URLSession.shared.data(from: parts.url!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            var forecast = try Self.decode(data, fahrenheit: fahrenheit)
            forecast.airQuality = await air
            forecasts[place.key] = forecast
            errors[place.key] = nil
            fetchedAt[place.key] = .now
        } catch {
            if forecasts[place.key] == nil { errors[place.key] = "Couldn't get the weather. Check the iPad's internet connection." }
        }
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            var temperature_2m: Double
            var weather_code: Int
            var is_day: Int
            var apparent_temperature: Double?
            var relative_humidity_2m: Double?
            var wind_speed_10m: Double?
            var wind_direction_10m: Double?
            var uv_index: Double?
            var visibility: Double?
        }
        struct Hourly: Decodable {
            var time: [String]
            var temperature_2m: [Double?]?
            var weather_code: [Int?]?
            var precipitation_probability: [Double?]?
            var is_day: [Int?]?
        }
        struct Daily: Decodable {
            var time: [String]
            var weather_code: [Int?]
            var temperature_2m_max: [Double?]
            var temperature_2m_min: [Double?]
            var sunrise: [String?]?
            var sunset: [String?]?
            var precipitation_probability_max: [Double?]?
        }
        var current: Current
        var daily: Daily
        var hourly: Hourly?
        /// The place's offset from UTC; times in the response are the place's local times.
        var utc_offset_seconds: Int?
    }

    static func decode(_ data: Data, fahrenheit: Bool, now: Date = .now) throws -> Forecast {
        let r = try JSONDecoder().decode(Response.self, from: data)
        let zone = r.utc_offset_seconds.flatMap { TimeZone(secondsFromGMT: $0) } ?? .current
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        day.locale = Locale(identifier: "en_US_POSIX")
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd'T'HH:mm"
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = zone

        /// The i-th value of an array that may be missing, short, or hold nulls.
        func at<T>(_ values: [T?]?, _ i: Int) -> T? {
            guard let values, values.indices.contains(i) else { return nil }
            return values[i]
        }

        let days = r.daily.time.indices.compactMap { i -> Forecast.Day? in
            guard let date = day.date(from: r.daily.time[i]), let code = at(r.daily.weather_code, i),
                  let high = at(r.daily.temperature_2m_max, i), let low = at(r.daily.temperature_2m_min, i) else { return nil }
            return Forecast.Day(date: date, code: code, high: high, low: low,
                                sunrise: at(r.daily.sunrise, i).flatMap { stamp.date(from: $0) },
                                sunset: at(r.daily.sunset, i).flatMap { stamp.date(from: $0) },
                                precipitation: at(r.daily.precipitation_probability_max, i))
        }

        // Keep a day's worth from the hour under way; the widget drops hours as they pass.
        var hours: [Forecast.Hour] = []
        if let h = r.hourly {
            for i in h.time.indices {
                guard let date = stamp.date(from: h.time[i]), date.addingTimeInterval(3600) > now,
                      let temperature = at(h.temperature_2m, i), let code = at(h.weather_code, i) else { continue }
                hours.append(Forecast.Hour(date: date, temperature: temperature, code: code,
                                           isDay: (at(h.is_day, i) ?? 1) == 1, precipitation: at(h.precipitation_probability, i)))
                if hours.count == 24 { break }
            }
        }

        let c = r.current
        let conditions = Forecast.Now(temperature: c.temperature_2m, code: c.weather_code, isDay: c.is_day == 1,
                               feelsLike: c.apparent_temperature, humidity: c.relative_humidity_2m,
                               windSpeed: c.wind_speed_10m, windDirection: c.wind_direction_10m,
                               uvIndex: c.uv_index, visibility: c.visibility)
        return Forecast(current: conditions, days: days, fahrenheit: fahrenheit, hours: hours, timeZone: zone)
    }

    private struct AirResponse: Decodable {
        struct Current: Decodable { var us_aqi: Double? }
        var current: Current?
    }

    /// The US AQI now, or nil if the air-quality service doesn't answer.
    nonisolated private static func airQuality(_ place: WeatherPlace) async -> Int? {
        var parts = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")!
        parts.queryItems = [
            .init(name: "latitude", value: String(place.latitude)),
            .init(name: "longitude", value: String(place.longitude)),
            .init(name: "current", value: "us_aqi"),
        ]
        guard let url = parts.url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(AirResponse.self, from: data),
              let aqi = decoded.current?.us_aqi else { return nil }
        return Int(aqi.rounded())
    }
}

/// WMO weather codes, as Open-Meteo reports them.
enum WeatherCode {
    static func symbol(_ code: Int, isDay: Bool) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55: return "cloud.drizzle.fill"
        case 56, 57, 66, 67: return "cloud.sleet.fill"
        case 61, 63: return "cloud.rain.fill"
        case 65: return "cloud.heavyrain.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 80, 81: return isDay ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 82: return "cloud.heavyrain.fill"
        case 95: return "cloud.bolt.fill"
        case 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func describe(_ code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly Clear"
        case 2: return "Partly Cloudy"
        case 3: return "Cloudy"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 56, 57: return "Freezing Drizzle"
        case 61, 63: return "Rain"
        case 65: return "Heavy Rain"
        case 66, 67: return "Freezing Rain"
        case 71, 73, 75, 77: return "Snow"
        case 80, 81, 82: return "Showers"
        case 85, 86: return "Snow Showers"
        case 95: return "Thunderstorms"
        case 96, 99: return "Hail"
        default: return "—"
        }
    }
}

/// Stand-in weather for screenshots and tests: nothing is fetched and no location is asked for.
enum WeatherDemo {
    static let place = WeatherPlace(name: "Seattle", latitude: 47.606, longitude: -122.332)

    static func forecast(fahrenheit: Bool) -> Forecast {
        func t(_ f: Double) -> Double { fahrenheit ? f : (f - 32) * 5 / 9 }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
            calendar.date(byAdding: DateComponents(day: day, hour: hour, minute: minute), to: today)!
        }
        // Code, high, low, chance of rain.
        let days: [(Int, Double, Double, Double)] = [(2, 54, 43, 20), (61, 51, 44, 70), (3, 49, 41, 30), (80, 52, 42, 40), (1, 56, 40, 10), (0, 58, 41, 0)]
        // From the hour under way: code, temperature, chance of rain.
        let hourly: [(Int, Double, Double)] = [(2, 51, 10), (3, 49, 15), (61, 48, 55), (61, 47, 60), (3, 46, 30), (3, 45, 20), (2, 45, 10), (2, 44, 5)]
        let thisHour = calendar.dateInterval(of: .hour, for: .now)?.start ?? .now
        return Forecast(
            current: .init(temperature: t(51), code: 2, isDay: true, feelsLike: t(48), humidity: 78,
                           windSpeed: fahrenheit ? 9 : 14, windDirection: 225, uvIndex: 1, visibility: 16_093),
            days: days.enumerated().map { i, d in
                Forecast.Day(date: calendar.date(byAdding: .day, value: i, to: today)!, code: d.0, high: t(d.1), low: t(d.2),
                             sunrise: at(i, 7, 41 + i), sunset: at(i, 16, 19 - i), precipitation: d.3)
            },
            fahrenheit: fahrenheit,
            hours: hourly.enumerated().map { i, h in
                let date = thisHour.addingTimeInterval(Double(i) * 3600)
                let hour = calendar.component(.hour, from: date)
                return Forecast.Hour(date: date, temperature: t(h.1), code: h.0, isDay: hour >= 8 && hour < 16, precipitation: h.2)
            },
            airQuality: 24)
    }
}

// MARK: - Choosing a place

/// Searches Open-Meteo's place names.
private struct WeatherSearchDialog: View {
    let ctx: PanelContext
    @Environment(\.theme) private var theme
    @State private var query = ""
    @State private var results: [Result] = []
    @State private var searching = false

    struct Result: Decodable, Identifiable {
        var name: String
        var latitude: Double
        var longitude: Double
        var country: String?
        var admin1: String?
        var id: String { "\(latitude),\(longitude)" }
        var detail: String { [admin1, country].compactMap { $0 }.joined(separator: ", ") }
    }

    var body: some View {
        DialogSheet(title: "Weather Location",
                    cancel: DialogAction("Cancel") { ctx.overlays.dismissDialog() },
                    confirm: DialogAction("Use Current Location") {
                        ctx.overlays.dismissDialog()
                        WeatherPanel.useCurrentLocation(ctx)
                    }) {
            TextBox(placeholder: "City or town", text: $query)
            if searching {
                Spinner(size: 18).frame(maxWidth: .infinity, minHeight: 44)
            }
            VStack(spacing: 2) {
                ForEach(results.prefix(6)) { r in
                    Button { choose(r) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.name).font(AppFont.body).foregroundStyle(theme.textPrimary)
                            if !r.detail.isEmpty { Text(r.detail).font(AppFont.caption).foregroundStyle(theme.textSecondary) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .padding(.horizontal, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(DimOnPress())
                }
            }
            Text("Forecasts come from Open-Meteo. The place you pick is sent to it to look up the weather.")
                .font(AppFont.caption).foregroundStyle(theme.textSecondary)
        }
        .task(id: query) {
            let term = query.trimmingCharacters(in: .whitespaces)
            guard term.count >= 2 else { results = []; return }
            try? await Task.sleep(nanoseconds: 350_000_000) // wait for typing to pause
            guard !Task.isCancelled else { return }
            await search(term)
        }
    }

    private struct Response: Decodable { var results: [Result]? }

    private func search(_ term: String) async {
        var parts = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        parts.queryItems = [.init(name: "name", value: term), .init(name: "count", value: "6"),
                            .init(name: "language", value: Locale.current.language.languageCode?.identifier ?? "en")]
        searching = true
        defer { searching = false }
        guard let (data, _) = try? await URLSession.shared.data(from: parts.url!),
              let decoded = try? JSONDecoder().decode(Response.self, from: data) else { return }
        results = decoded.results ?? []
    }

    private func choose(_ r: Result) {
        ctx.updateConfig("lat", String(r.latitude))
        ctx.updateConfig("lon", String(r.longitude))
        ctx.updateConfig("place", r.name)
        ctx.updateConfig("auto", nil)
        ctx.overlays.dismissDialog()
    }
}

/// One fix of the iPad's location, and the town it's in.
@MainActor
final class LocationOnce: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?
    private static var active: LocationOnce?

    struct Denied: LocalizedError {
        var errorDescription: String? { "FluentDeck can't use the iPad's location. Allow it in Settings › FluentDeck › Location, or search for a place instead." }
    }

    static func current() async throws -> WeatherPlace {
        let finder = LocationOnce()
        active = finder
        defer { active = nil }
        let location = try await finder.locate()
        let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first
        return WeatherPlace(name: placemark?.locality ?? placemark?.name ?? "Current Location",
                            latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
    }

    private func locate() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            manager.delegate = self
            manager.desiredAccuracy = kCLLocationAccuracyKilometer
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(.failure(Denied()))
            default: manager.requestLocation()
            }
        }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            case .denied, .restricted: self.finish(.failure(Denied()))
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in if let l = locations.last { self.finish(.success(l)) } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(.failure(error)) }
    }
}

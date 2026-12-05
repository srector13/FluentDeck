import AudioToolbox
import SwiftUI
import UIKit

/// A countdown on the iPad, with a Pomodoro mode that follows each focus session with a short
/// break. Its state lives in the widget's settings, so it keeps counting across launches.
struct TimerPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "timer",
        title: "Focus timer",
        summary: "A countdown with quick lengths, and a Pomodoro mode: 25 minutes of focus, then a 5-minute break. Runs on the iPad.",
        symbol: "timer",
        sizes: [.small, .medium, .large],
        defaultSize: .large,
        defaultConfig: ["minutes": "25"],
        menu: { ctx in TimerPanel.menu(ctx) },
        view: { AnyView(TimerPanel(ctx: $0)) },
        subtitle: { TimerModel($0).pomodoro ? "Pomodoro" : nil })

    static let presets = [5, 10, 15, 25, 45, 60]
    /// The lengths offered as chips under the large ring.
    static let chips = [5, 15, 25, 45]
    static let breakMinutes = 5
    /// Focus sessions in a Pomodoro round.
    static let sessions = 4

    static func menu(_ ctx: PanelContext) -> [ActionItem] {
        let timer = TimerModel(ctx)
        var items: [ActionItem] = [.header("Length")]
        items += presets.map { m in
            ActionItem.action("\(m) minutes", checked: timer.minutes == m) { timer.setMinutes(m) }
        }
        items.append(.separator)
        items.append(.action("Pomodoro: focus, then a \(breakMinutes)-minute break", checked: timer.pomodoro) { timer.setPomodoro(!timer.pomodoro) })
        return items
    }

    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings

    private static let time12: DateFormatter = formatter("h:mm")
    private static let time24: DateFormatter = formatter("HH:mm")

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter
    }

    var body: some View {
        let timer = TimerModel(ctx)
        TimelineView(.periodic(from: .now, by: timer.running ? 0.5 : 3600)) { context in
            let left = timer.remaining(at: context.date)
            let progress = timer.length > 0 ? left / timer.length : 0
            Group {
                switch ctx.size {
                case .small: small(timer, left: left, progress: progress)
                case .medium, .banner: medium(timer, left: left, progress: progress)
                default: large(timer, left: left, progress: progress)
                }
            }
        }
        .task(id: timer.endsAt) {
            guard let end = timer.endsAt else { return }
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            guard !Task.isCancelled, TimerModel(ctx).endsAt == end else { return }
            // Ring only if it ended just now, not while the app was closed long ago.
            TimerModel(ctx).finish(alert: end.timeIntervalSinceNow > -60)
        }
    }

    // MARK: sizes

    /// The whole card is the ring; tap it to start or pause.
    private func small(_ t: TimerModel, left: Double, progress: Double) -> some View {
        Button { t.toggle() } label: {
            GeometryReader { g in
                let d = min(g.size.width, g.size.height)
                ZStack {
                    Ring(progress: progress, lineWidth: 7, tint: t.tint(theme))
                    VStack(spacing: 1) {
                        phaseLabel(t)
                        time(left, size: d * 0.22)
                    }
                    .padding(14)
                }
                .frame(width: d, height: d)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPress())
        .accessibilityLabel(t.running ? "Pause" : "Start")
        .accessibilityValue(TimerModel.clock(left))
    }

    /// The ring on the left, the time and what's next in the middle, the buttons on the right.
    private func medium(_ t: TimerModel, left: Double, progress: Double) -> some View {
        HStack(spacing: 16) {
            Ring(progress: progress, lineWidth: 7, tint: t.tint(theme))
                .overlay {
                    Image(systemName: t.onBreak ? "cup.and.saucer.fill" : "timer")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(theme.textSecondary)
                }
                .aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 2) {
                phaseLabel(t)
                time(left, size: 40)
                Text(status(t, oneLine: true))
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            controls(t)
        }
        .frame(maxHeight: .infinity)
    }

    /// A big ring with the time in it, and underneath one row: the lengths, what's next, and the
    /// buttons.
    private func large(_ t: TimerModel, left: Double, progress: Double) -> some View {
        VStack(spacing: 12) {
            GeometryReader { g in
                let d = max(60, min(g.size.width, g.size.height - 8) * 0.86)
                ZStack {
                    Ring(progress: progress, lineWidth: max(6, d * 0.042), tint: t.tint(theme))
                    VStack(spacing: 2) {
                        phaseLabel(t)
                        time(left, size: d * 0.21)
                    }
                    .padding(d * 0.12)
                }
                .frame(width: d, height: d)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    ForEach(Self.chips, id: \.self) { m in chip(t, m) }
                }
                Text(status(t, oneLine: false))
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                controls(t)
            }
        }
    }

    // MARK: pieces

    /// "FOCUS", letter-spaced over the time.
    private func phaseLabel(_ t: TimerModel) -> some View {
        Text(t.phaseTitle)
            .font(.system(size: 11, weight: .medium))
            .tracking(1)
            .foregroundStyle(t.onBreak ? theme.success : theme.textSecondary)
            .lineLimit(1)
    }

    private func time(_ left: Double, size: CGFloat) -> some View {
        Text(TimerModel.clock(left))
            .font(.system(size: size, weight: .light))
            .monospacedDigit()
            .foregroundStyle(theme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText(countsDown: true))
    }

    /// A length to pick; the chosen one is white with dark text.
    private func chip(_ t: TimerModel, _ m: Int) -> some View {
        let on = t.minutes == m
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        return Button { t.setMinutes(m) } label: {
            Text("\(m)")
                .font(.system(size: 12.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(on ? Color(hex: "#111111") : theme.textPrimary)
                .frame(minWidth: 34, minHeight: 28)
                .background(shape.fill(on ? Color.white : theme.controlFill))
                .overlay(shape.strokeBorder(on ? Color.clear : theme.controlEdge, lineWidth: 1))
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPress())
        .accessibilityLabel("\(m) minutes")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Reset, and a white play / pause disc.
    private func controls(_ t: TimerModel) -> some View {
        HStack(spacing: 8) {
            Button { t.reset() } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(theme.controlFill))
                    .overlay(Circle().strokeBorder(theme.controlEdge, lineWidth: 1))
            }
            .buttonStyle(DimOnPress())
            .accessibilityLabel("Reset")
            Button { t.toggle() } label: {
                Image(systemName: t.running ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(hex: "#111111"))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white))
            }
            .buttonStyle(DimOnPress())
            .accessibilityLabel(t.running ? "Pause" : "Start")
        }
    }

    /// What's next: "Session 2 of 4 · break at 5:14", "Ends at 3:40", "25 minutes".
    private func status(_ t: TimerModel, oneLine: Bool) -> String {
        let clock = settings.uses24Hour ? Self.time24 : Self.time12
        let gap = oneLine ? " · " : "\n"
        if t.onBreak {
            if let end = t.endsAt { return "Break\(gap)back at \(clock.string(from: end))" }
            return "Break\(gap)\(TimerPanel.breakMinutes) min"
        }
        if t.pomodoro {
            let session = "Session \(t.session) of \(TimerPanel.sessions)"
            if let end = t.endsAt { return "\(session)\(gap)break at \(clock.string(from: end))" }
            return "\(session)\(gap)\(t.paused ? "paused" : "\(t.minutes) min focus")"
        }
        if let end = t.endsAt { return "Ends at \(clock.string(from: end))" }
        return t.paused ? "Paused" : "\(t.minutes) minutes"
    }
}

/// The timer's state, read from and written to the widget's settings.
@MainActor
struct TimerModel {
    let ctx: PanelContext
    init(_ ctx: PanelContext) { self.ctx = ctx }

    var minutes: Int { Int(ctx.config["minutes"] ?? "") ?? 25 }
    var pomodoro: Bool { ctx.config["mode"] == "pomodoro" }
    var onBreak: Bool { pomodoro && ctx.config["phase"] == "break" }
    var endsAt: Date? { ctx.config["end"].flatMap(Double.init).map(Date.init(timeIntervalSince1970:)) }
    var running: Bool { endsAt != nil }
    /// Stopped part-way through.
    var paused: Bool { !running && ctx.config["left"] != nil }
    /// Which focus session of the Pomodoro round this is, 1…4.
    var session: Int { min(max(Int(ctx.config["session"] ?? "") ?? 1, 1), TimerPanel.sessions) }
    var length: Double { Double(onBreak ? TimerPanel.breakMinutes : minutes) * 60 }

    var phaseTitle: String {
        if onBreak { return "BREAK" }
        if pomodoro { return "FOCUS" }
        return paused ? "PAUSED" : "TIMER"
    }

    func tint(_ theme: Theme) -> Color { onBreak ? theme.success : theme.accent }

    func remaining(at date: Date) -> Double {
        if let end = endsAt { return max(0, end.timeIntervalSince(date)) }
        return ctx.config["left"].flatMap(Double.init) ?? length
    }

    func toggle() { running ? pause() : start() }

    func start() {
        let left = remaining(at: .now)
        set("end", String(Date.now.addingTimeInterval(left > 0 ? left : length).timeIntervalSince1970))
        set("left", nil)
    }

    func pause() {
        set("left", String(remaining(at: .now)))
        set("end", nil)
    }

    func reset() {
        set("end", nil)
        set("left", nil)
        set("phase", nil)
    }

    func setMinutes(_ m: Int) {
        set("minutes", String(m))
        set("session", nil)
        reset()
    }

    func setPomodoro(_ on: Bool) {
        set("mode", on ? "pomodoro" : nil)
        if on { set("minutes", "25") }
        set("session", nil)
        reset()
    }

    /// Time's up: chime, and in Pomodoro mode start the break (or, after it, wait for the next focus
    /// session, counting up to four and starting the round again).
    func finish(alert: Bool) {
        if alert {
            AudioServicesPlaySystemSound(1005)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        let wasBreak = onBreak
        let finished = session
        reset()
        if pomodoro && wasBreak {
            set("session", finished >= TimerPanel.sessions ? nil : String(finished + 1))
        }
        if pomodoro && !wasBreak {
            set("phase", "break")
            set("end", String(Date.now.addingTimeInterval(Double(TimerPanel.breakMinutes) * 60).timeIntervalSince1970))
        }
    }

    private func set(_ key: String, _ value: String?) { ctx.updateConfig(key, value) }

    /// "24:59", or "1:02:03" past an hour.
    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// A progress ring that runs clockwise from the top.
private struct Ring: View {
    let progress: Double
    var lineWidth: CGFloat
    var tint: Color
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            Circle().stroke(theme.trackFill, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.5), value: progress)
        }
        .padding(lineWidth / 2)
    }
}

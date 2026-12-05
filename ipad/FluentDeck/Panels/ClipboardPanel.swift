import Observation
import SwiftUI
import UIKit

/// Text between the iPad and the PC: send what's copied on the iPad (or paste it straight into the
/// app in front), or bring the PC's clipboard over to the iPad.
struct ClipboardPanel: View {
    let ctx: PanelContext

    static let spec = PanelSpec(
        kind: "clipboard",
        title: "Clipboard",
        summary: "Send text copied on the iPad to the PC's clipboard, or paste it straight into the app in front. Or copy the PC's clipboard to the iPad.",
        symbol: "doc.on.clipboard",
        requires: "clipboard",
        sizes: [.small, .medium, .large],
        defaultSize: .medium,
        view: { AnyView(ClipboardPanel(ctx: $0)) },
        // What happened last: "Sent “Ticket #4821 notes”".
        subtitle: { ctx in ClipboardStatus.shared.messages[ctx.instance.id] })

    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings
    @State private var busy = false

    /// The soft violet of the tiles' icons.
    private static let iconTint = Color(hex: "#93C5FD")

    /// The last thing that happened, shown in the header (or above the tiles without one).
    private var status: String? {
        get { ClipboardStatus.shared.messages[ctx.instance.id] }
        nonmutating set { ClipboardStatus.shared.set(newValue, for: ctx.instance.id) }
    }

    var body: some View {
        // Three tiles across a medium card; down a small or large one.
        let across = ctx.size == .medium
        VStack(alignment: .leading, spacing: 10) {
            if !settings.widgetHeaders, let status {
                Text(status)
                    .font(AppFont.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            let layout = across ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: ctx.size == .small ? 8 : 10))
            layout {
                action("Send to PC", symbol: "arrow.up.doc") { send(paste: false) }
                action("Paste on PC", symbol: "doc.on.clipboard") { send(paste: true) }
                action("Copy from PC", symbol: "arrow.down.doc") { fetch() }
            }
            .frame(maxHeight: .infinity)
        }
        .disabled(busy)
        .opacity(busy ? 0.6 : 1)
        .animation(.easeOut(duration: 0.15), value: busy)
    }

    /// A key-like tile: the icon over its label, or beside it in the small size's short rows.
    private func action(_ title: String, symbol: String, perform: @escaping () -> Void) -> some View {
        let inline = ctx.size == .small
        let layout = inline ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 10))
        return Button(action: perform) {
            layout {
                Image(systemName: symbol)
                    .font(.system(size: inline ? 17 : 30, weight: .light))
                    .foregroundStyle(Self.iconTint)
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 8)
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityLabel(title)
    }

    /// Reading the iPad's clipboard makes iOS ask "Allow Paste" unless allowed in Settings.
    private func send(paste: Bool) {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            status = "Nothing to send: copy some text on the iPad first"
            return
        }
        run(paste ? "Pasted \(Self.describe(text))" : "Sent \(Self.describe(text))") {
            _ = try await ctx.connection.invoke("clipboard", "setText", ["text": .string(text), "paste": .bool(paste)])
        }
    }

    private func fetch() {
        run(nil) {
            let result = try await ctx.connection.invoke("clipboard", "getText")
            let text = result?["text"]?.string ?? ""
            if text.isEmpty {
                status = "The PC's clipboard has no text"
            } else {
                UIPasteboard.general.string = text
                status = "Copied \(Self.describe(text))"
            }
        }
    }

    private func run(_ done: String?, _ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        Task { @MainActor in
            do {
                try await work()
                if let done { status = done }
            } catch {
                ctx.connection.report(error)
            }
            busy = false
        }
    }

    /// "12 characters", or the text itself if it's short.
    static func describe(_ text: String) -> String {
        let oneLine = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return oneLine.count <= 24 ? "“\(oneLine)”" : "\(text.count) characters"
    }
}

/// The last thing each Clipboard widget did, by widget, so its header can say it.
@MainActor
@Observable
final class ClipboardStatus {
    static let shared = ClipboardStatus()
    private(set) var messages: [UUID: String] = [:]

    func set(_ message: String?, for tile: UUID) {
        messages[tile] = message
    }
}

/// A plain button that dims while pressed.
struct DimOnPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

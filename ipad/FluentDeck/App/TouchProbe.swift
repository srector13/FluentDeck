import SwiftUI
import UIKit

/// UI tests only (`-FluentDeckTouchProbe YES`): records where the last touch reached the app's
/// window and which view UIKit hit-tested it to, in a hidden label the test can read. It tells a
/// tap the app never received (the system took it) from one that something in the app swallowed.
struct TouchProbe: View {
    @State private var log = TouchLog()

    var body: some View {
        ZStack {
            WindowHook(log: log).frame(width: 1, height: 1)
            Text(log.text)
                .font(.system(size: 6))
                .opacity(0.02)
                .accessibilityIdentifier("touch-probe")
                .accessibilityLabel(log.text)
        }
        .frame(width: 4, height: 4)
        .allowsHitTesting(false)
    }
}

@Observable
final class TouchLog {
    var text = "none"
}

private struct WindowHook: UIViewRepresentable {
    let log: TouchLog

    func makeUIView(context: Context) -> HookView { HookView(log: log) }
    func updateUIView(_ view: HookView, context: Context) {}

    final class HookView: UIView, UIGestureRecognizerDelegate {
        let log: TouchLog
        private weak var hooked: UIWindow?

        init(log: TouchLog) {
            self.log = log
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, hooked !== window else { return }
            hooked = window
            let tap = UILongPressGestureRecognizer(target: self, action: #selector(touched(_:)))
            tap.minimumPressDuration = 0
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
        }

        @objc private func touched(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let window = recognizer.view as? UIWindow else { return }
            let p = recognizer.location(in: window)
            let hit = window.hitTest(p, with: nil)
            let name = hit.map { String(describing: type(of: $0)) } ?? "nil"
            log.text = "touch \(Int(p.x)),\(Int(p.y)) -> \(name)"
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }
    }
}

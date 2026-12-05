import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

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
            let probe = ProbeRecognizer(log: log)
            probe.cancelsTouchesInView = false
            probe.delaysTouchesBegan = false
            probe.delaysTouchesEnded = false
            probe.delegate = self
            window.addGestureRecognizer(probe)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }
    }
}

/// Watches every touch without taking part: at touch-up it notes the point, the view UIKit hit-tested,
/// and each gesture recognizer the touch was delivered to with its state (3 = recognized), so a
/// test can see which one claimed a tap that a button never got.
private final class ProbeRecognizer: UIGestureRecognizer {
    let log: TouchLog
    private var start: CGPoint = .zero

    init(log: TouchLog) {
        self.log = log
        super.init(target: nil, action: nil)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let window = view as? UIWindow else { return }
        start = touch.location(in: window)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let window = view as? UIWindow else { state = .failed; return }
        let hit = window.hitTest(start, with: nil).map { String(describing: type(of: $0)) } ?? "nil"
        let recognizers = (touch.gestureRecognizers ?? []).filter { $0 !== self }.map { g in
            let kind = String(describing: type(of: g))
            let owner = g.view.map { String(describing: type(of: $0)).prefix(24) } ?? "-"
            return "\(kind)[\(g.name ?? "")]@\(owner)=\(g.state.rawValue)"
        }
        log.text = "touch \(Int(start.x)),\(Int(start.y)) -> \(hit.prefix(40)) | " + recognizers.joined(separator: " ; ")
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        log.text = "touch \(Int(start.x)),\(Int(start.y)) cancelled"
        state = .failed
    }
}

import SwiftUI
import UIKit

/// (7 Dec) Tells when a finger touches the screen anywhere, and when it lifts, without taking part: a recogniser on the
/// window that never cancels, delays or competes with any other touch.
struct TouchWatcher: UIViewRepresentable {
    let touch: (Bool) -> Void          // true as a finger goes down, false as it lifts

    func makeUIView(context: Context) -> Host { Host(watcher: context.coordinator) }
    func updateUIView(_ v: Host, context: Context) { context.coordinator.touch = touch }
    func makeCoordinator() -> Watcher { Watcher(touch: touch) }

    final class Watcher: NSObject, UIGestureRecognizerDelegate {
        var touch: (Bool) -> Void
        init(touch: @escaping (Bool) -> Void) { self.touch = touch }
        @objc func seen(_ g: UILongPressGestureRecognizer) {
            switch g.state {
            case .began: touch(true)
            case .ended, .cancelled, .failed: touch(false)
            default: break
            }
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { false }
    }

    final class Host: UIView {
        let watcher: Watcher
        private var added: UILongPressGestureRecognizer?
        init(watcher: Watcher) { self.watcher = watcher; super.init(frame: .zero); isUserInteractionEnabled = false }
        required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let a = added { a.view?.removeGestureRecognizer(a); added = nil }
            guard let w = window else { return }
            let g = UILongPressGestureRecognizer(target: watcher, action: #selector(Watcher.seen(_:)))
            g.minimumPressDuration = 0
            g.allowableMovement = .greatestFiniteMagnitude
            g.cancelsTouchesInView = false
            g.delaysTouchesBegan = false
            g.delaysTouchesEnded = false
            g.delegate = watcher
            w.addGestureRecognizer(g)
            added = g
        }
    }
}

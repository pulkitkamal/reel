import SwiftUI
import UIKit

/// The picture. It also reads the finger, like the web app:
/// slide up or down on the left half for contrast, on the right half for exposure,
/// a sideways flick for the next film, press and hold to see it without the film, pinch to zoom.
final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

    enum Slide { case contrast, exposure }
    var onSlideBegin: ((Slide) -> Void)?
    var onSlide: ((Slide, Float) -> Void)?      // how far, as a share of the picture's height (up is +)
    var onSlideEnd: (() -> Void)?
    var onSwipe: ((Int) -> Void)?               // +1 next film, -1 the one before
    var onHold: ((Bool) -> Void)?
    var onZoom: ((CGFloat, Bool) -> Void)?      // scale since the pinch began, and whether it has ended
    var onTap: ((CGPoint) -> Void)?             // where, as a share of the picture's width and height (0...1)
    var onDoubleTap: (() -> Void)?              // (7 Dec, quality of life) a second tap soon after, near the first: flip the camera
    private var lastTap: (t: TimeInterval, p: CGPoint)?
    var onHDrag: ((CGFloat, Bool) -> Void)?   // sideways drag: how far, and whether the finger is off
    /// (6 Dec, Pulkit: "once you swipe, the quick vibes appear on the left side", as the Claude app's list of chats) a
    /// drag to the right that starts at the picture's left edge pulls the vibes out: how far, and whether the finger is off
    var onEdge: ((CGFloat, Bool) -> Void)?
    static let edgeBand: CGFloat = 30
    private var t0: TimeInterval = 0

    private var start: CGPoint = .zero
    private var mode: Int = 0                   // 0 nothing yet, 1 slide, 2 swipe, 3 hold, 4 pulling the vibes out
    private var slide: Slide = .exposure
    private var holdTimer: Timer?
    private var fingers = 0
    /// (4 Dec) two fingers have been down in this touch: it is a pinch, so it must never end as a swipe to the next film
    private var two = false
    private var startInView = CGPoint.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.backgroundColor = UIColor.black.cgColor
        isMultipleTouchEnabled = true
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
        pinch.cancelsTouchesInView = false
        addGestureRecognizer(pinch)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = window?.screen.scale ?? UIScreen.main.scale
        metalLayer.contentsScale = s
        metalLayer.drawableSize = CGSize(width: bounds.width * s, height: bounds.height * s)
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        cancelHold()
        if mode == 1 { onSlideEnd?() }
        if mode == 2 && !two { onHDrag?(0, true) } // a sideways drag had begun with the first finger: let go of it
        two = true
        mode = 2                                   // nothing else for the rest of this touch
        onZoom?(g.scale, g.state == .ended || g.state == .cancelled)
    }

    private func cancelHold() { holdTimer?.invalidate(); holdTimer = nil }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        fingers += touches.count
        if fingers >= 2 {                          // a second finger: this touch is a pinch from here on
            if mode == 2 && !two { onHDrag?(0, true) }
            if mode == 1 { onSlideEnd?(); mode = 2 }
            two = true
        }
        guard fingers == 1, let t = touches.first else { cancelHold(); return }
        two = false
        // (5 Dec) measured against the screen, not against this view: the view itself slides under the finger when changing
        // camera, and measuring against it made the picture chase its own movement and judder
        start = t.location(in: nil); startInView = t.location(in: self); mode = 0; t0 = t.timestamp
        cancelHold()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            guard let self, self.mode == 0 else { return }
            self.mode = 3; self.onHold?(true)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard fingers == 1, !two, let t = touches.first else { return }
        let p = t.location(in: nil), dx = p.x - start.x, dy = p.y - start.y
        // a busy phone can fire the hold late, after the finger has started to move: then it was a swipe, not a hold
        if mode == 3 && t.timestamp - t0 < 0.48 && hypot(dx, dy) > 10 { onHold?(false); mode = 0 }
        if mode == 0 {
            if hypot(dx, dy) > 10 { cancelHold() }
            if abs(dy) > 14 && abs(dy) > abs(dx) * 1.5 {
                mode = 1; slide = startInView.x < bounds.midX ? .contrast : .exposure
                onSlideBegin?(slide)
            } else if abs(dx) > 14 && abs(dx) > abs(dy) * 1.5 {
                mode = dx > 0 && startInView.x < Self.edgeBand && onEdge != nil ? 4 : 2
            }
        }
        if mode == 4 { onEdge?(max(0, dx), false) }
        if mode == 2 { onHDrag?(dx, false) }
        if mode == 1 {
            let d = dy - (dy > 0 ? 14 : -14)
            onSlide?(slide, Float(-d / max(bounds.height, 1)))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, cancelled: false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, cancelled: true) }

    private func finish(_ touches: Set<UITouch>, cancelled: Bool) {
        fingers = max(0, fingers - touches.count)
        cancelHold()
        let p = touches.first?.location(in: nil) ?? start
        switch mode {
        case 3: onHold?(false)
        case 1: onSlideEnd?()
        case 4: onEdge?(cancelled ? 0 : max(0, p.x - start.x), true)
        case 2:
            let dx = p.x - start.x
            if !two {
                onHDrag?(cancelled ? 0 : dx, true)
                if !cancelled && abs(dx) > 50 && fingers == 0 { onSwipe?(dx < 0 ? 1 : -1) }
            }
        default:
            if !cancelled, fingers == 0, let t = touches.first, t.timestamp - t0 < 0.4, hypot(p.x - start.x, p.y - start.y) < 10 {
                if let l = lastTap, t.timestamp - l.t < 0.32, hypot(startInView.x - l.p.x, startInView.y - l.p.y) < 40 {
                    lastTap = nil; onDoubleTap?()
                } else {
                    lastTap = (t.timestamp, startInView)
                    onTap?(CGPoint(x: startInView.x / max(bounds.width, 1), y: startInView.y / max(bounds.height, 1)))
                }
            }
        }
        if fingers == 0 { mode = 0; two = false }
    }
}

struct PreviewView: UIViewRepresentable {
    let renderer: FilmRenderer?
    var onSlideBegin: (PreviewUIView.Slide) -> Void
    var onSlide: (PreviewUIView.Slide, Float) -> Void
    var onSlideEnd: () -> Void
    var onSwipe: (Int) -> Void
    var onHold: (Bool) -> Void
    var onZoom: (CGFloat, Bool) -> Void
    var onTap: (CGPoint) -> Void = { _ in }
    var onDoubleTap: () -> Void = {}
    var onHDrag: (CGFloat, Bool) -> Void = { _, _ in }
    var onEdge: ((CGFloat, Bool) -> Void)? = nil

    func makeUIView(context: Context) -> PreviewUIView {
        let v = PreviewUIView(frame: .zero)
        if let r = renderer { v.metalLayer.device = r.device; r.layer = v.metalLayer }
        update(v)
        return v
    }
    func updateUIView(_ v: PreviewUIView, context: Context) { update(v) }
    private func update(_ v: PreviewUIView) {
        v.onSlideBegin = onSlideBegin; v.onSlide = onSlide; v.onSlideEnd = onSlideEnd
        v.onSwipe = onSwipe; v.onHold = onHold; v.onZoom = onZoom; v.onTap = onTap; v.onDoubleTap = onDoubleTap; v.onHDrag = onHDrag; v.onEdge = onEdge
    }
}

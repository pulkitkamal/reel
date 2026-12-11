import UIKit

/// (9 Dec, Pulkit: "still janky while scrolling") A stutter finder for testing: it watches the screen's refresh and writes a
/// line to Xcode's log whenever a frame comes late (over 25 ms, about two missed frames at 60), with what was happening.
/// Nothing shows in the app. Remove it once the cause is found.
final class HitchWatch: NSObject {
    static let shared = HitchWatch()
    var tag = "" { didSet { tagAt = CACurrentMediaTime() } }
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var tagAt: CFTimeInterval = 0
    /// (12 Dec, lag: Engineering) off in normal builds: it ran a 120-per-second clock on the main thread all the time and
    /// held the screen at its highest refresh rate. Turn on only to hunt a stutter.
    static let on = false
    func start() {
        guard Self.on, link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)   // else a resting screen slows down and every frame looks late
        l.add(to: .main, forMode: .common)
        link = l
    }
    @objc private func tick(_ l: CADisplayLink) {
        let now = l.timestamp
        if last > 0 {
            let gap = (now - last) * 1000
            if gap > 25 {
                let recent = now - tagAt < 0.5 ? tag : "-"
                print(String(format: "[hitch] %.0f ms  last: %@", gap, recent))
            }
        }
        last = now
    }
}

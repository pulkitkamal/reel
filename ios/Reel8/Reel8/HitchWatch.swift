import UIKit

/// (9 Dec, Pulkit: "still janky while scrolling") A stutter finder for testing: it watches the screen's refresh and writes a
/// line to Xcode's log whenever a frame comes late (over 25 ms, about two missed frames at 60), with what was happening.
/// Nothing shows in the app. Remove it once the cause is found.
final class HitchWatch: NSObject {
    static let shared = HitchWatch()
    var tag = "" { didSet { tagAt = CACurrentMediaTime(); if tag.hasPrefix("shutter") { startWatch(tag) } } }
    /// (12 Dec, shutter-freeze hunt) after each shutter press: the longest screen freeze and the longest stop of the picture
    /// in the next 2 s, kept as one line; all the lines are printed together each time, so the latest print has them all
    static var shutterLines: [String] = []
    private var watchName = "", watchUntil: CFTimeInterval = 0, worstScreen = 0.0
    static var worstPicture = 0.0
    /// (12 Dec) the summary said on screen too, so a test from the home screen (no Xcode) can be read off the phone
    static var show: ((String) -> Void)?
    private func startWatch(_ name: String) {
        watchName = name; watchUntil = CACurrentMediaTime() + 2; worstScreen = 0; Self.worstPicture = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.05) { [self] in
            Self.shutterLines.append(String(format: "SHUTTER %@: screen froze up to %.0f ms, picture stopped up to %.0f ms", watchName, worstScreen, Self.worstPicture))
            print("SHUTTER SUMMARY ----"); for l in Self.shutterLines { print(l) }
            Self.show?(String(format: "%@: screen froze %.0f ms, picture stopped %.0f ms", watchName.replacingOccurrences(of: "shutter: ", with: ""), worstScreen, Self.worstPicture))
        }
    }
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var tagAt: CFTimeInterval = 0
    /// (12 Dec, lag: Engineering) off in normal builds: it ran a 120-per-second clock on the main thread all the time and
    /// held the screen at its highest refresh rate. Turn on only to hunt a stutter.
    static let on = false      // (12 Dec) off for the heat measure (its 120-a-second clock adds load); on only to hunt a stutter (the shutter freeze turned out to be Xcode attached: 0.0 s from the home screen)
    /// (12 Dec, Pulkit: "screen stutters when the app opens fresh") every stall in the first 10 s after opening, with when it
    /// came and what was happening, printed together at 10 s
    private var openedAt: CFTimeInterval = 0
    private var openLines: [String] = []
    func start() {
        guard Self.on, link == nil else { return }
        openedAt = CACurrentMediaTime()
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [self] in
            print("OPENING SUMMARY ---- stalls in the first 10 s: \(openLines.count)")
            for l in openLines { print(l) }
        }
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)   // else a resting screen slows down and every frame looks late
        l.add(to: .main, forMode: .common)
        link = l
    }
    @objc private func tick(_ l: CADisplayLink) {
        let now = l.timestamp
        if last > 0 {
            let gap = (now - last) * 1000
            if now < watchUntil { worstScreen = max(worstScreen, gap) }
            if gap > 50, now - openedAt < 10 { openLines.append(String(format: "OPENING at %.1f s: screen stopped %.0f ms  last: %@", now - openedAt, gap, now - tagAt < 0.6 ? tag : "-")) }
            if gap > 25 {
                let recent = now - tagAt < 0.5 ? tag : "-"
                print(String(format: "[hitch] %.0f ms  last: %@", gap, recent))
            }
        }
        last = now
    }
}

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
    /// (13 Dec night, Pulkit: "the app hangs as soon as I press the record button") the press watch: only for the 2.5 s after a
    /// shutter press does a screen clock run, so normal use pays nothing. After each press one line is said on screen: how long
    /// the screen froze, how long the picture stopped, when the recorder was ready, and the slowest step on the screen's thread.
    static let pressWatch = true
    static var watching: Bool { shared.watchUntil > CACurrentMediaTime() }
    private var steps: [(String, Double)] = []
    private var readyMs: Double = -1
    private var pressAt: CFTimeInterval = 0
    /// a step on the screen's thread during a press, with how long it took
    static func step(_ name: String, _ ms: Double) { guard watching || on else { return }; shared.steps.append((name, ms)) }
    /// the recorder said it is ready
    static func ready() { guard watching else { return }; shared.readyMs = (CACurrentMediaTime() - shared.pressAt) * 1000 }
    private func startWatch(_ name: String) {
        guard Self.on || Self.pressWatch else { return }
        watchName = name; pressAt = CACurrentMediaTime(); watchUntil = pressAt + 2.5; worstScreen = 0; Self.worstPicture = 0
        steps = []; readyMs = -1; rebuilt0 = ScreenMeter.main
        if link == nil {
            last = pressAt
            let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            l.add(to: .main, forMode: .common); link = l; pressLink = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.55) { [self] in
            if pressLink { link?.invalidate(); link = nil; pressLink = false; last = 0 }
            let slow = steps.max { $0.1 < $1.1 }
            let what = watchName.replacingOccurrences(of: "shutter: ", with: "")
            var line = String(format: "%@: screen froze %.0f ms, picture stopped %.0f ms", what, worstScreen, Self.worstPicture)
            if readyMs >= 0 { line += String(format: ", ready %.1f s", readyMs / 1000) }
            if let slow, slow.1 >= 5 { line += String(format: " · slowest: %@ %.0f ms", slow.0, slow.1) }
            line += " · screen redrawn \(ScreenMeter.main - rebuilt0)x"     // (13 Dec night) whole camera-screen rebuilds in the 2.5 s
            Self.shutterLines.append(line)
            print("SHUTTER SUMMARY ----"); for l in Self.shutterLines { print(l) }
            Self.show?(line)
        }
    }
    private var pressLink = false
    private var rebuilt0 = 0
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

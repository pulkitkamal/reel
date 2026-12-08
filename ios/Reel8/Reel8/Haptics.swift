import UIKit

/// Every haptic in the app (3 Dec), as the iPhone Camera app gives them. One set of generators, kept ready,
/// so a tick lands the moment the finger moves instead of a beat late.
enum Haptics {
    private static let sel = UISelectionFeedbackGenerator()
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)

    /// get them warm (called when the camera screen appears and as a gesture starts)
    static func prepare() { sel.prepare(); light.prepare(); soft.prepare(); rigid.prepare(); heavy.prepare() }

    /// a choice changed: a button, a tab, a film, a step on a slider
    static func tick() { sel.selectionChanged(); sel.prepare() }
    /// passing back through zero, or a whole zoom number: a little firmer than a tick
    static func notch() { light.impactOccurred(intensity: 0.8); light.prepare() }
    /// the end of something: the film strip or a slider can go no further
    static func edge() { soft.impactOccurred(intensity: 0.6); soft.prepare() }
    /// the effects switch off or on while the picture is held
    static func compare() { soft.impactOccurred(intensity: 0.9); soft.prepare() }
    /// a photo: one firm click, like a shutter
    static func shutter() { guard buzz else { return }; rigid.impactOccurred(intensity: 1); rigid.prepare() }
    /// (7 Dec, quieter shutter) Settings > Lab > "Shutter vibration": off keeps the shutter and recording taps still
    static var buzz: Bool { UserDefaults.standard.object(forKey: "shutterBuzz") as? Bool ?? true }
    /// recording starts: two quick taps
    static func recStart() {
        guard buzz else { return }
        rigid.impactOccurred(intensity: 0.9)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { rigid.impactOccurred(intensity: 0.9); rigid.prepare() }
    }
    /// recording stops: one heavier tap
    static func recStop() { guard buzz else { return }; heavy.impactOccurred(intensity: 1); heavy.prepare() }
    /// put everything back
    static func reset() { light.impactOccurred(); light.prepare() }
}


/// (9 Dec, Pulkit: "still janky while scrolling") A stutter finder for testing: it watches the screen's refresh and writes a
/// line to Xcode's log whenever a frame comes late (over 25 ms, about two missed frames at 60), with what was happening.
/// Nothing shows in the app. Remove it once the cause is found.
final class HitchWatch: NSObject {
    static let shared = HitchWatch()
    var tag = "" { didSet { tagAt = CACurrentMediaTime() } }
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var tagAt: CFTimeInterval = 0
    func start() {
        guard link == nil else { return }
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

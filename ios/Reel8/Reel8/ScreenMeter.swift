import UIKit

/// Lag hunt (3 Dec): how smoothly the screen is drawn and how often each part of it is rebuilt, printed to Xcode's console every 2 s.
/// The screen should draw 60 or 120 times a second; a "stall" is a gap of more than 50 ms, which is what feels like lag.
final class ScreenMeter: NSObject {
    static let shared = ScreenMeter()
    static let on = true         // turn on to see smoothness in the console (on for the 6 Dec night audit; 12 Dec lag measure; off before release)
    static var main = 0, sheet = 0, films = 0, zoom = 0, gallery = 0, why = 0
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0, frames = 0, stalls = 0, longest: CFTimeInterval = 0, t0: CFTimeInterval = 0

    func start() {
        guard Self.on, link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common); link = l
    }
    @objc private func tick(_ l: CADisplayLink) {
        let now = l.timestamp
        if last > 0 { let gap = now - last; if gap > 0.05 { stalls += 1 }; longest = max(longest, gap) }
        last = now; frames += 1
        if t0 == 0 { t0 = now }
        if now - t0 >= 2 {
            let el = now - t0
            if stalls > 0 || Self.main + Self.sheet + Self.films + Self.zoom + Self.gallery > 0 || Double(frames) / el < 55 {
            print(String(format: "Reel8 screen: %.0f frames/s, stalls %ld, longest gap %.0f ms | rebuilt per s: camera screen %.0f, settings %.0f, gallery %.0f, films %.0f, zoom %.0f | heat %@",
                         Double(frames) / el, stalls, longest * 1000, Double(Self.main) / el, Double(Self.sheet) / el, Double(Self.gallery) / el, Double(Self.films) / el, Double(Self.zoom) / el,
                         ["normal", "warm", "hot", "very hot"][ProcessInfo.processInfo.thermalState.rawValue] as NSString))
            }
            t0 = now; frames = 0; stalls = 0; longest = 0; Self.main = 0; Self.sheet = 0; Self.films = 0; Self.zoom = 0; Self.gallery = 0
        }
    }
}

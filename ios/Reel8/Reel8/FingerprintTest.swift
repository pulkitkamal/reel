import UIKit

/// (12 Dec 14:30, Pulkit: "Fundamental prob is all the stocks looking similar") Measures each real film the same way 210
/// real scans from Flickr were measured (Velvia 50, Portra 400, CineStill 800T): Pulkit's 10 test photos (fp_0...fp_9) go
/// through every real film, and each result's colour strength, contrast, grey tilt and colours of skin, greens and sky are
/// printed to Xcode's console ("Reel8 FP ..."), with each film's middle value at the end ("Reel8 FPSUM ...").
/// Runs once, only when launched from Xcode. Changes nothing in the app.
enum FingerprintTest {
    static let on = false      // (15:25) off: the screen went black during the run
    static var ran = false

    struct Stats { var sat, con, black, white, med: Double; var midR, midB, shR, shB, hiR, hiB: Double?; var skinH, skinS, greenH, greenS, skyH, skyS: Double? }

    static func measure(_ im: UIImage) -> Stats? {
        guard let cg = im.cgImage else { return nil }
        let W = 240, H = max(1, Int(Double(240) * Double(cg.height) / Double(cg.width)))
        var px = [UInt8](repeating: 0, count: W * H * 4)
        guard let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
        let n = W * H
        var L = [Double](); L.reserveCapacity(n)
        var chs = 0.0, chn = 0.0
        var mid = [0.0, 0, 0, 0], sh = [0.0, 0, 0, 0], hi = [0.0, 0, 0, 0]
        var skin = [0.0, 0, 0, 0], green = [0.0, 0, 0, 0], sky = [0.0, 0, 0, 0]
        for k in 0..<n {
            let r = Double(px[4 * k]) / 255, g = Double(px[4 * k + 1]) / 255, b = Double(px[4 * k + 2]) / 255
            let l = 0.2126 * r + 0.7152 * g + 0.0722 * b; L.append(l)
            let mx = max(r, g, b), mn = min(r, g, b), ch = mx - mn
            if l > 0.12 && l < 0.92 { chs += ch; chn += 1 }
            if ch < 0.12 {
                if l < 0.25 { sh[0] += r; sh[1] += g; sh[2] += b; sh[3] += 1 }
                else if l > 0.7 { hi[0] += r; hi[1] += g; hi[2] += b; hi[3] += 1 }
                else { mid[0] += r; mid[1] += g; mid[2] += b; mid[3] += 1 }
            }
            if ch > 0.08 && l > 0.1 && l < 0.95 {
                var h: Double
                if mx == r { h = ((g - b) / ch).truncatingRemainder(dividingBy: 6) } else if mx == g { h = (b - r) / ch + 2 } else { h = (r - g) / ch + 4 }
                h *= 60; if h < 0 { h += 360 }
                let s = ch / mx, c = cos(h * .pi / 180), si = sin(h * .pi / 180)
                if h >= 5 && h < 45 && s < 0.7 { skin[0] += c; skin[1] += si; skin[2] += s; skin[3] += 1 }
                else if h >= 60 && h < 170 { green[0] += c; green[1] += si; green[2] += s; green[3] += 1 }
                else if h >= 180 && h < 250 { sky[0] += c; sky[1] += si; sky[2] += s; sky[3] += 1 }
            }
        }
        L.sort()
        let q: (Double) -> Double = { p in L[Int(p * Double(n - 1))] }
        let few = Double(n) * 0.01
        func cast(_ a: [Double]) -> (Double?, Double?) { a[3] < few ? (nil, nil) : (a[0] / a[3] - a[1] / a[3], a[2] / a[3] - a[1] / a[3]) }
        func hm(_ a: [Double]) -> (Double?, Double?) {
            a[3] < few ? (nil, nil) : ((atan2(a[1], a[0]) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360), a[2] / a[3])
        }
        let (mR, mB) = cast(mid), (sR, sB) = cast(sh), (hR, hB) = cast(hi)
        let (kH, kS) = hm(skin), (gH, gS) = hm(green), (yH, yS) = hm(sky)
        return Stats(sat: chs / max(1, chn), con: q(0.95) - q(0.05), black: q(0.02), white: q(0.98), med: q(0.5),
                     midR: mR, midB: mB, shR: sR, shB: sB, hiR: hR, hiB: hB, skinH: kH, skinS: kS, greenH: gH, greenS: gS, skyH: yH, skyS: yS)
    }

    static func line(_ s: Stats) -> String {
        func f(_ v: Double?) -> String { v.map { String(format: "%.3f", $0) } ?? "-" }
        return "sat \(f(s.sat)) con \(f(s.con)) black \(f(s.black)) white \(f(s.white)) med \(f(s.med)) mid \(f(s.midR))/\(f(s.midB)) sh \(f(s.shR))/\(f(s.shB)) hi \(f(s.hiR))/\(f(s.hiB)) skin \(f(s.skinH))/\(f(s.skinS)) green \(f(s.greenH))/\(f(s.greenS)) sky \(f(s.skyH))/\(f(s.skyS))"
    }

    static func middle(_ all: [Stats]) -> Stats {
        func m(_ k: (Stats) -> Double?) -> Double? { let v = all.compactMap(k).sorted(); return v.isEmpty ? nil : v[v.count / 2] }
        return Stats(sat: m { $0.sat } ?? 0, con: m { $0.con } ?? 0, black: m { $0.black } ?? 0, white: m { $0.white } ?? 0, med: m { $0.med } ?? 0,
                     midR: m { $0.midR }, midB: m { $0.midB }, shR: m { $0.shR }, shB: m { $0.shB }, hiR: m { $0.hiR }, hiB: m { $0.hiB },
                     skinH: m { $0.skinH }, skinS: m { $0.skinS }, greenH: m { $0.greenH }, greenS: m { $0.greenS }, skyH: m { $0.skyH }, skyS: m { $0.skyS })
    }

    @MainActor static func run(cam: CameraModel, done: @escaping () -> Void) {
        // (15:20) forcing 16mm under another camera gave only black pictures: the test runs only when 16mm is chosen
        guard let r = cam.renderer, UserDefaults.standard.string(forKey: "cam") == "16mm" else { done(); return }
        ran = true
        let photos: [UIImage] = (0..<10).compactMap { i in Bundle.main.path(forResource: "fp_\(i)", ofType: "jpg").flatMap(UIImage.init(contentsOfFile:)) }
        // (12 Dec 15:05) Velvia being rebuilt: only it and Portra 400 (its yardstick), so a run takes seconds
        let only: Set<String> = ["VELVIA", "P400_B"]
        let films = Films.all.filter { only.contains($0.id) }
        let camName = UserDefaults.standard.string(forKey: "cam") ?? "?"
        print("Reel8 FP start: camera \(camName), \(photos.count) photos, \(films.count) films")
        let src = photos.compactMap(measure)
        for (i, s) in src.enumerated() { print("Reel8 FP source \(i): \(line(s))") }
        print("Reel8 FPSUM source: \(line(middle(src)))")
        let keep = r.film
        Task { @MainActor in
            var per: [String: [Stats]] = [:]
            for (pi, p) in photos.enumerated() {
                _ = cam.beginDevelop(p)
                try? await Task.sleep(nanoseconds: pi == 0 ? 2_500_000_000 : 600_000_000)     // the first photo: the camera settles first (it came out black)
                for f in films {
                    r.film = f
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    // (15:12) a picture taken while the film is still being set up comes out black: try again, up to 4 times
                    for k in 0..<4 {
                        let g = await r.grab()
                        if let g, let s = measure(g), s.white > 0.05 { per[f.id, default: []].append(s); print("Reel8 FP \(f.id) \(pi): \(line(s))"); break }
                        print("Reel8 FP miss \(f.id) \(pi) try \(k): \(g == nil ? "no picture (app not on screen?)" : "black picture")")
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                }
            }
            cam.endDevelop(); r.film = keep
            var sums = ["Reel8 FPSUM source: \(line(middle(src)))"]
            for f in films { if let a = per[f.id], !a.isEmpty { sums.append("Reel8 FPSUM \(f.id) (\(f.name), \(a.count)): \(line(middle(a)))") } }
            // (15:15) the summary is printed again every 3 s for 3 minutes, so it is always at the foot of Xcode's console
            for k in 0..<60 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 3) { print("Reel8 FP done ----"); sums.forEach { print($0) } } }
            done()
        }
    }
}

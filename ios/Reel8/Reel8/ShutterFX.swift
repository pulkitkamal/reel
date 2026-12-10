import SwiftUI
import UIKit

/// (4 Dec, Pulkit) Small animations on the shutter, one for each way of shooting:
/// photo: the button blinks shut like a shutter and a ring of light spreads out;
/// video: a light with a smooth fading tail circles the ring;
/// night burst: the ring splits into eight pieces that light up with the flashes, then spins, then a tick;
/// step print: the square turns in jerks and drags its own trail, a mark on the ring lighting at each jerk.
struct ShutterFX: View {
    let recording: Bool
    let step: Bool                 // step printing is on
    let bursting: Bool
    let burstCount: Int            // flashes fired so far
    let burstSpin: Bool            // the burst is done: the ring spins while the loop is made
    let done: Bool                 // the tick at the end of a burst
    let blink: Int                 // goes up for each photo: the shutter blinks shut
    let pulse: Int                 // goes up for each photo or flash: a ring of light spreads out

    private struct Rip { var s = 1.0; var o = 0.0 }
    private static let dark = Color(red: 0.1, green: 0.06, blue: 0.02)

    var body: some View {
        ZStack {
            Circle().fill(Self.dark).frame(width: 66, height: 66)
                .keyframeAnimator(initialValue: 0.0, trigger: blink) { v, s in v.scaleEffect(s) } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(1.0, duration: 0.09)
                        CubicKeyframe(0.0, duration: 0.15)
                    }
                }
            Circle().strokeBorder(R8.accent, lineWidth: 2).frame(width: 80, height: 80)
                .keyframeAnimator(initialValue: Rip(), trigger: pulse) { v, r in v.scaleEffect(r.s).opacity(r.o) } keyframes: { _ in
                    KeyframeTrack(\.s) {
                        MoveKeyframe(0.95)
                        CubicKeyframe(1.55, duration: 0.48)
                    }
                    KeyframeTrack(\.o) {
                        MoveKeyframe(0.9)
                        CubicKeyframe(0.0, duration: 0.48)
                    }
                }
            if recording && !step { Comet().transition(.opacity) }
            if recording && step { StepSpin().transition(.opacity) }
            if bursting {
                ZStack {
                    ForEach(0..<8, id: \.self) { i in
                        Circle().trim(from: Double(i) / 8 + 0.016, to: Double(i + 1) / 8 - 0.016)
                            .stroke(i < burstCount ? R8.accent : Color(white: 0.2),
                                    style: StrokeStyle(lineWidth: i == burstCount - 1 ? 5 : 3, lineCap: .round))
                            .frame(width: 90, height: 90)
                    }
                }
                .rotationEffect(.degrees(burstSpin ? 270 : -90))
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: burstCount)
                .animation(.easeInOut(duration: 0.7), value: burstSpin)
                .transition(.opacity)
            }
            if done {
                Image(systemName: "checkmark").font(.system(size: 26, weight: .bold)).foregroundStyle(Self.dark)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
    }
}

/// video: one bright point with a smooth tail fading behind it, once round the ring every two seconds
private struct Comet: View {
    @State private var spin = false
    var body: some View {
        Circle().trim(from: 0, to: 0.42)
            // (4 Dec, Pulkit: "the gradient is not right") the colour stayed full orange all the way round past the head, so
            // the round end of the faint tail landed in full orange and showed as a bright dot. Now it is clear on both sides
            // of the light, and the tail fades in a curve, not a straight ramp, so it thins out smoothly.
            .stroke(AngularGradient(stops: [.init(color: R8.accent.opacity(0), location: 0), .init(color: R8.accent.opacity(0.06), location: 0.14),
                                            .init(color: R8.accent.opacity(0.28), location: 0.26), .init(color: R8.accent.opacity(0.68), location: 0.36),
                                            .init(color: R8.accent, location: 0.42), .init(color: R8.accent, location: 0.47),
                                            .init(color: R8.accent.opacity(0), location: 0.56), .init(color: R8.accent.opacity(0), location: 1)], center: .center),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .frame(width: 90, height: 90)
            .rotationEffect(.degrees(spin ? 360 : 0))
            .onAppear { withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) { spin = true } }
    }
}

/// step print: six jerks a second
private struct StepSpin: View {
    private var square: some View { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(R8.accent).frame(width: 30, height: 30) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 6)) { ctx in
            let k = Int(ctx.date.timeIntervalSinceReferenceDate * 6)
            ZStack {
                ForEach(0..<12, id: \.self) { i in
                    let age = ((k % 12) - i + 12) % 12
                    Capsule().fill(R8.accent).frame(width: 2.5, height: 7).offset(y: -45)
                        .rotationEffect(.degrees(Double(i) * 30))
                        .opacity(age == 0 ? 1 : age == 1 ? 0.45 : age == 2 ? 0.15 : 0)
                }
                square.opacity(0.12).rotationEffect(.degrees(Double(k - 3) * 30))
                square.opacity(0.28).rotationEffect(.degrees(Double(k - 2) * 30))
                square.opacity(0.5).rotationEffect(.degrees(Double(k - 1) * 30))
                square.rotationEffect(.degrees(Double(k) * 30))
            }
        }
    }
}


/// (4 Dec, Pulkit) The first time step print is chosen: what it does, shown with a small moving example.
struct StepIntro: View {
    var done: () -> Void
    private func x(_ t: Double) -> Double { 0.5 + 0.42 * sin(t * 1.7) }
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: done)
            VStack(alignment: .leading, spacing: 0) {
                Text("Step print").font(.title3.weight(.semibold))
                Text("Movement smears and stutters, like a dream sequence. Best with people walking, traffic, or lights at night.")
                    .font(.subheadline).foregroundStyle(R8.text.opacity(0.6)).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                TimelineView(.animation) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    let k = floor(t * 6)
                    VStack(alignment: .leading, spacing: 10) {
                        lane("Video") { w in
                            Circle().fill(R8.text).frame(width: 18, height: 18).position(x: 9 + (w - 18) * x(t), y: 14)
                        }
                        lane("Step print") { w in
                            ZStack {
                                ForEach([4, 3, 2, 1], id: \.self) { j in
                                    Circle().fill(R8.accent).frame(width: 18, height: 18)
                                        .opacity(0.6 / Double(j + 1))
                                        .position(x: 9 + (w - 18) * x((k - Double(j)) / 6), y: 14)
                                }
                                Capsule().fill(R8.accent)
                                    .frame(width: 18 + abs((w - 18) * (x(k / 6) - x((k - 1) / 6))), height: 18)
                                    .position(x: 9 + (w - 18) * (x(k / 6) + x((k - 1) / 6)) / 2, y: 14)
                            }
                        }
                    }
                }
                .padding(.top, 16)
                Button(action: done) {
                    Text("Got it").font(.body.weight(.semibold)).foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                        .frame(maxWidth: .infinity).frame(height: R8.round).background(Capsule().fill(R8.accent))
                }
                .buttonStyle(GlassPress())
                .padding(.top, 18)
            }
            .foregroundStyle(R8.text)
            .padding(20)
            .barGlass(RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous))
            .padding(.horizontal, 24)
        }
    }
    private func lane<V: View>(_ name: String, @ViewBuilder _ dot: @escaping (CGFloat) -> V) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.caption).foregroundStyle(R8.text.opacity(0.55))
            GeometryReader { g in dot(g.size.width) }
                .frame(height: 28)
                .background(Capsule().fill(Color.white.opacity(0.06)))
        }
    }
}

/// (6 Dec) The same animations, drawn round the middle look frame (a long pill) instead of the round shutter:
/// photo: the frame blinks dark like a shutter and a pill of light spreads out; video: a light with a fading tail runs
/// round the edge; step print: the light jumps round in steps; burst: the edge in eight pieces lit with the flashes,
/// a turn while the loop is made, then a tick.
struct FrameFX: View {
    let w: CGFloat, h: CGFloat
    let recording: Bool, step: Bool, bursting: Bool, burstCount: Int, burstSpin: Bool, done: Bool
    let blink: Int, pulse: Int
    private struct Rip { var s = 1.0; var o = 0.0 }

    var body: some View {
        ZStack {
            Capsule().fill(Color.black)
                .keyframeAnimator(initialValue: 0.0, trigger: blink) { v, o in v.opacity(o) } keyframes: { _ in
                    KeyframeTrack { CubicKeyframe(0.8, duration: 0.07); CubicKeyframe(0.0, duration: 0.18) }
                }
            Capsule().strokeBorder(R8.accent, lineWidth: 2)
                .keyframeAnimator(initialValue: Rip(), trigger: pulse) { v, r in v.scaleEffect(r.s).opacity(r.o) } keyframes: { _ in
                    KeyframeTrack(\.s) { MoveKeyframe(1.0); CubicKeyframe(1.18, duration: 0.45) }
                    KeyframeTrack(\.o) { MoveKeyframe(0.9); CubicKeyframe(0.0, duration: 0.45) }
                }
            if recording {
                TimelineView(.animation) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    // smooth for video; for step print, eight jumps a lap, like frames pulled through a gate
                    let lap = step ? (t * 1.5).rounded(.down) / 12 : t / 2.2
                    let head = lap.truncatingRemainder(dividingBy: 1)
                    ZStack {
                        ForEach(0..<6, id: \.self) { k in
                            let a = head - Double(k) * 0.025
                            let from = (a - 0.03 + 1).truncatingRemainder(dividingBy: 1)
                            Capsule().inset(by: 1.5).trim(from: from, to: min(from + 0.03, 1))
                                .stroke(R8.accent.opacity(1 - Double(k) / 6), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        }
                    }
                }
                .transition(.opacity)
            }
            if bursting {
                ZStack {
                    ForEach(0..<8, id: \.self) { i in
                        Capsule().inset(by: 1.5).trim(from: Double(i) / 8 + 0.012, to: Double(i + 1) / 8 - 0.012)
                            .stroke(i < burstCount ? R8.accent : Color(white: 0.25),
                                    style: StrokeStyle(lineWidth: i == burstCount - 1 ? 4 : 2.5, lineCap: .round))
                    }
                }
                .rotation3DEffect(.degrees(burstSpin ? 360 : 0), axis: (x: 0, y: 1, z: 0))
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: burstCount)
                .animation(.easeInOut(duration: 0.7), value: burstSpin)
                .transition(.opacity)
            }
            if done {
                Image(systemName: "checkmark").font(.system(size: 24, weight: .bold)).foregroundStyle(R8.accent)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
    }
}


// MARK: - the orb (10 Dec)
/// (10 Dec, Pulkit's reference clip: a glass ball with soft light drifting inside; "colours that change as we change the
/// filters. better + more organic animation") the shutter's face: four soft lights in a dark ball (a deep ember low down,
/// a wide warm sun, a pale band that crosses it, a small bright core), each riding two or three slow waves of unrelated
/// lengths so the drift never visibly repeats, and a hairline rim that turns slowly. The lights take the film's own
/// colours: four known colours are sent through the film's colour table and what comes back is the palette.
struct OrbPalette: Equatable {
    var sun, ember, band, core, base: SIMD3<Double>
    static let plain = OrbPalette(sun: .init(1.0, 0.72, 0.05), ember: .init(0.88, 0.28, 0.06), band: .init(0.60, 0.78, 0.96),
                                  core: .init(0.86, 1.0, 0.96), base: .init(0.04, 0.03, 0.12))
    static func mix(_ a: OrbPalette, _ b: OrbPalette, _ k: Double) -> OrbPalette {
        func m(_ x: SIMD3<Double>, _ y: SIMD3<Double>) -> SIMD3<Double> { x + (y - x) * k }
        return OrbPalette(sun: m(a.sun, b.sun), ember: m(a.ember, b.ember), band: m(a.band, b.band), core: m(a.core, b.core), base: m(a.base, b.base))
    }
    private func each(_ f: (SIMD3<Double>) -> SIMD3<Double>) -> OrbPalette {
        OrbPalette(sun: f(sun), ember: f(ember), band: f(band), core: f(core), base: base)
    }
    private static var cache: [String: OrbPalette] = [:]
    private static let zero = SIMD3<Double>(repeating: 0), one = SIMD3<Double>(repeating: 1)
    private static func luma(_ c: SIMD3<Double>) -> Double { 0.299 * c.x + 0.587 * c.y + 0.114 * c.z }

    /// a colour table's dots (1089 x 33: 33 slices side by side, red across, green down, blue from slice to slice)
    private static func dots(_ url: URL) -> [UInt8]? {
        guard let img = UIImage(contentsOfFile: url.path)?.cgImage, img.width == 1089, img.height == 33 else { return nil }
        var buf = [UInt8](repeating: 0, count: 1089 * 33 * 4)
        let ok: Bool = buf.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: 1089, height: 33, bitsPerComponent: 8, bytesPerRow: 1089 * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(img, in: CGRect(x: 0, y: 0, width: 1089, height: 33))
            return true
        }
        return ok ? buf : nil
    }
    private static func through(_ px: [UInt8], _ c: SIMD3<Double>, dim: Double) -> SIMD3<Double> {
        let u = (c * dim).clamped(lowerBound: zero, upperBound: one)
        let r = Int((u.x * 32).rounded()), g = Int((u.y * 32).rounded()), b = Int((u.z * 32).rounded())
        let o = (g * 1089 + r + 33 * b) * 4
        guard o + 2 < px.count else { return c }
        return SIMD3<Double>(Double(px[o]), Double(px[o + 1]), Double(px[o + 2])) / 255
    }
    /// what the table makes of a colour, brought back to the colour's own brightness and with the film's lean made
    /// stronger, so two films that differ a little on a photo differ plainly on a button this small
    private static func lean(_ px: [UInt8], _ c: SIMD3<Double>, dim: Double) -> SIMD3<Double> {
        var m = through(px, c, dim: dim)
        let lm = max(0.02, luma(m)), lc = luma(c)
        m = m * (lc / lm)
        let neutral = through(px, SIMD3<Double>(repeating: lc), dim: dim)
        let tint = neutral * (lc / max(0.02, luma(neutral))) - SIMD3<Double>(repeating: lc)      // what the film does to grey
        return (c + (m - c) * 2.0 + tint * 1.5).clamped(lowerBound: zero, upperBound: one)
    }
    /// the film's palette (kept once made)
    static func film(_ id: String) -> OrbPalette {
        if let p = cache[id] { return p }
        let stockID = id == "BW" ? "B&W" : id
        let st = WebData.stocks[stockID] ?? PhoneFilms.stocks[stockID]
        var p = plain
        if let st, st.bw > 0.5 {
            let tone = SIMD3<Double>(Double(st.tone[0]), Double(st.tone[1]), Double(st.tone[2]))
            p = plain.each { tone * luma($0) }
            p.base = SIMD3<Double>(repeating: 0.05)
        } else {
            let key: String? = FilmRenderer.measured[stockID] ?? ((st?.sf ?? false) ? (st?.lut ?? stockID) : nil)
            if let key, let url = Bundle.main.url(forResource: "sf_" + key, withExtension: "png"), let px = dots(url) {
                p = plain.each { lean(px, $0, dim: 0.854) }
            }
        }
        cache[id] = p
        return p
    }
    /// a LUT of the user's own (the same table layout, read straight)
    static func lut(_ id: String) -> OrbPalette {
        if let p = cache["lut:" + id] { return p }
        var p = plain
        if let px = dots(LutStore.file(id)) { p = plain.each { lean(px, $0, dim: 1) } }
        cache["lut:" + id] = p
        return p
    }
}

/// the orb's own clock: it runs faster while a clip is being shot, and never jumps when its speed changes
final class OrbClock {
    private var last: Date?
    private var phase = 0.0
    func tick(_ now: Date, speed: Double) -> Double {
        if let last { phase += min(0.1, max(0, now.timeIntervalSince(last))) * speed }
        last = now
        return phase
    }
}

struct ShutterOrb: View {
    let palette: OrbPalette
    var lively = false
    @State private var from = OrbPalette.plain
    @State private var to = OrbPalette.plain
    @State private var changed = Date.distantPast
    @State private var clock = OrbClock()
    @Environment(\.accessibilityReduceMotion) private var still

    private func blend(at now: Date) -> OrbPalette {
        if still { return to }
        let k = min(1, max(0, now.timeIntervalSince(changed) / 0.7)), e = k * k * (3 - 2 * k)
        return OrbPalette.mix(from, to, e)
    }
    var body: some View {
        // thirty pictures a second is plenty for a drift this slow, and costs little beside the camera's picture
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { tl in
            Canvas { ctx, size in
                let t = clock.tick(tl.date, speed: lively ? 2.4 : 1)
                Self.draw(&ctx, size, t, blend(at: tl.date), rim: !lively)
            }
        }
        .onAppear { from = palette; to = palette }
        .onChange(of: palette) { _, n in from = blend(at: Date()); to = n; changed = Date() }
        .accessibilityHidden(true)
    }

    private static func colour(_ c: SIMD3<Double>, _ a: Double) -> Color { Color(red: c.x, green: c.y, blue: c.z).opacity(a) }
    private static func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ p: OrbPalette, rim: Bool) {
        let w = Double(size.width), h = Double(size.height), r = min(w, h)
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colour(p.base, 1)))
        func blob(_ c: SIMD3<Double>, x: Double, y: Double, rx: Double, ry: Double, a: Double) {
            var g = ctx
            g.translateBy(x: w * x, y: h * y)
            g.scaleBy(x: 1, y: ry / rx)
            let rad = r * rx
            let fade = Gradient(stops: [.init(color: colour(c, a), location: 0), .init(color: colour(c, a * 0.6), location: 0.42),
                                        .init(color: colour(c, a * 0.18), location: 0.75), .init(color: colour(c, 0), location: 1)])
            g.fill(Path(ellipseIn: CGRect(x: -rad, y: -rad, width: rad * 2, height: rad * 2)),
                   with: .radialGradient(fade, center: .zero, startRadius: 0, endRadius: rad))
        }
        let s1 = sin(t * 0.31), s2 = sin(t * 0.47 + 1.3), s3 = sin(t * 0.73 + 2.1), s4 = cos(t * 0.23 + 0.4), s5 = sin(t * 0.59 + 4.0)
        let cross = sin(t * 0.19 + 0.7) * 0.8 + sin(t * 0.41 + 2.6) * 0.2        // the band's slow passage up and down
        blob(p.ember, x: 0.5 + 0.10 * s4, y: 0.80 + 0.07 * s2, rx: 0.66, ry: 0.42, a: 0.95)
        blob(p.sun, x: 0.5 + 0.09 * s3, y: 0.50 + 0.19 * s1, rx: 0.58 + 0.06 * s5, ry: 0.52 + 0.05 * s2, a: 1)
        blob(p.band, x: 0.5 + 0.06 * s5, y: 0.50 + 0.34 * cross, rx: 0.90, ry: 0.17 + 0.06 * s3, a: 0.78)
        blob(p.core, x: 0.5 + 0.12 * s2, y: 0.57 + 0.15 * s4, rx: 0.27 + 0.05 * s1, ry: 0.18 + 0.04 * s5, a: 0.95)
        if rim {
            // the ball's depth: darker toward its edge, as a glass ball is
            let depth = Gradient(stops: [.init(color: .black.opacity(0), location: 0), .init(color: .black.opacity(0), location: 0.62),
                                         .init(color: .black.opacity(0.22), location: 0.86), .init(color: .black.opacity(0.5), location: 1)])
            ctx.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: w, height: h)),
                     with: .radialGradient(depth, center: CGPoint(x: w / 2, y: h / 2), startRadius: 0, endRadius: r / 2))
            // the shine: a soft window of light high on the left, a small hard glint in it, and a thin return of light low on the right
            var shine = ctx
            shine.blendMode = .plusLighter
            shine.translateBy(x: w * 0.36, y: h * 0.25)
            shine.rotate(by: .degrees(-28))
            let soft = Gradient(stops: [.init(color: .white.opacity(0.34), location: 0), .init(color: .white.opacity(0.12), location: 0.6), .init(color: .white.opacity(0), location: 1)])
            shine.scaleBy(x: 1, y: 0.5)
            shine.fill(Path(ellipseIn: CGRect(x: -r * 0.3, y: -r * 0.3, width: r * 0.6, height: r * 0.6)),
                       with: .radialGradient(soft, center: .zero, startRadius: 0, endRadius: r * 0.3))
            let hard = Gradient(stops: [.init(color: .white.opacity(0.8), location: 0), .init(color: .white.opacity(0), location: 1)])
            shine.fill(Path(ellipseIn: CGRect(x: -r * 0.2, y: -r * 0.13, width: r * 0.16, height: r * 0.16)),
                       with: .radialGradient(hard, center: CGPoint(x: -r * 0.12, y: -r * 0.05), startRadius: 0, endRadius: r * 0.08))
            var low = ctx
            low.blendMode = .plusLighter
            let back = Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0), location: 0.04),
                                        .init(color: .white.opacity(0.45), location: 0.14), .init(color: .white.opacity(0), location: 0.26),
                                        .init(color: .white.opacity(0), location: 1)])
            low.stroke(Path(ellipseIn: CGRect(x: 3.2, y: 3.2, width: w - 6.4, height: h - 6.4)),
                       with: .conicGradient(back, center: CGPoint(x: w / 2, y: h / 2), angle: .radians(0.1)), lineWidth: 2.2)
            // the hairline rim: the lights' own colours, turning slowly
            let ring = Gradient(colors: [colour(p.sun, 1), colour(p.ember, 0.9), colour(p.band, 0.9), colour(p.core, 0.9), colour(p.sun, 1)])
            ctx.stroke(Path(ellipseIn: CGRect(x: 0.6, y: 0.6, width: w - 1.2, height: h - 1.2)),
                       with: .conicGradient(ring, center: CGPoint(x: w / 2, y: h / 2), angle: .radians(t * 0.25)), lineWidth: 1.2)
            // (10 Dec, Pulkit: "i want to see dispersion on the edges") light split into its colours where it leaves the
            // glass: red outermost, then green, then blue, each a hair further in, lit on two arcs that sway slowly
            let arcs: [(SIMD3<Double>, Double)] = [(.init(1.0, 0.22, 0.18), 1.6), (.init(0.45, 1.0, 0.40), 3.0), (.init(0.25, 0.50, 1.0), 4.4)]
            var g = ctx
            g.blendMode = .plusLighter
            for (c, inset) in arcs {
                let lit = Gradient(stops: [.init(color: colour(c, 0), location: 0), .init(color: colour(c, 0.8), location: 0.12),
                                           .init(color: colour(c, 0), location: 0.30), .init(color: colour(c, 0), location: 0.50),
                                           .init(color: colour(c, 0.55), location: 0.64), .init(color: colour(c, 0), location: 0.80),
                                           .init(color: colour(c, 0), location: 1)])
                g.stroke(Path(ellipseIn: CGRect(x: inset, y: inset, width: w - inset * 2, height: h - inset * 2)),
                         with: .conicGradient(lit, center: CGPoint(x: w / 2, y: h / 2), angle: .radians(2.2 + 0.35 * sin(t * 0.21))), lineWidth: 1.6)
            }
        }
    }
}

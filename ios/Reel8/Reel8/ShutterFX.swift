import SwiftUI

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

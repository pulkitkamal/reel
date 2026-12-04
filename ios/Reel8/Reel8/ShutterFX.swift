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
            .stroke(AngularGradient(stops: [.init(color: R8.accent.opacity(0), location: 0), .init(color: R8.accent, location: 0.42)], center: .center),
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

import SwiftUI
import UIKit

/// The film strip, to Pulkit's Figma (3 Dec), moving as the iPhone Camera app's mode strip.
/// Layout, as the Figma: five names in Body (13, −2% spacing), 19 apart; the one in use in a 36 high pill with 12 either side,
/// in orange; the next one each side at 60%, the one beyond at 30%; no more.
/// Movement: the strip follows the finger with a tick as each name reaches the middle, stretches at the ends,
/// and springs onto the nearest name when let go (a flick carries it further). The pill grows or shrinks to fit each name.
/// Tap a name to go to it; tap the one in the pill for its settings.
struct FilmScrubber: View {
    let names: [String]
    @Binding var index: Int
    var locked: Bool = false
    var onLocked: () -> Void = {}
    var onTapCurrent: () -> Void = {}

    @State private var f: CGFloat = -1            // which name is in the middle, with fractions while moving
    @State private var dragFrom: CGFloat?
    @State private var lastTick = -1

    static let accent = R8.accent
    private static let font = UIFont.preferredFont(forTextStyle: .footnote)        // Apple's footnote style, San Francisco
    private static let kern: CGFloat = R8.bodyKern
    private static let gap: CGFloat = 19          // between names (and between the pill and its neighbours)
    private static let pillPad: CGFloat = 12
    static let height: CGFloat = 48
    static let pillH: CGFloat = 44          // Apple's 44 point minimum, as the Camera app's lens
    private static let snap = Animation.spring(response: 0.42, dampingFraction: 0.8)

    var textW: [CGFloat] {
        names.map { ceil(NSAttributedString(string: $0, attributes: [.font: Self.font, .kern: Self.kern]).size().width) }
    }
    /// How much of the pill each name has at position f (1 for the one in the middle, shared between two while moving).
    func share(_ i: Int, _ f: CGFloat) -> CGFloat { max(0, 1 - abs(CGFloat(i) - f)) }
    /// Centre of each name along the strip, with the pill's extra room given to whichever name is under it.
    func centres(_ t: [CGFloat], _ f: CGFloat) -> [CGFloat] {
        var c: [CGFloat] = [], x: CGFloat = 0
        for i in t.indices {
            let w = t[i] + 2 * Self.pillPad * share(i, f)
            c.append(x + w / 2); x += w + Self.gap
        }
        return c
    }
    func centreAt(_ c: [CGFloat], _ f: CGFloat) -> CGFloat {
        guard !c.isEmpty else { return 0 }
        let a = max(0, min(CGFloat(c.count - 1), f)), i = Int(a.rounded(.down)), j = min(i + 1, c.count - 1), t = a - CGFloat(i)
        return c[i] + (c[j] - c[i]) * t + (f - a) * (Self.gap + 50)          // past the ends it keeps moving, for the stretch
    }
    func pillWidth(_ t: [CGFloat], _ f: CGFloat) -> CGFloat {
        guard !t.isEmpty else { return 80 }
        let a = max(0, min(CGFloat(t.count - 1), f)), i = Int(a.rounded(.down)), j = min(i + 1, t.count - 1), k = a - CGFloat(i)
        return t[i] + (t[j] - t[i]) * k + 2 * Self.pillPad
    }
    /// 1 in the pill, 0.6 for the next, 0.3 beyond, then gone: the Figma's five.
    func alpha(_ d: CGFloat) -> Double {
        Double(d <= 1 ? 1 - 0.4 * d : d <= 2 ? 0.6 - 0.3 * (d - 1) : max(0, 0.3 - 0.6 * (d - 2)))
    }

    var body: some View {
        GeometryReader { g in
            let t = textW, n = names.count
            let fp = f < 0 ? CGFloat(index) : f
            let c = centres(t, fp), mid = g.size.width / 2, shift = mid - centreAt(c, fp)
            let pressing = dragFrom != nil
            let spacing = t.isEmpty ? 60 : t.reduce(0, +) / CGFloat(t.count) + Self.gap + Self.pillPad

            StripDrawing(scrubber: self, f: fp, press: pressing ? 1 : 0, size: g.size)
            .frame(width: g.size.width, height: g.size.height)        // not clipped: a pressed lens may swell past the strip
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: pressing)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { pt in
                let x = pt.x - shift
                let i = c.indices.min { abs(c[$0] - x) < abs(c[$1] - x) } ?? index
                if i == index { onTapCurrent(); return }
                guard !locked else { onLocked(); return }
                UISelectionFeedbackGenerator().selectionChanged()
                index = i
            }
            .gesture(DragGesture(minimumDistance: 4)
                .onChanged { v in
                    guard !locked, n > 0 else { return }
                    if dragFrom == nil { dragFrom = fp; lastTick = Int(fp.rounded()) }
                    var q = (dragFrom ?? fp) - v.translation.width / spacing
                    if q < 0 { q *= 0.3 }                                              // stretch at the ends
                    if q > CGFloat(n - 1) { q = CGFloat(n - 1) + (q - CGFloat(n - 1)) * 0.3 }
                    f = q
                    let u = Int(max(0, min(CGFloat(n - 1), q)).rounded())
                    if u != lastTick { UISelectionFeedbackGenerator().selectionChanged(); lastTick = u }
                }
                .onEnded { v in
                    guard !locked, let from = dragFrom, n > 0 else { if abs(v.translation.width) > 20 { onLocked() }; return }
                    let target = Int(max(0, min(CGFloat(n - 1), from - v.predictedEndTranslation.width / spacing)).rounded())
                    if target != lastTick { UISelectionFeedbackGenerator().selectionChanged() }
                    dragFrom = nil
                    withAnimation(Self.snap) { f = CGFloat(target) }
                    index = target
                })
            .onAppear { f = CGFloat(index) }
            .onChange(of: index) { _, i in
                guard dragFrom == nil else { return }
                withAnimation(Self.snap) { f = CGFloat(i) }
            }
            .accessibilityElement()
            .accessibilityLabel("Film")
            .accessibilityValue(names.indices.contains(index) ? names[index] : "")
            .accessibilityAdjustableAction { d in
                guard !locked else { onLocked(); return }
                switch d {
                case .increment: if index < names.count - 1 { index += 1 }
                case .decrement: if index > 0 { index -= 1 }
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Settings") { onTapCurrent() }
        }
        .frame(height: Self.height)
    }

    func name(_ i: Int, color: Color) -> some View {
        Text(names[i])
            .font(Font(Self.font)).kerning(Self.kern)
            .foregroundStyle(color)
            .lineLimit(1).fixedSize()
            .frame(height: 20)
    }
}

/// Draws the strip for a position f, worked out afresh on every frame while f moves, so the names, their fading and the
/// pill's size all glide together into place.
private struct StripDrawing: View, Animatable {
    let scrubber: FilmScrubber
    var f: CGFloat
    var press: CGFloat                    // 0..1, a finger on the strip (animated, so the lens swells smoothly)
    let size: CGSize
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(f, press) } set { f = newValue.first; press = newValue.second } }

    /// The clock's wheel, turned on its side (3 Dec): the names sit round a drum. One that would lie x from the middle
    /// is carried round by the angle a = x / radius, so it shows at radius·sin(a) and turns away, shrinking and fading.
    private func wheel(_ x: CGFloat, _ mid: CGFloat) -> (x: CGFloat, a: CGFloat) {
        let r = max(min(mid * 0.62, 120), 1)          // a small drum, so names bunch up and turn away quickly
        let a = max(-1.5, min(1.5, x / r))
        return (mid + r * sin(a), a)
    }

    var body: some View {
        let s = scrubber, t = s.textW, n = s.names.count
        let c = s.centres(t, f), mid = size.width / 2, shift = mid - s.centreAt(c, f)
        let pw = s.pillWidth(t, f), h = FilmScrubber.pillH
        let pill = Capsule().size(width: pw, height: h).offset(x: mid - pw / 2, y: (size.height - h) / 2)
        // with Apple's glass, cream names show only near the lens's rim, where the glass bends them; inside it they are orange
        let iw = pw
        let inner = Capsule().size(width: iw, height: h).offset(x: mid - iw / 2, y: (size.height - h) / 2)
        let lens = LensOnly()
            .frame(width: pw, height: h)
            .scaleEffect(x: 1 + 0.12 * press, y: 1 + 0.32 * press)
            .position(x: mid, y: size.height / 2)
        ZStack {
            lens                                 // the glass pill, behind the names
            // The names: cream outside the pill (fading with distance), orange inside it; then all of them seen through the
            // lens, which enlarges them a touch inside and bends what crosses its rim, as the Camera app's mode lens does.
            ZStack {
                ZStack {
                    ForEach(0..<n, id: \.self) { i in
                        let w = wheel(c[i] + shift - mid, mid)
                        s.name(i, color: R8.text.opacity(Double(pow(max(0, cos(w.a)), 2.5))))
                            .scaleEffect(x: max(0.2, cos(w.a)), y: 0.86 + 0.14 * cos(w.a))     // as the clock wheel: narrower and a little shorter round the drum
                            .position(x: w.x, y: size.height / 2)
                            .opacity(abs(w.a) < 1.3 ? 1 : 0)
                    }
                }
                .frame(width: size.width, height: size.height)
                .mask(Rectangle().overlay(inner.fill(.black).blendMode(.destinationOut)).compositingGroup())
                ZStack {
                    ForEach(0..<n, id: \.self) { i in
                        let w = wheel(c[i] + shift - mid, mid)
                        s.name(i, color: R8.accent)
                            .scaleEffect(x: max(0.2, cos(w.a)), y: 0.86 + 0.14 * cos(w.a))     // as the clock wheel: narrower and a little shorter round the drum
                            .position(x: w.x, y: size.height / 2)
                            .opacity(abs(w.a) < 1.3 ? 1 : 0)
                    }
                }
                .frame(width: size.width, height: size.height)
                .mask(pill.fill(.black))
            }
            .frame(width: size.width, height: size.height)
            .layerEffect(ShaderLibrary.r8Lens(.float4(Float(mid), Float(size.height / 2), Float(pw / 2), Float(h / 2)), .float(9), .float(Float(press))),
                         maxSampleOffset: CGSize(width: 24, height: 24))
            .allowsHitTesting(false)
        }
    }
}

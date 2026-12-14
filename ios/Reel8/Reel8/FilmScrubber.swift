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
    var icons: [String] = []                      // each film's icon, shown beside the name once it is in the pill
    @Binding var index: Int
    var locked: Bool = false
    var onLocked: () -> Void = {}
    var onTapCurrent: () -> Void = {}
    /// (7 Dec, Pulkit: "edit can appear next to ember after a second or two, then pressing this acts as editing") when set,
    /// the chosen one's icon turns into this sign once the strip has been still a moment; a tap on the chosen one then edits
    var editIcon: String? = nil
    /// (7 Dec, Pulkit: "card should be swipable") a swipe that carries on past the last (+1) or the first (-1) name
    var onPastEnd: ((Int) -> Void)? = nil
    /// (7 Dec, Pulkit: "whole card slides") on the card the finger's sideways swipe moves the whole card, so the row only takes taps
    var noDrag = false
    @State private var showEdit = false
    /// (7 Dec, Pulkit: "setting pill inside the filter pill") 0...1: how far the small edit pill has come into the chosen pill
    var editK: CGFloat = 0
    static let editRoom: CGFloat = 30
    func edited(_ k: CGFloat) -> FilmScrubber { var c = self; c.editK = k; return c }
    func editW(_ i: Int) -> CGFloat { i == index ? Self.editRoom * editK : 0 }
    /// (6 Dec, Pulkit: "the burst, photo, and video toggle doesn't follow our magnetic snapping") the same strip for Easy's
    /// ways of shooting: those not chosen show only their sign; the chosen one its sign and name in the pill
    var iconsOnly = false
    var label = "Film"
    /// (8 Dec, Pulkit's "Instant" screenshot: "the top row will have text like this") no glass pill on the chosen one: its
    /// name and sign in orange, nothing behind them
    var plain = false
    var dots: [[Color]] = []                      // (7 Dec) looks: each one's colours, shown in place of an icon
    /// (7 Dec, Pulkit: "i want the Photo to fade out") icons only: 1 shows the chosen one's name, 0 leaves just its sign;
    /// the pill narrows to the sign as the name fades
    var nameK: CGFloat = 1
    var hugLeft = false
    func named(_ k: CGFloat) -> FilmScrubber { var c = self; c.nameK = k; return c }                           // (7 Dec, Pulkit's sketch) icons only: the group sits at the left, not the middle

    /// (10 Dec, Pulkit: "clubbed under film, once pressed they split into three. if i then press on instant, then they
    /// collapse again") the first groupN names are one family. fold 1: they stand as one name (groupName) in one place;
    /// fold 0: each has its own place. In between the family opens out, so the split is seen happening.
    /// (10 Dec, Pulkit's sketch: two pills, film cameras and the others) nothing chosen on this strip: no lens, every name
    /// plain; a tap or a scrub still picks one
    var none = false
    /// (10 Dec, Pulkit: "scrubbing between 8mm to 35 mm isn't as per our guidelines. too much space on the right side") a
    /// short row that always fits, built as the zoom selector under the picture: every name in a cell of the same width,
    /// the lens exactly one cell, nothing shifting as it moves, and the lens follows the finger
    var even = false
    static let cellPad: CGFloat = 14
    /// (12 Dec) a short plain strip (no pill) that always fits: every name, the gaps, the chosen one's sign and its air
    static func plainWidth(_ names: [String]) -> CGFloat {
        names.map(width).reduce(0, +) + gap * CGFloat(max(0, names.count - 1)) + iconW + 14 + 15   // (12 Dec 09:16) 14 before, 15 after: with the line's 4, the same 19 as between names
    }
    var groupN = 0
    var groupName = "Film"
    var fold: CGFloat = 0
    func folded(_ k: CGFloat) -> FilmScrubber { var c = self; c.fold = k; return c }
    /// a name's width on the strip at position f; a folded family shares the width of its one name
    func itemW(_ t: [CGFloat], _ i: Int, _ f: CGFloat) -> CGFloat {
        let w = base(t, i) + extra(t, i) * share(i, f)
        guard i < groupN, fold > 0 else { return w }
        return w * (1 - fold) + Self.width(groupName) / CGFloat(groupN) * fold
    }
    /// the first name a finger can land on: while folded, the family is one stop (its last name)
    var firstStop: CGFloat { groupN > 1 && fold > 0.5 ? CGFloat(groupN - 1) : 0 }

    @State private var f: CGFloat = -1            // which name is in the middle, with fractions while moving
    @State private var dragFrom: CGFloat?
    @State private var lastTick = -1
    @State private var atEdge = false
    @GestureState private var touching = false    // a finger is on the strip; goes back to false by itself, even if the swipe is taken away

    static let accent = R8.accent
    private static let font = UIFont.preferredFont(forTextStyle: .footnote)        // Apple's footnote style, San Francisco
    private static let kern: CGFloat = R8.bodyKern
    private static let gap: CGFloat = 19          // between names (and between the pill and its neighbours)
    private static let pillPad: CGFloat = 24          // room for the lens's slight magnification, so longer names (cortado) keep air
    // (5 Dec, Pulkit: "similar treatment as the zoom selector... these components are connected") the same build as the
    // zoom selector under it: a 44 glass capsule that holds the names, and a 36 glass lens inside it on the chosen one
    static let height: CGFloat = 44
    static let pillH: CGFloat = 36
    static let iconW: CGFloat = 22                // the icon (16) and its gap to the name (6)          // Apple's 44 point minimum, as the Camera app's lens
    private static let snap = Animation.spring(response: 0.42, dampingFraction: 0.8)

    /// each name's width, measured once (3 Dec): it was measured again on every frame of a swipe
    var textW: [CGFloat] { names.map(Self.width) }
    private static var widths: [String: CGFloat] = [:]
    private static func width(_ name: String) -> CGFloat {
        if let w = widths[name] { return w }
        let w = ceil(NSAttributedString(string: name, attributes: [.font: font, .kern: kern]).size().width)
        widths[name] = w
        return w
    }
    /// How much of the pill each name has at position f (1 for the one in the middle, shared between two while moving).
    func share(_ i: Int, _ f: CGFloat) -> CGFloat { max(0, 1 - abs(CGFloat(i) - f)) }
    static let signW: CGFloat = 16
    /// an item's width outside the pill, and what it gains inside it
    func base(_ t: [CGFloat], _ i: Int) -> CGFloat { even ? (t.max() ?? 0) + 2 * Self.cellPad : iconsOnly ? Self.signW : t[i] }
    func extra(_ t: [CGFloat], _ i: Int) -> CGFloat {
        if even { return 0 }
        if none { return 0 }
        if plain { return iconRoom + editW(i) }        // (8 Dec, Pulkit: "keep the spacing similar to super 8 <> plastic cam") no pill: no room for one
        return iconsOnly ? (6 + t[i]) * nameK + 2 * Self.pillPad : 2 * Self.pillPad + iconRoom + editW(i)
    }
    /// Centre of each name along the strip, with the pill's extra room given to whichever name is under it.
    /// (6 Dec, Pulkit: "too much blank space on the right") the icons-only strip, when all of it fits, spreads its
    /// signs evenly across the whole capsule instead of bunching them on the left.
    func centres(_ t: [CGFloat], _ f: CGFloat, _ width: CGFloat = 0) -> [CGFloat] {
        var gap = even ? 0 : Self.gap
        if iconsOnly, width > 0, t.count > 1 {
            let n = t.count
            let used = t.indices.reduce(CGFloat(0)) { $0 + base(t, $1) + extra(t, $1) * share($1, f) } + gap * CGFloat(n - 1)
            let pads = 14 * (1 - share(0, f)) + 14 * (1 - share(n - 1, f))
            let spare = width - pads - used
            if spare > 0 { gap += min(spare / CGFloat(n - 1), 4) }    // (7 Dec, Pulkit: "too much space between these") a little air only; the group is centred instead
        }
        var c: [CGFloat] = [], x: CGFloat = 0
        for i in t.indices {
            let w = itemW(t, i, f)
            c.append(x + w / 2); x += w + (i < groupN - 1 ? gap * (1 - fold) : gap)     // no gaps inside a folded family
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
        let wi = base(t, i) + extra(t, i), wj = base(t, j) + extra(t, j)
        return wi + (wj - wi) * k
    }
    var iconRoom: CGFloat { icons.isEmpty ? 0 : Self.iconW }
    /// (5 Dec, Pulkit: "a lot of empty space on the left side of the selected filter") Where the row of names sits. The chosen
    /// film used to be held in the exact middle, so with the first film chosen the whole left half was empty. Now the
    /// row behaves like any list: the chosen film is brought toward the middle only as far as the list can go, and the
    /// first film rests at the left end, the last at the right end. Returns the shift, and how far the list runs.
    func place(_ c: [CGFloat], _ t: [CGFloat], _ f: CGFloat, _ width: CGFloat) -> (shift: CGFloat, total: CGFloat) {
        let centred = width / 2 - centreAt(c, f)
        guard let lastC = c.last, let lastT = t.last else { return (centred, 0) }
        let n = t.count
        if even { let all = lastC + base(t, n - 1) / 2; return ((width - all) / 2, all) }      // the cells sit still, in the middle
        let total = lastC + (base(t, n - 1) + extra(t, n - 1) * share(n - 1, f)) / 2
        _ = lastT
        let bare = plain || none, padL = bare ? 14 : 14 * (1 - share(0, f)), padR = bare ? 14 : 14 * (1 - share(n - 1, f))     // a bare name keeps a little air; the pill sits at the edge
        if total + padL + padR <= width { return (iconsOnly && !hugLeft ? (width - total) / 2 : padL, total) }   // (7 Dec) the signs sit together in the middle
        return (min(padL, max(width - padR - total, centred)), total)
    }
    /// where name i sits: moved right by half the icon's room as it comes into the pill, so icon and name stay centred
    func nameX(_ c: [CGFloat], _ t: [CGFloat], _ i: Int, _ f: CGFloat) -> CGFloat {
        if iconsOnly { let k = share(i, f) * nameK, w = Self.signW + (6 + t[i]) * k; return c[i] - w / 2 + Self.signW + 6 + t[i] / 2 }
        // (12 Dec 09:16, Pulkit: "distance between 16mm 35mm is not the same as between plastic and instant") with nothing
        // chosen there is no sign beside the name, so it must not be moved right to make room for one (it was, by 11 points)
        if none { return c[i] }
        return c[i] + iconRoom * share(i, f) / 2 - editW(i) * share(i, f) / 2
    }
    func iconX(_ c: [CGFloat], _ t: [CGFloat], _ i: Int, _ f: CGFloat) -> CGFloat {
        if iconsOnly { let k = share(i, f) * nameK, w = Self.signW + (6 + t[i]) * k; return c[i] - w / 2 + Self.signW / 2 }
        return c[i] - (t[i] + iconRoom * share(i, f)) / 2 + 8 - editW(i) * share(i, f) / 2
    }
    @ViewBuilder func icon(_ i: Int, color: Color = R8.accent) -> some View {
        if dots.indices.contains(i), !dots[i].isEmpty {
            // (7 Dec) a look's own two colours, as a small round swatch beside its name
            Circle().fill(LinearGradient(colors: dots[i], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                .frame(width: 14, height: 14)
                .frame(width: 16, height: 20)
        } else {
            Image(systemName: icons.indices.contains(i) ? icons[i] : "film")
                .font(R8.iconSmall)
                .foregroundStyle(color)
                .frame(width: 16, height: 20)
                .shadow(color: .black.opacity(0.55), radius: 3, y: 1)
        }
    }
    /// 1 in the pill, 0.6 for the next, 0.3 beyond, then gone: the Figma's five.
    func alpha(_ d: CGFloat) -> Double {
        // (5 Dec) every film that fits in the capsule shows; the ends of the capsule do the fading now, not the distance
        none ? 0.6 : Double(d <= 1 ? 1 - 0.4 * d : 0.6)      // (10 Dec, Pulkit's screenshot: "pure white on the right pill") names not chosen are the same 60% cream in both pills
    }

    var body: some View {
        let _ = ScreenMeter.films += 1
        GeometryReader { g in
            let t = textW, n = names.count
            let fp = f < 0 ? CGFloat(index) : f
            let c = centres(t, fp, g.size.width), at = place(c, t, fp, g.size.width), shift = at.shift
            // the names fade only at an end where more films are waiting out of sight
            let moreLeft = shift < -2, moreRight = shift + at.total > g.size.width + 2
            let pressing = touching
            let spacing = iconsOnly ? Self.signW + Self.gap + 12 : (t.isEmpty ? 60 : t.reduce(0, +) / CGFloat(t.count) + Self.gap + Self.pillPad)
            // (7 Dec, Pulkit: "the scrubbing is inverse") when every way to shoot fits, nothing scrolls, so the pill follows
            // the finger, as a slider does; a strip that scrolls still moves under the finger, as the films do
            let follow = (iconsOnly || even) && !moreLeft && !moreRight
            let dir: CGFloat = follow ? -1 : 1
            let step = follow && n > 1 ? max(20, (c[n - 1] - c[0]) / CGFloat(n - 1)) : spacing

            StripDrawing(scrubber: self, f: fp, press: pressing ? 1 : 0, k: nameK, e: showEdit && editIcon != nil ? 1 : 0, fold: fold, size: g.size)
            .animation(Self.snap, value: fold)
            .frame(width: g.size.width, height: g.size.height)        // not clipped: a pressed lens may swell past the strip
            // the icons-only strip clears a little more at an end where its arrow sits, so the arrow has its own room
            // (14 Dec, Pulkit's screenshot: "ion3 500T", "Superia X-T" cut hard at the edge) the names row went from clear to
            // full in 0.1% of its width, a hard cut: it now fades over the outer sixth, so a name waiting there melts away
            .mask(LinearGradient(stops: [.init(color: moreLeft ? .clear : .black, location: 0),
                                         .init(color: moreLeft ? .clear : .black, location: iconsOnly ? 0.07 : 0.001),
                                         .init(color: .black, location: iconsOnly ? 0.2 : 0.16),
                                         .init(color: .black, location: iconsOnly ? 0.8 : 0.84),
                                         .init(color: moreRight ? .clear : .black, location: iconsOnly ? 0.93 : 0.999),
                                         .init(color: moreRight ? .clear : .black, location: 1)],
                                 startPoint: .leading, endPoint: .trailing)
                .padding(.vertical, -16)                              // taller than the row: the lens swells when pressed
                // (5 Dec, Pulkit: "velo pill is getting cut off") and wider at an end with nothing waiting: the first film's
                // lens rests at the very edge, and its swell was sliced flat there
                .padding(.leading, moreLeft ? 0 : -16).padding(.trailing, moreRight ? 0 : -16))
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: pressing)
            // (6 Dec, seen in the Simulator: burst, echo and loop were out of sight with nothing saying so) the icons-only
            // strip shows a small arrow at an end where more choices wait; the films row's cut-off names already say it
            .overlay(alignment: .trailing) {
                if iconsOnly && moreRight {
                    Image(systemName: "chevron.compact.right").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(R8.text.opacity(0.55)).padding(.trailing, 3).allowsHitTesting(false).transition(.opacity)
                }
            }
            .overlay(alignment: .leading) {
                if iconsOnly && moreLeft {
                    Image(systemName: "chevron.compact.left").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(R8.text.opacity(0.55)).padding(.leading, 3).allowsHitTesting(false).transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: moreRight)
            .animation(.easeOut(duration: 0.2), value: moreLeft)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { pt in
                // (8 Dec, Pulkit: "pressing the edit button on chai doesn't register and swipes right") the tap is read on the
                // strip as drawn, with the edit sign's room in the chosen pill (the drawing has it, the old reading did not), and
                // anywhere on the chosen pill, the edit sign at its right end included, is the chosen one
                let se = edited(showEdit && editIcon != nil ? 1 : 0)
                let ce = se.centres(t, fp, g.size.width), sh = se.place(ce, t, fp, g.size.width).shift
                let x = pt.x - sh
                // (14 Dec, Pulkit: "found myself accidentally pressing the selected filter instead of the shutter") where the
                // pill has a settings sign, only the sign opens settings (a 44 wide spot at the pill's right end); the rest of
                // the pill does nothing, so a thumb that misses the shutter loses nothing
                if !none, ce.indices.contains(index), abs(x - ce[index]) <= se.pillWidth(t, CGFloat(index)) / 2 + 4 {
                    if editIcon == nil { onTapCurrent(); return }
                    let right = ce[index] + se.pillWidth(t, CGFloat(index)) / 2
                    if showEdit, x >= right - 44 { onTapCurrent() }
                    return
                }
                let i = ce.indices.min { abs(ce[$0] - x) < abs(ce[$1] - x) } ?? index
                if !none, i == index { if editIcon == nil { onTapCurrent() }; return }
                guard !locked else { onLocked(); return }
                Haptics.tick()
                index = i
                // (14 Dec, Pulkit: "tapping more films feels like a bug": the pill stayed on the "More films" place, which then
                // left the row, half off the screen and empty) a place that does not become the chosen one (More films, Add a
                // LUT) sends the pill back to the one in use
                if index != i { withAnimation(Self.snap) { f = CGFloat(index) } }
            }
            .gesture(noDrag ? nil : DragGesture(minimumDistance: 4)
                .updating($touching) { _, on, _ in on = true }
                .onChanged { v in
                    guard !locked, n > 0 else { return }
                    if dragFrom == nil { dragFrom = fp; lastTick = Int(fp.rounded()); Haptics.prepare() }
                    var q = (dragFrom ?? fp) - dir * v.translation.width / step
                    let lo = firstStop
                    let past = q < lo || q > CGFloat(n - 1)
                    // stretch at the ends — (8 Dec, Pulkit's screenshot: kiwi's pill slid off the row's end and was cut flat while
                    // pulling past it) a short, firm give that never takes the pill past the row's edge
                    if q < lo { q = lo - min((lo - q) * 0.12, 0.12) }
                    if q > CGFloat(n - 1) { q = CGFloat(n - 1) + min((q - CGFloat(n - 1)) * 0.12, 0.12) }
                    if past && !atEdge { Haptics.edge() }                              // a soft bump: no more films that way
                    atEdge = past
                    f = q
                    let u = Int(max(lo, min(CGFloat(n - 1), q)).rounded())
                    if u != lastTick { Haptics.tick(); lastTick = u }
                }
                .onEnded { v in
                    guard !locked, let from = dragFrom, n > 0 else { if abs(v.translation.width) > 20 { onLocked() }; return }
                    let raw = from - dir * v.translation.width / step
                    if let past = onPastEnd {                                          // pulled well past an end: hand the swipe on
                        // (7 Dec, "a lot of false swipes") only when the row already sat at that end before this drag, and a long pull
                        if from > CGFloat(n - 1) - 0.05 && raw > CGFloat(n - 1) + 1.1 { past(1) }
                        else if from < firstStop + 0.05 && raw < firstStop - 1.1 { past(-1) }
                    }
                    let target = Int(max(firstStop, min(CGFloat(n - 1), from - dir * (follow ? v.translation.width : v.predictedEndTranslation.width) / step)).rounded())
                    if target != lastTick { Haptics.tick() }
                    atEdge = false
                    dragFrom = nil
                    withAnimation(Self.snap) { f = CGFloat(target) }
                    // (9 Dec, Pulkit: "scrubbing is fine - settling is janky") the film was chosen the instant the finger
                    // lifted, and changing film rebuilds the whole camera screen, right on top of the settle. Now the row
                    // settles first and the film is chosen as it comes to rest, unless a new drag has begun by then.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        guard dragFrom == nil, Int(f.rounded()) == target else { return }
                        index = target
                    }
                })
            // a swipe taken away half-way (a sheet opening, a call) never ends properly: the lens stayed swollen and
            // the strip stopped between two films. When the finger is gone, it settles on the nearest film.
            .onChange(of: touching) { _, on in
                guard !on else { return }
                DispatchQueue.main.async {
                    guard dragFrom != nil, n > 0 else { return }
                    let target = Int(max(firstStop, min(CGFloat(n - 1), f)).rounded())
                    dragFrom = nil; atEdge = false
                    withAnimation(Self.snap) { f = CGFloat(target) }
                    index = target
                }
            }
            .onAppear { f = CGFloat(index) }
            .onChange(of: index) { _, i in
                guard dragFrom == nil else { return }
                withAnimation(Self.snap) { f = CGFloat(i) }
            }
            .accessibilityElement()
            .accessibilityLabel(label)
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
        // the edit sign comes in once the strip has been still for a moment, and goes as soon as a finger moves it
        .task(id: "\(index) \(touching) \(locked)") {
            guard editIcon != nil else { return }
            if showEdit { withAnimation(.easeOut(duration: 0.15)) { showEdit = false } }
            guard !touching, !locked else { return }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { showEdit = true }
        }
    }

    func name(_ i: Int, color: Color) -> some View { word(names[i], color: color) }
    func word(_ text: String, color: Color) -> some View {
        Text(text)
            .font(Font(Self.font)).kerning(Self.kern)
            .foregroundStyle(color)
            .lineLimit(1).fixedSize()
            .shadow(color: .black.opacity(0.55), radius: 3, y: 1)       // readable over a bright picture, as the Camera app's text
            .frame(height: 20)
    }
}

/// Draws the strip for a position f, worked out afresh on every frame while f moves, so the names, their fading and the
/// pill's size all glide together into place.
private struct StripDrawing: View, Animatable {
    let scrubber: FilmScrubber
    var f: CGFloat
    var press: CGFloat                    // 0..1, a finger on the strip (animated, so the lens swells smoothly)
    var k: CGFloat                        // the chosen name's share, animated as it fades
    var e: CGFloat                        // (7 Dec) the edit pill coming in
    var fold: CGFloat = 0                 // (10 Dec) 1: the family stands as one name; 0: opened out
    let size: CGSize
    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>> {
        get { .init(.init(f, press), .init(k, .init(e, fold))) }
        set { f = newValue.first.first; press = newValue.first.second; k = newValue.second.first; e = newValue.second.second.first; fold = newValue.second.second.second }
    }

    var body: some View {
        let s = scrubber.named(k).edited(e).folded(fold)
        let t = s.textW, n = s.names.count
        let open: (Int) -> Double = { i in i < s.groupN ? Double(1 - fold) : 1 }       // a folded family's own names are out of sight
        let c = s.centres(t, f, size.width), shift = s.place(c, t, f, size.width).shift, mid = s.centreAt(c, f) + shift     // the lens rides on the chosen film
        let pw = s.pillWidth(t, f), h = FilmScrubber.pillH
        let pill = Capsule().size(width: pw, height: h).offset(x: mid - pw / 2, y: (size.height - h) / 2)
        // with Apple's glass, cream names show only near the lens's rim, where the glass bends them; inside it they are orange
        let iw = scrubber.plain ? pw + 12 : pw          // no pill: a little room so the orange name is never cut
        let inner = Capsule().size(width: iw, height: h).offset(x: mid - iw / 2, y: (size.height - h) / 2)
        // (9 Dec, Pulkit: "the app has gotten laggy, scrubbing between the filter feels janky") with every film on the row (no
        // limit of ten since 8 Dec) each frame drew every name twice, most of them off screen. Now only names that can be
        // seen are drawn, and inside the pill only the two or three near it.
        let px: (Int) -> CGFloat = { i in (s.iconsOnly ? s.iconX(c, t, i, f) : s.nameX(c, t, i, f)) + shift }
        let seen = (0..<n).filter { abs(px($0) - size.width / 2) < size.width / 2 + t[$0] + 60 }
        let near = seen.filter { abs(px($0) - mid) < pw / 2 + t[$0] / 2 + 40 }
        let lens = LensBody(press: press)     // the zoom selector's own lens, now that the row sits on black and not on the moving picture
            .frame(width: pw, height: h)
            .position(x: mid, y: size.height / 2)
        ZStack {
            if scrubber.plain || scrubber.none {
                Color.clear                      // (8 Dec, Pulkit's "reel 8" screenshot) nothing behind the chosen one: orange words only
            } else {
                lens                             // the glass pill, behind the names
            }
            // The names: cream outside the pill (fading with distance), orange inside it.
            // (6 Dec, Pulkit: the stray tiny "sage" on the pill's edge) the lens used to bend everything near its rim, so the
            // next film's name was pulled, squeezed, into the pill's edge. Now only what is inside the pill goes through the
            // lens; the names outside it stay plain and whole.
            ZStack {
                ZStack {
                    ForEach(seen, id: \.self) { i in
                        if s.iconsOnly {
                            s.icon(i, color: R8.text.opacity(s.alpha(abs(CGFloat(i) - f))))
                                .position(x: s.iconX(c, t, i, f) + shift, y: size.height / 2)
                        } else {
                            s.name(i, color: R8.text.opacity(s.alpha(abs(CGFloat(i) - f)))).opacity(open(i))
                                .position(x: s.nameX(c, t, i, f) + shift, y: size.height / 2)
                        }
                    }
                    // (10 Dec) the family's one name, in the place its members share while folded
                    if s.groupN > 1, n >= s.groupN, fold > 0.01 {
                        let l = c[0] - s.itemW(t, 0, f) / 2, r = c[s.groupN - 1] + s.itemW(t, s.groupN - 1, f) / 2
                        s.word(s.groupName, color: R8.text.opacity(s.alpha(max(0, f - CGFloat(s.groupN - 1))))).opacity(Double(fold))
                            .position(x: (l + r) / 2 + shift, y: size.height / 2)
                    }
                }
                .frame(width: size.width, height: size.height)
                .mask(Rectangle().overlay(inner.fill(.black).opacity(scrubber.none ? 0 : 1).blendMode(.destinationOut)).compositingGroup())
                ZStack {
                    ForEach(near, id: \.self) { i in
                        if s.iconsOnly {
                            s.icon(i).position(x: s.iconX(c, t, i, f) + shift, y: size.height / 2)
                            // (6 Dec, Pulkit: "the pill is getting clipped") while the pill slides only the signs move;
                            // the name comes in over the last part of the way, when the pill is wide enough to hold it
                            s.name(i, color: R8.accent).opacity(Double(max(0, (s.share(i, f) - 0.7) / 0.3) * s.nameK))
                                .position(x: s.nameX(c, t, i, f) + shift, y: size.height / 2)
                        } else {
                            s.name(i, color: R8.accent).opacity(open(i)).position(x: s.nameX(c, t, i, f) + shift, y: size.height / 2)
                            if s.iconRoom > 0 && s.share(i, f) > 0.01 {
                                s.icon(i)
                                    .opacity(Double(s.share(i, f)) * open(i))
                                    .scaleEffect(0.6 + 0.4 * s.share(i, f))
                                    .position(x: s.iconX(c, t, i, f) + shift, y: size.height / 2)
                            }
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .mask(scrubber.plain ? AnyShape(inner) : AnyShape(pill))
                .opacity(scrubber.none ? 0 : 1)
                // (8 Dec, Pulkit: "text is warping because of glass") with no pill there is no lens: the chosen name stays flat
                .layerEffect(ShaderLibrary.r8Lens(.float4(Float(mid), Float(size.height / 2), Float(pw / 2), Float(h / 2)), .float(9), .float(Float(press))),
                             maxSampleOffset: CGSize(width: 24, height: 24), isEnabled: !scrubber.plain)
                // (7 Dec) the small edit pill, inside the chosen pill's right end
                if e > 0.01, let sign = s.editIcon {
                    let d: CGFloat = 26, sh = s.share(s.index, f)
                    ZStack {
                        Circle().fill(R8.selectedPillColour)
                        Circle().strokeBorder(R8.accent.opacity(0.35), lineWidth: 1)
                        Image(systemName: sign).font(.system(size: 11, weight: .semibold)).foregroundStyle(R8.accent)
                    }
                    .frame(width: d, height: d)
                    .scaleEffect(0.5 + 0.5 * e)
                    .opacity(Double(e * sh))
                    .position(x: mid + pw / 2 - 5 - d / 2, y: size.height / 2)
                }
            }
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
        }
    }
}

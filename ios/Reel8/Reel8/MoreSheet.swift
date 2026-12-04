import SwiftUI
import UIKit

/// Settings (3 Dec, Pulkit's pick: mockup A). A short sheet so the live picture stays in sight.
/// The film's name on the left, put-back and done on the right; four tabs; under them one card with every
/// control of that tab showing at once. Spacing to Pulkit's system: 12 at the sides, 16 between blocks, 8 between items.
struct MoreSheet: View {
    @Binding var look: Look
    @ObservedObject var cam: CameraModel
    let film: Film
    @Binding var fps: Int
    @Binding var shape: String
    var recording: Bool
    /// (3 Dec, Pulkit's idea C) shown in place of the buttons under the picture, not as a sheet
    var inline = false
    var onDone: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @AppStorage("whiteBalance") private var whiteBalance = 0
    /// how tall the settings part is when shown under the picture: four settings, the rest scrolls
    static let inlineBodyH: CGFloat = 4 * 60 + 22         // (4 Dec) four settings, and the top of a fifth peeking when there is more
    static let tabIcons: [Tab: String] = [.look: "sparkles", .colour: "circle.lefthalf.filled", .wear: "film",
                                          .camera: "camera", .more: "ellipsis.circle", .lab: "flask"]
    static let icons: [String: String] = [
        "Grain": "circle.dotted", "Glow": "sun.max", "Bloom": "sun.haze", "Diffusion": "circle.circle",
        "Warmth": "thermometer.medium", "Cyan": "drop", "Magenta": "drop.halffull", "Yellow": "drop.fill",
        "Dark corners": "camera.aperture", "Flicker": "lightbulb", "Wobble": "water.waves", "Dust and hairs": "allergens", "Lens smudge": "hand.point.up",
        "Push / pull": "plusminus", "Colour punch": "paintpalette", "Expired film": "hourglass",
        "Bleach bypass": "drop.triangle", "Cross process": "arrow.triangle.swap", "Highlight roll-off": "sun.max.trianglebadge.exclamationmark",
        "Edge outline": "square.dashed", "Colour smear": "paintbrush.pointed", "Print": "photo",
        "Frame rate": "speedometer", "Shape": "rectangle", "White balance": "sun.min", "Auto exposure": "plusminus.circle",
        "Light leak when a clip starts": "bolt", "Film sound": "speaker.wave.2", "Camera whirr": "gearshape.2",
        "Roll countdown (3:20 a cartridge)": "timer", "Photo frame": "photo.on.rectangle", "Films in the strip": "square.stack",
    ]
    private func icon(_ name: String) -> some View {
        Image(systemName: Self.icons[name] ?? "slider.horizontal.3").font(.system(size: 15))
            .foregroundStyle(R8.text.opacity(0.7)).frame(width: 22)
    }
    private func named(_ name: String) -> some View {
        Text(name).font(.subheadline).lineLimit(1)
    }
    private func switchRow(_ name: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            named(name)
            Spacer(minLength: 8)
            Toggle(name, isOn: on).labelsHidden().toggleStyle(R8Switch()).fixedSize()
        }
        .frame(height: inline ? 60 : Self.rowH)
    }
    private var bodyH: CGFloat { inline ? Self.inlineBodyH + Self.barH + 14 : Self.labH }

    struct Effect: Identifiable {
        let name: String; let key: WritableKeyPath<Look, Float>; let lo: Float
        var left: String? = nil; var right: String? = nil
        var fmt: ((Float) -> String)? = nil
        var id: String { name }
    }
    enum Tab: String, CaseIterable { case look = "Look", colour = "Colour", wear = "Wear", camera = "Camera", more = "More", lab = "Lab" }
    static let effects: [Tab: [Effect]] = [
        .look: [Effect(name: "Grain", key: \.grain, lo: -1), Effect(name: "Glow", key: \.glow, lo: 0),
                Effect(name: "Bloom", key: \.bloom, lo: -1), Effect(name: "Diffusion", key: \.diffusion, lo: 0)],
        .colour: [Effect(name: "Warmth", key: \.filter, lo: -1, left: "Cool", right: "Warm"),
                  Effect(name: "Cyan", key: \.cyan, lo: -1, left: "Red", right: "Cyan"),
                  Effect(name: "Magenta", key: \.magenta, lo: -1, left: "Green", right: "Magenta"),
                  Effect(name: "Yellow", key: \.yellow, lo: -1, left: "Blue", right: "Yellow")],
        .wear: [Effect(name: "Dark corners", key: \.corners, lo: -1), Effect(name: "Flicker", key: \.flicker, lo: -1),
                Effect(name: "Wobble", key: \.wobble, lo: -1), Effect(name: "Dust and hairs", key: \.dust, lo: -1),
                Effect(name: "Lens smudge", key: \.smudge, lo: 0)],
        .lab: [Effect(name: "Push / pull", key: \.lab.push, lo: -1, fmt: { v in
                    let st = Double(v) * 2
                    return abs(st) < 0.05 ? "None" : String(format: st > 0 ? "Push %.1f stop" : "Pull %.1f stop", abs(st)) + (abs(st) > 1.05 ? "s" : "")
               }),
               Effect(name: "Colour punch", key: \.lab.punch, lo: -1, left: "Calmer", right: "Deeper"),
               Effect(name: "Expired film", key: \.lab.age, lo: 0),
               Effect(name: "Bleach bypass", key: \.lab.bypass, lo: 0),
               Effect(name: "Cross process", key: \.lab.cross, lo: 0),
               Effect(name: "Highlight roll-off", key: \.lab.rolloff, lo: 0),
               Effect(name: "Edge outline", key: \.lab.edge, lo: 0),
               Effect(name: "Colour smear", key: \.lab.smear, lo: 0)],
    ]

    @State private var tab: Tab = .look
    @Namespace private var tabNS
    // the extras (3 Dec), kept apart from the look so older saved looks still load
    @AppStorage("filmSound") private var filmSound = true
    @AppStorage("whirr") private var whirr = false
    @AppStorage("cartridge") private var cartridge = false
    @AppStorage("photoFrame") private var photoFrame = 0
    @AppStorage("favs") private var favs = ""
    @AppStorage("filmShow") private var filmShow = "all"
    @AppStorage("newUI") private var newUI = false
    private var starred: Bool { Self.favList(favs).contains(film.id) }
    static func favList(_ s: String) -> [String] { s.split(separator: ",").map(String.init) }
    // (4 Dec, Pulkit) "My films": the starred films ARE the strip, ten at most
    static let stackMax = 10
    static let starter = ["C200", "P160", "P800", "EKTAR", "MOCHA", "200T", "250D", "BW", "NEON", "VERITA"]
    enum StackChange { case added, removed, full, last }
    /// stars or un-stars a film; refuses an eleventh, and refuses to empty the strip
    static func toggle(_ id: String, in favs: inout String) -> StackChange {
        var l = favList(favs)
        if let i = l.firstIndex(of: id) {
            guard l.count > 1 else { return .last }
            l.remove(at: i); favs = l.joined(separator: ","); return .removed
        }
        guard l.count < stackMax else { return .full }
        l.append(id); favs = l.joined(separator: ","); return .added
    }
    @State private var pickFilms = false

    static let back = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)     // the back pills' colour
    static let chosen = Color(red: 0x3F / 255.0, green: 0x26 / 255.0, blue: 0x08 / 255.0)   // the selected pill's colour
    static let rowH: CGFloat = 52
    // The redo (3 Dec, mockup v2): on black, no cards; light text tabs with an orange dot; ruler sliders.
    // Room to breathe: 20 at the sides, 28 under the sheet's top, 28 to the tabs, 18 between settings.
    private static let top: CGFloat = 28, side: CGFloat = 20, headH: CGFloat = 40, tabsH: CGFloat = 34, settingH: CGFloat = 66, hintH: CGFloat = 44
    /// the sheet fits the tab that is open, so there is never empty space at the bottom
    static func height(_ t: Tab) -> CGFloat {
        let body: CGFloat = t == .camera ? 5 * rowH + 8 + 36 : t == .more ? 5 * rowH + 8 : t == .lab ? labH + 8 : CGFloat(effects[t]?.count ?? 4) * settingH + hintH
        return top + headH + 28 + tabsH + 8 + body + 12
    }
    static let height: CGFloat = height(.look)
    private static let labH: CGFloat = 5 * settingH + 8          // the Lab scrolls: it has more than fits

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !inline {
                header
                Spacer().frame(height: 28)
            }
            if !inline { tabs; Spacer().frame(height: 8) }
            if tab == .lab { labCard }
            else if inline {
                ScrollView(.vertical) { tabContent.padding(.trailing, 4).padding(.bottom, Self.barH + 14) }
                    .frame(height: bodyH)
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicatorsFlash(trigger: tab)            // a thin bar shows for a moment when a tab opens, if there is more below
                    .scrollIndicatorsFlash(onAppear: true)
                    .mask(fade)
            } else { tabContent }
            if !inline { Spacer(minLength: 0) }
        }
        .overlay(alignment: .bottom) { if inline { tabBar } }
        .padding(.horizontal, inline ? 8 : Self.side).padding(.top, inline ? 0 : Self.top).padding(.bottom, inline ? 4 : 0)
        .foregroundStyle(R8.text)
        .background(Color.black)
        .preferredColorScheme(.dark)
        .presentationDetents([.height(Self.height(tab))])
        .animation(.spring(response: 0.35, dampingFraction: 0.9), value: tab)
    }

    /// Favourite, Reset and Done, each in words (4 Dec)
    private var actions: some View {
        HStack(spacing: 8) {
            Button {
                var l = Self.favList(favs)
                if let i = l.firstIndex(of: film.id) { l.remove(at: i) } else { l.append(film.id) }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { favs = l.joined(separator: ",") }
                Haptics.tick()
            } label: {
                Label("Favourite", systemImage: starred ? "star.fill" : "star")
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(starred ? R8.accent : R8.text)
                    .modifier(ActionPill())
            }
            .buttonStyle(GlassPress())
            .accessibilityValue(starred ? "On" : "Off")
            Button { withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = look.resetEffects() }; Haptics.reset() } label: {
                Label("Reset", systemImage: "arrow.counterclockwise").foregroundStyle(R8.text).modifier(ActionPill())
            }
            .buttonStyle(GlassPress())
            .accessibilityHint("Puts every effect back")
            Spacer(minLength: 8)
            Button { if let onDone { onDone() } else { dismiss() } } label: {
                Text("Done").font(.subheadline.weight(.semibold)).foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                    .padding(.horizontal, 20).frame(height: 36)
                    .background(Capsule().fill(R8.accent))
            }
            .buttonStyle(GlassPress())
        }
    }

    @ViewBuilder private var tabContent: some View {
        if tab == .camera { cameraCard } else if tab == .more { moreCard } else { sliders(Self.effects[tab] ?? []) }
    }
    private var fade: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.05),
                               .init(color: .black, location: inline ? 1 : 0.95), .init(color: inline ? .black : .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    // MARK: - the film's name on the left; put back and done on the right
    private var header: some View {
        FilmHeader(film: film)
    }

    // MARK: - the four tabs: words, the open one bright with an orange dot under it
    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { t in
                let on = tab == t
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { tab = t }; tick() } label: {
                    VStack(spacing: 5) {
                        Image(systemName: Self.tabIcons[t] ?? "circle").font(.system(size: 18))
                            .symbolEffect(.bounce, value: on)
                            .frame(height: 22)
                        Text(t.rawValue).font(.caption.weight(on ? .semibold : .regular))
                    }
                    .foregroundStyle(on ? R8.accent : R8.text.opacity(0.45))
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.rawValue)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.1)).frame(height: 0.5) }
    }

    /// (4 Dec, Pulkit) the tabs float at the foot in liquid glass, with the settings sliding under them: one bar for
    /// Look, Colour, Wear, Camera and Lab, and More as its own round button to the right. The open tab is orange.
    private func tabItem(_ t: Tab) -> some View {
        let on = tab == t
        return Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { tab = t }; tick() } label: {
            VStack(spacing: 4) {
                Image(systemName: Self.tabIcons[t] ?? "circle").font(.system(size: 18))
                    .symbolEffect(.bounce, value: on)
                    .frame(height: 22)
                Text(t.rawValue).font(.system(size: 10.5, weight: on ? .semibold : .regular))
            }
            .foregroundStyle(on ? R8.accent : R8.text.opacity(0.6))
            .frame(maxWidth: .infinity).frame(height: Self.barH).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.rawValue)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    static let barH: CGFloat = 60
    static let barTint = Color(white: 0.5).opacity(0.22)
    /// (4 Dec, Pulkit) the same liquid glass as the buttons under the viewfinder: the dark glass pill behind, and the
    /// lens that sits under the chosen tab, slides to the next one and bends what is under it. The bar reaches the
    /// picture's own left and right edges.
    private var tabBar: some View {
        let main = Tab.allCases.filter { $0 != .more }, lensH = Self.barH - 8
        return HStack(spacing: 8) {
            GeometryReader { g in
                let slot = (g.size.width - 8) / CGFloat(main.count), idx = main.firstIndex(of: tab)
                let x = 4 + slot * CGFloat(idx ?? 0)
                ZStack(alignment: .leading) {
                    LensBody(press: 0).frame(width: slot, height: lensH).offset(x: x).opacity(idx == nil ? 0 : 1)
                    HStack(spacing: 0) { ForEach(main, id: \.self) { t in tabItem(t) } }
                        .padding(.horizontal, 4)
                        .r8Lens(centre: CGPoint(x: x + slot / 2, y: Self.barH / 2),
                                half: idx == nil ? .zero : CGSize(width: slot / 2, height: lensH / 2), press: 0)
                }
                .frame(width: g.size.width, height: Self.barH, alignment: .leading)
                .containerGlass(Capsule())
            }
            .frame(height: Self.barH)
            ZStack {
                LensBody(press: 0).frame(width: lensH, height: lensH).opacity(tab == .more ? 1 : 0)
                tabItem(.more)
            }
            .frame(width: Self.barH, height: Self.barH)
            .containerGlass(Circle())
        }
        .padding(.horizontal, -8).padding(.bottom, 2)             // out to the picture's edges
    }

    // MARK: - the sliders, straight on black
    private func sliders(_ list: [Effect]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(list) { e in sliderRow(e) }
            if !inline { Text("Hold the picture to see it without the effects")
                .font(.caption).foregroundStyle(R8.text.opacity(0.35))
                .frame(maxWidth: .infinity).frame(height: Self.hintH) }
        }
    }

    private func sliderRow(_ e: Effect) -> some View {
        let v = look[keyPath: e.key]
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                named(e.name)
                Spacer()
                Text(label(e, v)).font(.footnote.monospaced())
                    .contentTransition(.numericText(value: Double(v)))                 // the number rolls
                    .animation(.snappy(duration: 0.2), value: v)
                    .foregroundStyle(abs(v) < 0.005 ? R8.text.opacity(0.35) : R8.accent)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { look[keyPath: e.key] = 0 }; tick() }   // double-tap the name to put it back
            RulerSlider(value: Binding(get: { look[keyPath: e.key] }, set: { look[keyPath: e.key] = $0 }), lo: e.lo)
                .frame(height: 22)
                .accessibilityElement()
                .accessibilityLabel(e.name)
                .accessibilityValue(label(e, v))
                .accessibilityAdjustableAction { d in
                    let step: Float = d == .increment ? 0.05 : -0.05
                    look[keyPath: e.key] = min(1, max(e.lo, ((v + step) * 100).rounded() / 100))
                }
        }
        .frame(height: inline ? 60 : Self.settingH, alignment: .bottom)
    }

    private func label(_ e: Effect, _ v: Float) -> String {
        let n = Int((v * 100).rounded())
        if let f = e.fmt { return f(v) }
        if let l = e.left, let r = e.right { return n == 0 ? "None" : n > 0 ? "\(r) \(n)" : "\(l) \(-n)" }
        return e.lo < 0 && n > 0 ? "+\(n)" : "\(n)"
    }

    // MARK: - camera: frame rate, shape, switches; the film credit under the card
    private var cameraCard: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                pillRow("Frame rate", ["18", "24"], selected: fps == 18 ? 0 : 1) { i in guard !recording else { return }; fps = i == 0 ? 18 : 24 }
                divider
                pillRow("Shape", ["1:1", "4:3", "16:9"], selected: ["1:1", "4:3", "16:9"].firstIndex(of: shape) ?? 1) { i in
                    guard !recording else { return }; shape = ["1:1", "4:3", "16:9"][i]
                }
                divider
                pillRow("White balance", ["Auto", "Sun", "Cloud", "Lamp"], selected: whiteBalance) { i in whiteBalance = i; cam.setWhiteBalance(i) }
                divider
                switchRow("Auto exposure", $look.autoExposure)
                divider
                switchRow("Light leak when a clip starts", $look.leak)
            }
            .tint(R8.accent)
            .padding(.top, inline ? 0 : 8)       // under the picture the five rows fit exactly, so the Camera tab does not scroll by a hair
        }
    }

    // MARK: - more: sound, the roll, photo frames, which films the strip shows
    private var moreCard: some View {
        VStack(spacing: 0) {
            Button { pickFilms = true; tick() } label: {
                HStack(spacing: 6) {
                    named("My films")
                    Spacer()
                    Text("\(Self.favList(favs).count) of \(Self.stackMax)").font(.footnote.monospacedDigit()).foregroundStyle(R8.accent)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(R8.text.opacity(0.4))
                }
                .frame(height: inline ? 60 : Self.rowH).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $pickFilms) { FilmPicker(cam: cam, current: film, recording: recording) }
            divider
            switchRow("Film sound", $filmSound)
            divider
            switchRow("Camera whirr", $whirr)
            divider
            switchRow("Roll countdown", $cartridge)
            divider
            pillRow("Photo frame", ["None", "Film", "Date"], selected: photoFrame) { i in photoFrame = i }
            Text("Film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0).")
                .font(.caption2).foregroundStyle(R8.text.opacity(0.4)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity).padding(.vertical, 16)
        }
        .tint(R8.accent)
        .padding(.top, inline ? 0 : 8)
    }

    // MARK: - the Lab (3 Dec): darkroom choices for people who want them. All off to start; the camera stays point and shoot
    private var labCard: some View {
        let can = Lab.negative[film.id] != nil, pr = look.lab.print
        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                if can {                                        // (4 Dec) no greyed-out bar: a film with no print choice shows no Print row
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            named("Print")
                            Spacer()
                            Text(Lab.prints[min(pr, Lab.prints.count - 1)].about).font(.caption).foregroundStyle(R8.accent).lineLimit(1)
                        }
                        HStack(spacing: 0) {
                            ForEach(Lab.prints.indices, id: \.self) { i in
                                let on = i == pr
                                Button { withAnimation(.snappy(duration: 0.25)) { look.lab.print = i }; tick() } label: {
                                    Text(Lab.prints[i].short).font(.footnote.weight(on ? .semibold : .regular))
                                        .foregroundStyle(on ? Color(red: 0.1, green: 0.06, blue: 0.02) : R8.text.opacity(0.75))
                                        .frame(maxWidth: .infinity).frame(height: 30)
                                        .background { if on { Capsule().fill(R8.accent) } }
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                    .padding(.top, 14).padding(.bottom, 6)
                }
                ForEach(Self.effects[.lab] ?? []) { e in sliderRow(e) }
                Text("Prints are spektrafilm's measured print films and papers (Andrea Volpato, CC BY-SA 4.0).")
                    .font(.caption2).foregroundStyle(R8.text.opacity(0.4)).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    .padding(.vertical, 12)
            }
            .padding(.bottom, inline ? Self.barH + 14 : 0)
        }
        .frame(height: bodyH)
        .scrollIndicatorsFlash(onAppear: true)
        .mask(fade)
        .padding(.top, inline ? 0 : 8)
    }

    private var divider: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }

    private func pillRow(_ name: String, _ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            named(name)
            Spacer(minLength: 12)
            HStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { i in
                    let on = i == selected
                    Button { pick(i); tick() } label: {
                        Text(items[i]).font(.footnote.weight(on ? .semibold : .regular)).monospacedDigit()
                            .foregroundStyle(on ? Color(red: 0.1, green: 0.06, blue: 0.02) : R8.text.opacity(0.75))
                            .frame(maxWidth: .infinity).frame(height: 30)
                            .background { if on { Capsule().fill(R8.accent) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .frame(width: 216)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .opacity(recording ? 0.5 : 1)
        }
        .frame(height: inline ? 60 : Self.rowH)
    }

    private func tick() { Haptics.tick() }
}

/// The ruler slider (3 Dec, mockup v2): fine tick marks like a lens ring, lit orange from zero to the value,
/// a taller mark at zero for settings that go both ways, and a thin cream marker. Drag anywhere along it.
struct RulerSlider: View {
    @Binding var value: Float
    let lo: Float

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 4, x0: CGFloat = 2
            RulerDrawing(value: CGFloat(value), lo: lo)
                .overlay(SidewaysDrag { x in
                    let t = Float(max(0, min(1, (x - x0) / max(w, 1))))
                    var v = ((lo + t * (1 - lo)) * 100).rounded() / 100
                    if abs(v) < 0.03 { v = 0 }                     // a little catch at zero
                    if v != value {
                        let ta = Int((value * 10).rounded(.down)), tb = Int((v * 10).rounded(.down))
                        if v == 0 { Haptics.notch() }                       // back through zero
                        else if v == lo || v == 1 { Haptics.edge() }        // the end
                        else if ta != tb { Haptics.tick() }                 // every 10
                        value = v
                    }
                })
        }
    }
}

/// The ruler itself, drawn for a value that can glide (so "put back" sweeps the marker home instead of jumping).
private struct RulerDrawing: View, Animatable {
    var value: CGFloat
    let lo: Float
    var animatableData: CGFloat { get { value } set { value = newValue } }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width - 4, x0: CGFloat = 2, v = Float(value)
            let n = 100                                               // (4 Dec) the same fine ticks on every slider, one way or two
            let a = min(v, max(lo, 0)), b = max(v, max(lo, 0))
            for i in 0...n {
                let t = lo + Float(i) / Float(n) * (1 - lo)
                let x = x0 + CGFloat(Float(i) / Float(n)) * w
                let lit = t >= a - 0.001 && t <= b + 0.001 && abs(v) > 0.005
                let tall = i % 10 == 0
                let h: CGFloat = tall ? 10 : 6
                ctx.fill(Path(CGRect(x: x - 0.5, y: (size.height - h) / 2, width: 1, height: h)),
                         with: .color(lit ? R8.accent : Color.white.opacity(0.22)))
            }
            if lo < 0 {
                let xz = x0 + CGFloat((0 - lo) / (1 - lo)) * w
                ctx.fill(Path(roundedRect: CGRect(x: xz - 1, y: (size.height - 16) / 2, width: 2, height: 16), cornerRadius: 1), with: .color(Color.white.opacity(0.4)))
            }
            let xv = x0 + CGFloat((v - lo) / (1 - lo)) * w
            ctx.fill(Path(roundedRect: CGRect(x: xv - 2, y: 0, width: 4, height: size.height), cornerRadius: 2), with: .color(R8.text))
        }
    }
}


/// (4 Dec) A drag that only starts when the finger moves sideways. Up-or-down never starts it, so the list underneath
/// scrolls as if the slider were not there (SwiftUI's own drag, even "simultaneous", made the list stick).
struct SidewaysDrag: UIViewRepresentable {
    var changed: (CGFloat) -> Void
    func makeCoordinator() -> C { C(self) }
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.backgroundColor = .clear
        let p = UIPanGestureRecognizer(target: context.coordinator, action: #selector(C.pan(_:)))
        p.delegate = context.coordinator
        v.addGestureRecognizer(p)
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.p = self }
    final class C: NSObject, UIGestureRecognizerDelegate {
        var p: SidewaysDrag
        init(_ p: SidewaysDrag) { self.p = p }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            if g.state == .began || g.state == .changed { p.changed(g.location(in: g.view).x) }
        }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }
    }
}


/// The film's name, its words and the real film it is based on, on the foot of the picture (4 Dec, Pulkit's pick:
/// "the clear version"). The buttons live in a row under the picture, each saying what it does.
struct FilmHeader: View {
    let film: Film

    /// "Everyday snaps, fresh greens. In the spirit of Fujicolor C200" -> ("Everyday snaps, fresh greens.", "Fujicolor C200")
    static func split(_ about: String) -> (words: String, stock: String?) {
        guard let r = about.range(of: ". In the spirit of ") else { return (about, nil) }
        return (String(about[..<r.lowerBound]) + ".", String(about[r.upperBound...]))
    }

    var body: some View {
        let (words, stock) = Self.split(film.about)
        VStack(alignment: .leading, spacing: 3) {
            Text(film.name.capitalized).font(.title2.weight(.semibold))
            Text(words).font(.subheadline).foregroundStyle(R8.text.opacity(0.8))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if let stock {
                // (4 Dec, Pulkit) the film stock in capitals and a fixed-width face, like the readouts on a camera
                (Text("Based on ").font(.footnote).foregroundStyle(R8.text.opacity(0.6))
                 + Text(stock.uppercased()).font(.system(size: 10.5, weight: .medium, design: .monospaced)).kerning(0.6).foregroundStyle(R8.accent))
                    .padding(.top, 2)
            }
        }
        .foregroundStyle(R8.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 18).padding(.trailing, 110).padding(.bottom, 16)   // room on the right for reset and done
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// (4 Dec, Pulkit) Reset and Done side by side at the foot of the picture, on the right
struct FinderActions: View {
    @Binding var look: Look
    var onDone: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button { withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = look.resetEffects() }; Haptics.reset() } label: {
                Image(systemName: "arrow.counterclockwise").resizable().scaledToFit().foregroundStyle(R8.text)
                    .modifier(RoundAction(fill: RoundAction.grey, glyph: 16))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Reset every effect")
            Button(action: onDone) {
                Image(systemName: "checkmark").resizable().scaledToFit().foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                    .modifier(RoundAction(fill: R8.accent, glyph: 13))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Done")
        }
    }
}

/// (4 Dec, Pulkit) The star in the top-right corner of the picture: in "My films" or not
struct FinderStar: View {
    let film: Film
    var say: (String) -> Void = { _ in }
    @AppStorage("favs") private var favs = ""
    private var starred: Bool { MoreSheet.favList(favs).contains(film.id) }

    var body: some View {
        Button {
            var f = favs
            switch MoreSheet.toggle(film.id, in: &f) {
            case .full: Haptics.edge(); say("My films is full (\(MoreSheet.stackMax)). Remove one first.")
            case .last: Haptics.edge(); say("Keep at least one film.")
            default: withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { favs = f }; Haptics.tick()
            }
        } label: {
            Image(systemName: starred ? "star.fill" : "star").resizable().scaledToFit()
                .contentTransition(.symbolEffect(.replace)).symbolEffect(.bounce, value: starred)
                .foregroundStyle(starred ? R8.accent : R8.text)
                .modifier(RoundAction(fill: RoundAction.grey, glyph: 16))
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(starred ? "Remove from My films" : "Add to My films")
    }
}

/// (4 Dec, Pulkit) Every film as a wall of pictures, two columns of different heights (his pick). Each picture is what
/// the camera sees right now through that film. Tap to put a film in the strip or take it out; ten at most.
struct FilmPicker: View {
    let cam: CameraModel
    let current: Film
    var recording = false
    @AppStorage("favs") private var favs = ""
    @Environment(\.dismiss) private var dismiss
    @State private var nudge = 0
    @State private var shots: [String: UIImage] = FilmPicker.kept
    /// the last pictures, so the wall is full at once the next time it opens
    private static var kept: [String: UIImage] = [:]

    static func group(_ f: Film) -> Int {
        switch f.family {
        case "latte": return 2
        case "bw": return 3
        case "odd": return 4
        default: return f.about.contains("In the spirit of") ? 0 : 1
        }
    }
    /// real films first, then everyday, latte, black and white, odd
    private static let films: [Film] = Films.all.enumerated().sorted { (group($0.element), $0.offset) < (group($1.element), $1.offset) }.map { $0.element }
    /// two heights only, in a steady pattern: tall beside short, then short beside tall
    static let tall: CGFloat = 230, short: CGFloat = 160
    static func height(row: Int, col: Int) -> CGFloat { (row + col) % 2 == 0 ? tall : short }
    private static let columns: [[(film: Film, h: CGFloat)]] = {
        var cols: [[(film: Film, h: CGFloat)]] = [[], []]
        for (k, f) in films.enumerated() { let c = k % 2; cols[c].append((f, height(row: cols[c].count, col: c))) }
        return cols
    }()

    var body: some View {
        let mine = MoreSheet.favList(favs), full = mine.count >= MoreSheet.stackMax
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("My films").font(.title2.weight(.semibold))
                    (Text("\(mine.count) of \(MoreSheet.stackMax)").foregroundStyle(R8.accent)
                     + Text(full ? "  Remove one to add another" : "  in your film strip").foregroundStyle(R8.text.opacity(0.55)))
                        .font(.footnote)
                        .modifier(Shake(n: CGFloat(nudge)))
                }
                Spacer()
                Button { dismiss() } label: { Text("Done").font(.body.weight(.semibold)).foregroundStyle(R8.accent) }
            }
            .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 2)
            ScrollView {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(0..<2, id: \.self) { c in
                        LazyVStack(spacing: 8) {
                            ForEach(Self.columns[c], id: \.film.id) { e in card(e.film, e.h, on: mine.contains(e.film.id), full: full) }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 48)
            }
            // (4 Dec, Pulkit) the pictures fade into black at the top and the foot, never cut off hard
            .mask(VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 28)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 56)
            })
            .ignoresSafeArea(edges: .bottom)
        }
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { await shoot() }
        .onDisappear { cam.renderer?.film = current; cam.holdPicture(false) }           // whatever happens, the camera goes back to its film
    }

    private func card(_ f: Film, _ h: CGFloat, on: Bool, full: Bool) -> some View {
        let stock = FilmHeader.split(f.about).stock
        return Button {
            var s = favs
            switch MoreSheet.toggle(f.id, in: &s) {
            case .full, .last: Haptics.edge(); withAnimation(.linear(duration: 0.35)) { nudge += 1 }
            default: withAnimation(.snappy(duration: 0.2)) { favs = s }; Haptics.tick()
            }
        } label: {
            Color(white: 0.1)
                .frame(maxWidth: .infinity).frame(height: h)
                .overlay {
                    if let im = shots[f.id] { Image(uiImage: im).resizable().scaledToFill().transition(.opacity) }
                    else { Image(systemName: f.icon).font(.system(size: 22)).foregroundStyle(R8.text.opacity(0.25)) }
                }
                .overlay(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.name.capitalized).font(.subheadline.weight(.semibold))
                        if let stock {
                            Text(stock.uppercased()).font(.system(size: 9, weight: .medium, design: .monospaced)).kerning(0.6)
                                .foregroundStyle(R8.text.opacity(0.75)).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.bottom, 9).padding(.top, 26)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                }
                .overlay(alignment: .topTrailing) {                 // a star only on the films in the strip; the rest stay clean
                    if on {
                        Image(systemName: "star.fill").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(R8.accent))
                            .padding(8)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(!on && full ? 0.45 : 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(f.name)
        .accessibilityValue(on ? "In My films" : "Not in My films")
    }

    /// One small picture per film: the camera is switched to each film in turn for a moment (the wall covers the
    /// picture meanwhile), then put back. Never while a clip is being recorded: that would change the clip.
    private func shoot() async {
        guard !recording, let r = cam.renderer else { return }
        cam.holdPicture(true)                                               // one picture, shown through every film
        defer { cam.holdPicture(false) }
        for f in Self.films {
            if Task.isCancelled { break }
            r.film = f
            try? await Task.sleep(nanoseconds: 160_000_000)                 // a few frames, so the film has settled
            let im: UIImage? = await withCheckedContinuation { c in r.takePhoto { c.resume(returning: $0) } }
            if let small = await im?.byPreparingThumbnail(ofSize: CGSize(width: 360, height: 640)) {
                withAnimation(.easeOut(duration: 0.2)) { shots[f.id] = small }
                Self.kept[f.id] = small
            }
        }
        r.film = current
    }
}

/// a small sideways shake, for "no, it is full"
private struct Shake: GeometryEffect {
    var n: CGFloat
    var animatableData: CGFloat { get { n } set { n = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(n * .pi * 4), y: 0))
    }
}

private struct RoundAction: ViewModifier {
    /// a solid grey disc: the see-through dark one melted into dark pictures and looked smaller than the orange one
    static let grey = Color(white: 0.22)
    let fill: Color
    /// the glyph's box: the tick is a heavier shape than the arrow or the star, so it gets a smaller box to look the same size
    var glyph: CGFloat = 16
    func body(content: Content) -> some View {
        content.fontWeight(.semibold)
            .frame(width: glyph, height: glyph)
            .frame(width: 38, height: 38)
            .contentShape(Circle().inset(by: -3))
            .background(Circle().fill(fill))
    }
}


private struct ActionPill: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.subheadline.weight(.medium)).labelStyle(.titleAndIcon)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Capsule().fill(Color.white.opacity(0.1)))
    }
}


/// (4 Dec) Our own switch: orange with a dark knob when on, grey with a cream knob when off
struct R8Switch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        return Capsule().fill(on ? R8.accent : Color.white.opacity(0.14))
            .frame(width: 48, height: 28)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle().fill(on ? Color(red: 0.1, green: 0.06, blue: 0.02) : R8.text).frame(width: 22, height: 22).padding(3)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.75), value: on)
            .contentShape(Capsule())
            .onTapGesture { configuration.isOn.toggle(); Haptics.tick() }
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(on ? "On" : "Off")
    }
}

/// (4 Dec) Our own "are you sure" panel, at the foot of the screen: Keep, or the red action
struct ConfirmPanel: View {
    let title: String
    let message: String
    let action: String
    var confirm: () -> Void
    var cancel: () -> Void
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: cancel)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(R8.text.opacity(0.55)).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button(action: cancel) {
                        Text("Keep").font(.body.weight(.medium)).foregroundStyle(R8.text)
                            .frame(maxWidth: .infinity).frame(height: 46).background(Capsule().fill(Color(white: 0.17)))
                    }
                    Button(action: confirm) {
                        Text(action).font(.body.weight(.semibold)).foregroundStyle(Color(red: 0.1, green: 0.02, blue: 0.01))
                            .frame(maxWidth: .infinity).frame(height: 46).background(Capsule().fill(Color(red: 1, green: 0.42, blue: 0.38)))
                    }
                }
                .buttonStyle(GlassPress())
                .padding(.top, 18)
            }
            .foregroundStyle(R8.text)
            .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 18)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(white: 0.09)))
            .padding(.horizontal, 12).padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

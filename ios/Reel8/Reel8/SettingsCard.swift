import SwiftUI

/// Settings as a card that rises from the bottom of the viewfinder (3 Dec, Pulkit's idea, from the mock-up he liked):
/// the film's name and its buttons, six tabs with icons, then that tab's settings, each with its own icon, value and a
/// thin slider. The picture stays in sight above it, and the shutter below it.
struct SettingsCard: View {
    @Binding var look: Look
    @ObservedObject var cam: CameraModel
    let film: Film
    @Binding var fps: Int
    var recording: Bool
    var close: () -> Void

    @State private var tab: MoreSheet.Tab = .look
    @AppStorage("filmSound") private var filmSound = true
    @AppStorage("whirr") private var whirr = false
    @AppStorage("cartridge") private var cartridge = false
    @AppStorage("photoFrame") private var photoFrame = 0
    @AppStorage("favs") private var favs = ""
    @AppStorage("filmShow") private var filmShow = "all"
    @AppStorage("whiteBalance") private var whiteBalance = 0
    private var starred: Bool { MoreSheet.favList(favs).contains(film.id) }

    static let tabIcons: [MoreSheet.Tab: String] = [.look: "sparkles", .colour: "circle.lefthalf.filled", .wear: "film",
                                                    .camera: "camera", .more: "ellipsis", .lab: "flask"]
    static let icons: [String: String] = [
        "Grain": "circle.dotted", "Glow": "sun.max", "Bloom": "sun.haze", "Diffusion": "aqi.low",
        "Warmth": "thermometer.medium", "Cyan": "drop", "Magenta": "drop.halffull", "Yellow": "drop.fill",
        "Dark corners": "viewfinder", "Flicker": "lightbulb", "Wobble": "water.waves", "Dust and hairs": "allergens", "Lens smudge": "hand.point.up",
        "Push / pull": "arrow.up.arrow.down", "Colour punch": "circle.hexagongrid", "Expired film": "clock.arrow.circlepath",
        "Bleach bypass": "circle.slash", "Cross process": "arrow.left.arrow.right", "Highlight roll-off": "sun.max.trianglebadge.exclamationmark",
        "Edge outline": "square.dashed", "Colour smear": "paintbrush.pointed",
    ]
    private static let rowH: CGFloat = 52
    private static let maxBody: CGFloat = 4 * rowH + 20          // about four settings tall; longer tabs scroll inside the card

    var body: some View {
        VStack(spacing: 0) {
            header
            tabs.padding(.top, 12)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5).padding(.top, 8)
            ScrollView(.vertical, showsIndicators: false) {
                content.padding(.vertical, 4)
            }
            .frame(height: bodyHeight)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 12)
        .foregroundStyle(R8.text)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(white: 0.055).opacity(0.9)))   // solid, not live blur: a blur over the moving picture is costly
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
        .animation(.spring(response: 0.35, dampingFraction: 0.9), value: tab)
    }

    private var bodyHeight: CGFloat {
        let list = MoreSheet.effects[tab] ?? []
        let natural: CGFloat
        switch tab {
        case .camera: natural = 3 * 60 + 2 * 44 + 40
        case .more: natural = 3 * 44 + 2 * 60
        case .lab: natural = 64 + CGFloat(list.count) * Self.rowH
        default: natural = CGFloat(list.count) * Self.rowH
        }
        return min(natural + 8, Self.maxBody)
    }

    // MARK: - the film's name, star, put back, done
    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(film.name.capitalized).font(.headline)
                Text(film.about).font(.caption).foregroundStyle(R8.text.opacity(0.55)).lineLimit(1)
            }
            Spacer(minLength: 8)
            round(starred ? "star.fill" : "star", tint: starred ? R8.accent : R8.text, fill: Color.white.opacity(0.1), label: starred ? "Remove from favourites" : "Add to favourites") {
                var l = MoreSheet.favList(favs)
                if let i = l.firstIndex(of: film.id) { l.remove(at: i) } else { l.append(film.id) }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { favs = l.joined(separator: ",") }
                Haptics.tick()
            }
            round("arrow.counterclockwise", tint: R8.text, fill: Color.white.opacity(0.1), label: "Put every effect back") {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = look.resetEffects() }; Haptics.reset()
            }
            round("checkmark", tint: R8.accent, fill: MoreSheet.chosen, label: "Done") { close() }
        }
        .frame(height: 40)
    }
    private func round(_ icon: String, tint: Color, fill: Color, label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 36).background(Circle().fill(fill))
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(label)
    }

    // MARK: - six tabs with icons
    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(MoreSheet.Tab.allCases, id: \.self) { t in
                let on = t == tab
                Button { tab = t; Haptics.tick() } label: {
                    VStack(spacing: 4) {
                        Image(systemName: Self.tabIcons[t] ?? "circle").font(.system(size: 16))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(on ? R8.accent.opacity(0.16) : Color.clear))
                        Text(t.rawValue).font(.caption2)
                    }
                    .foregroundStyle(on ? R8.accent : R8.text.opacity(0.55))
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - what each tab holds
    @ViewBuilder private var content: some View {
        switch tab {
        case .camera: cameraTab
        case .more: moreTab
        case .lab:
            VStack(spacing: 0) {
                printRow
                ForEach(MoreSheet.effects[.lab] ?? []) { e in sliderRow(e) }
            }
        default:
            VStack(spacing: 0) { ForEach(MoreSheet.effects[tab] ?? []) { e in sliderRow(e) } }
        }
    }

    private func sliderRow(_ e: MoreSheet.Effect) -> some View {
        let v = look[keyPath: e.key]
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: Self.icons[e.name] ?? "slider.horizontal.3").font(.system(size: 14))
                    .foregroundStyle(R8.text.opacity(0.8)).frame(width: 20)
                Text(e.name).font(.subheadline)
                Spacer(minLength: 8)
                Text(label(e, v)).font(.footnote.monospacedDigit())
                    .foregroundStyle(abs(v) < 0.005 ? R8.text.opacity(0.4) : R8.accent)
                    .contentTransition(.numericText(value: Double(v)))
                    .animation(.snappy(duration: 0.2), value: v)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { look[keyPath: e.key] = 0 }; Haptics.tick() }
            CardSlider(value: Binding(get: { look[keyPath: e.key] }, set: { look[keyPath: e.key] = $0 }), lo: e.lo)
                .frame(height: 20).padding(.leading, 30)
                .accessibilityElement().accessibilityLabel(e.name).accessibilityValue(label(e, v))
                .accessibilityAdjustableAction { d in
                    let step: Float = d == .increment ? 0.05 : -0.05
                    look[keyPath: e.key] = min(1, max(e.lo, ((v + step) * 100).rounded() / 100))
                }
        }
        .frame(height: Self.rowH)
    }
    private func label(_ e: MoreSheet.Effect, _ v: Float) -> String {
        if let f = e.fmt { return f(v) }
        let n = Int((v * 100).rounded())
        if let l = e.left, let r = e.right { return n == 0 ? "None" : n > 0 ? "\(r) \(n)" : "\(l) \(-n)" }
        return e.lo < 0 && n > 0 ? "+\(n)" : "\(n)"
    }

    private var printRow: some View {
        let can = Lab.negative[film.id] != nil, pr = look.lab.print
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "printer").font(.system(size: 14)).foregroundStyle(R8.text.opacity(0.8)).frame(width: 20)
                Text("Print").font(.subheadline)
                Spacer(minLength: 8)
                Text(can ? Lab.prints[min(pr, Lab.prints.count - 1)].short : "Not for this film").font(.footnote)
                    .foregroundStyle(can && pr > 0 ? R8.accent : R8.text.opacity(0.4))
            }
            pills(Lab.prints.map { $0.short }, selected: can ? pr : -1) { i in guard can else { return }; look.lab.print = i }
                .padding(.leading, 30).opacity(can ? 1 : 0.4)
        }
        .frame(height: 64)
    }

    private func pills(_ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                Button { pick(i); Haptics.tick() } label: {
                    Text(items[i]).font(.caption).monospacedDigit()
                        .foregroundStyle(i == selected ? R8.accent : R8.text.opacity(0.75))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background { if i == selected { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(MoreSheet.chosen) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))
    }

    private func pillRow(_ icon: String, _ name: String, _ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 14)).foregroundStyle(R8.text.opacity(0.8)).frame(width: 20)
                Text(name).font(.subheadline)
            }
            pills(items, selected: selected, pick: pick).padding(.leading, 30).opacity(recording ? 0.5 : 1)
        }
        .frame(height: 60)
    }
    private func toggleRow(_ icon: String, _ name: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(R8.text.opacity(0.8)).frame(width: 20)
            Toggle(name, isOn: on).font(.subheadline).tint(R8.accent)
        }
        .frame(height: 44)
    }

    private var cameraTab: some View {
        VStack(spacing: 0) {
            pillRow("speedometer", "Frame rate", ["18 fps", "24 fps"], selected: fps == 18 ? 0 : 1) { i in guard !recording else { return }; fps = i == 0 ? 18 : 24 }
            pillRow("thermometer.sun", "White balance", ["Auto", "Sun", "Cloud", "Lamp"], selected: whiteBalance) { i in whiteBalance = i; cam.setWhiteBalance(i) }
            toggleRow("plusminus.circle", "Auto exposure", $look.autoExposure)
            toggleRow("light.max", "Light leak when a clip starts", $look.leak)
            Text("Film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0).")
                .font(.caption2).foregroundStyle(R8.text.opacity(0.4)).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
        }
    }

    private var moreTab: some View {
        VStack(spacing: 0) {
            toggleRow("speaker.wave.2", "Film sound", $filmSound)
            toggleRow("gearshape.2", "Camera whirr", $whirr)
            toggleRow("timer", "Roll countdown (3:20 a cartridge)", $cartridge)
            pillRow("photo", "Photo frame", ["None", "Film", "Date"], selected: photoFrame) { i in photoFrame = i }
            HStack(spacing: 10) {
                Image(systemName: "square.stack").font(.system(size: 14)).foregroundStyle(R8.text.opacity(0.8)).frame(width: 20)
                Text("Films in the strip").font(.subheadline)
                Spacer()
                Picker("Films in the strip", selection: $filmShow) {
                    Text("All").tag("all"); Text("Favourites").tag("favs")
                    Text("Classic").tag("classic"); Text("Latte").tag("latte"); Text("Odd").tag("odd"); Text("Black and white").tag("bw")
                }
                .pickerStyle(.menu).tint(R8.accent)
            }
            .frame(height: 60)
        }
    }
}

/// A thin iOS-style slider (3 Dec): a 4 pt track, orange from zero to the value, a small round knob, a mark at zero for
/// settings that go both ways. Moves only on a sideways drag, so scrolling the card never nudges it.
struct CardSlider: View {
    @Binding var value: Float
    let lo: Float
    @State private var axis = 0

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 14, x0: CGFloat = 7
            let at = { (v: Float) in x0 + CGFloat((v - lo) / (1 - lo)) * w }
            let zero = at(max(lo, 0)), xv = at(value)
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.white.opacity(0.16)).frame(width: w, height: 4).offset(x: x0, y: g.size.height / 2 - 2)
                if lo < 0 { Rectangle().fill(Color.white.opacity(0.35)).frame(width: 1.5, height: 10).offset(x: zero - 0.75, y: g.size.height / 2 - 5) }
                Capsule().fill(R8.accent).frame(width: abs(xv - zero), height: 4).offset(x: min(xv, zero), y: g.size.height / 2 - 2)
                    .opacity(abs(value) > 0.005 ? 1 : 0)
                Circle().fill(R8.text).frame(width: 16, height: 16).shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                    .offset(x: xv - 8, y: g.size.height / 2 - 8)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { d in
                if axis == 0 { axis = abs(d.translation.width) > abs(d.translation.height) ? 1 : 2 }
                guard axis == 1 else { return }
                let t = Float(max(0, min(1, (d.location.x - x0) / max(w, 1))))
                var v = ((lo + t * (1 - lo)) * 100).rounded() / 100
                if abs(v) < 0.03 { v = 0 }
                if v != value {
                    let ta = Int((value * 10).rounded(.down)), tb = Int((v * 10).rounded(.down))
                    if v == 0 { Haptics.notch() } else if v == lo || v == 1 { Haptics.edge() } else if ta != tb { Haptics.tick() }
                    value = v
                }
            }.onEnded { _ in axis = 0 })
        }
    }
}

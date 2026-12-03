import SwiftUI
import UIKit

/// Settings (3 Dec, Pulkit picked mockup B): a short sheet so most of the live picture stays in sight.
/// Pick an effect from the chips, then scrub one big dial, like the iPhone Camera app's exposure dial.
/// Groups along the bottom: Look, Colour, Wear, Camera. Camera has the frame rate, shape and switches instead of a dial.
struct MoreSheet: View {
    @Binding var look: Look
    @ObservedObject var cam: CameraModel
    let film: Film
    @Binding var fps: Int
    @Binding var shape: String
    var recording: Bool
    @Environment(\.dismiss) private var dismiss

    struct Effect: Identifiable {
        let name: String; let key: WritableKeyPath<Look, Float>; let lo: Float
        var left: String? = nil; var right: String? = nil
        var id: String { name }
    }
    enum Pane: String, CaseIterable { case look = "Look", colour = "Colour", wear = "Wear", camera = "Camera" }
    static let effects: [Pane: [Effect]] = [
        .look: [Effect(name: "Grain", key: \.grain, lo: -1), Effect(name: "Glow", key: \.glow, lo: 0),
                Effect(name: "Bloom", key: \.bloom, lo: -1), Effect(name: "Diffusion", key: \.diffusion, lo: 0)],
        .colour: [Effect(name: "Warmth", key: \.filter, lo: -1, left: "Cool", right: "Warm"),
                  Effect(name: "Cyan", key: \.cyan, lo: -1, left: "Red", right: "Cyan"),
                  Effect(name: "Magenta", key: \.magenta, lo: -1, left: "Green", right: "Magenta"),
                  Effect(name: "Yellow", key: \.yellow, lo: -1, left: "Blue", right: "Yellow")],
        .wear: [Effect(name: "Dark corners", key: \.corners, lo: -1), Effect(name: "Flicker", key: \.flicker, lo: -1),
                Effect(name: "Wobble", key: \.wobble, lo: -1), Effect(name: "Dust", key: \.dust, lo: -1),
                Effect(name: "Smudge", key: \.smudge, lo: 0)],
    ]

    @State private var group: Pane = .look
    @State private var picked: [Pane: Int] = [:]

    static let panelH: CGFloat = 148                 // chips 32 + 16 + value 34 + name 16 + 8 + dial 44
    static let height: CGFloat = 28 + 40 + 16 + panelH + 16 + 44 + 12 + 12   // the sheet's height
    private static let back = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)     // the back pills' colour
    private static let chosen = Color(red: 0x3F / 255.0, green: 0x26 / 255.0, blue: 0x08 / 255.0)   // the selected pill's colour

    private var list: [Effect] { Self.effects[group] ?? [] }
    private var current: Effect? { list.isEmpty ? nil : list[min(picked[group] ?? 0, list.count - 1)] }

    var body: some View {
        // Spacing (3 Dec): Pulkit's system — 12 at the sides, 16 between rows, 8 between items, room under the grab handle
        VStack(spacing: 16) {
            header.padding(.horizontal, 12)
            Group {
                if group == .camera { cameraPanel.padding(.horizontal, 12) } else if let e = current { dialPanel(e) }
            }
            .frame(height: Self.panelH, alignment: .top)
            groups.padding(.horizontal, 12)
        }
        .padding(.top, 28).padding(.bottom, 12)
        .foregroundStyle(R8.text)
        .background(Color.black)
        .preferredColorScheme(.dark)
    }

    // MARK: - film name, put back, done
    private var header: some View {
        // as iOS 26 sheets: round glass buttons in the corners, the title between them
        HStack(spacing: 8) {
            Button { look = look.resetEffects(); UIImpactFeedbackGenerator(style: .light).impactOccurred() } label: {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(R8.text).frame(width: 40, height: 40).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Put every effect back")
            VStack(spacing: 2) {
                Text(film.name).font(.headline)
                Text(film.about).font(.caption2).foregroundStyle(R8.text.opacity(0.5)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            Button { dismiss() } label: {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(R8.accent).frame(width: 40, height: 40)
                    .background(Circle().fill(Self.chosen))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Done")
        }
        .frame(height: 40)
    }

    // MARK: - chips, the value, the dial
    private func dialPanel(_ e: Effect) -> some View {
        let v = look[keyPath: e.key]
        return VStack(spacing: 0) {
            ScrollViewReader { sv in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(list.enumerated()), id: \.1.id) { i, x in
                            let on = x.id == e.id
                            Button { picked[group] = i; tick() } label: {
                                HStack(spacing: 5) {
                                    Text(x.name)
                                    if abs(look[keyPath: x.key]) >= 0.005 { Text(label(x, look[keyPath: x.key], short: true)).monospacedDigit().opacity(0.7) }
                                }
                                .font(.footnote)
                                .foregroundStyle(on ? R8.accent : R8.text)
                                .padding(.horizontal, 12).frame(height: 32)
                                .background(Capsule().fill(on ? Self.chosen : Self.back))
                            }
                            .buttonStyle(.plain).id(x.id)
                        }
                    }
                }
                .contentMargins(.horizontal, 12, for: .scrollContent)      // chips start 12 in, and scroll to the sheet's edges
                .onChange(of: e.id) { _, id in withAnimation(.easeOut(duration: 0.2)) { sv.scrollTo(id, anchor: .center) } }
            }
            .frame(height: 32)
            Spacer().frame(height: 16)
            Text(label(e, v, short: false))
                .font(.system(size: 28, weight: .semibold)).monospacedDigit()
                .foregroundStyle(abs(v) < 0.005 ? R8.text : R8.accent)
                .contentTransition(.numericText())
                .onTapGesture(count: 2) { look[keyPath: e.key] = 0; tick() }
                .accessibilityHint("Double-tap to put it back to none")
                .frame(height: 34)
            Text(e.name).font(.footnote).foregroundStyle(R8.text.opacity(0.55)).frame(height: 16)
            Spacer().frame(height: 8)
            Dial(value: Binding(get: { look[keyPath: e.key] }, set: { look[keyPath: e.key] = $0 }), lo: e.lo)
                .frame(height: 44)
                .id(e.id)
                .accessibilityElement()
                .accessibilityLabel(e.name)
                .accessibilityValue(label(e, v, short: false))
                .accessibilityAdjustableAction { d in
                    let step: Float = d == .increment ? 0.05 : -0.05
                    look[keyPath: e.key] = min(1, max(e.lo, ((v + step) * 100).rounded() / 100))
                }
                .padding(.horizontal, 12)
        }
    }

    private func label(_ e: Effect, _ v: Float, short: Bool) -> String {
        let n = Int((v * 100).rounded())
        if let l = e.left, let r = e.right {
            if n == 0 { return short ? "0" : "None" }
            return short ? (n > 0 ? "+\(n)" : "\(n)") : (n > 0 ? "\(r) \(n)" : "\(l) \(-n)")
        }
        return e.lo < 0 && n > 0 ? "+\(n)" : "\(n)"
    }

    // MARK: - camera: frame rate, shape, switches, credit
    private var cameraPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Frame rate").font(.caption).foregroundStyle(R8.text.opacity(0.55))
                    pills(["18", "24"], selected: fps == 18 ? 0 : 1) { i in guard !recording else { return }; fps = i == 0 ? 18 : 24 }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Shape").font(.caption).foregroundStyle(R8.text.opacity(0.55))
                    let shapes = ["1:1", "4:3", "16:9"]
                    pills(shapes, selected: shapes.firstIndex(of: shape) ?? 1) { i in guard !recording else { return }; shape = shapes[i] }
                }
            }
            Toggle("Auto exposure", isOn: $look.autoExposure).font(.subheadline)
            Toggle("Light leak when a clip starts", isOn: $look.leak).font(.subheadline)
            Text("Film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0).")
                .font(.caption2).foregroundStyle(R8.text.opacity(0.4))
        }
        .tint(R8.accent)
    }

    private func pills(_ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                Button { pick(i); tick() } label: {
                    Text(items[i]).font(.footnote).monospacedDigit()
                        .foregroundStyle(i == selected ? R8.accent : R8.text)
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .background { if i == selected { Capsule().fill(Self.chosen) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Self.back))
        .opacity(recording ? 0.5 : 1)
    }

    // MARK: - the four groups along the bottom
    private var groups: some View {
        HStack(spacing: 0) {
            ForEach(Pane.allCases, id: \.self) { g in
                Button { group = g; tick() } label: {
                    Text(g.rawValue).font(.footnote)
                        .foregroundStyle(group == g ? R8.accent : R8.text.opacity(0.6))
                        .frame(maxWidth: .infinity).frame(height: 36)
                        .background { if group == g { Capsule().fill(Self.chosen) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Self.back))
    }

    private func tick() { UISelectionFeedbackGenerator().selectionChanged() }
}

/// The dial: a ruler of ticks that slides under a fixed orange mark, as the Camera app's exposure dial.
/// One tick per 0.02, a longer one every 0.1, the longest at 0. A tick under the finger at each 0.1 and at 0.
struct Dial: View {
    @Binding var value: Float
    let lo: Float
    @State private var from: Float?
    private let gap: CGFloat = 7            // points between ticks
    private let step: Float = 0.02          // value per tick

    var body: some View {
        Canvas { ctx, size in
            let mid = size.width / 2, n = Int(((1 - lo) / step).rounded())
            for i in 0...n {
                let t = lo + Float(i) * step
                let x = mid + CGFloat((t - value) / step) * gap
                guard x > -2, x < size.width + 2 else { continue }
                let k = Int((t * 100).rounded())
                let big = k % 10 == 0, zero = k == 0
                let h: CGFloat = zero ? 26 : big ? 18 : 10
                let fade = max(0, 1 - abs(x - mid) / mid)              // ticks fade toward the sides
                var p = Path(); p.addRoundedRect(in: CGRect(x: x - 0.5, y: (size.height - h) / 2, width: zero ? 1.5 : 1, height: h), cornerSize: CGSize(width: 0.5, height: 0.5))
                ctx.fill(p, with: .color(R8.text.opacity(Double(0.15 + 0.55 * fade))))
            }
            var m = Path(); m.addRoundedRect(in: CGRect(x: mid - 1.25, y: 2, width: 2.5, height: size.height - 4), cornerSize: CGSize(width: 1.25, height: 1.25))
            ctx.fill(m, with: .color(R8.accent))
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { g in
                if from == nil { from = value }
                let raw = (from ?? value) - Float(g.translation.width / gap) * step
                let v = min(1, max(lo, (raw * 100).rounded() / 100))
                if v != value {
                    let a = Int((value * 10).rounded(.down)), b = Int((v * 10).rounded(.down))
                    if a != b || v == 0 || v == lo || v == 1 { UISelectionFeedbackGenerator().selectionChanged() }
                    value = v
                }
            }
            .onEnded { _ in from = nil })
    }
}

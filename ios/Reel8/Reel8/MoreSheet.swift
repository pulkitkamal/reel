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
    @Environment(\.dismiss) private var dismiss

    struct Effect: Identifiable {
        let name: String; let key: WritableKeyPath<Look, Float>; let lo: Float
        var left: String? = nil; var right: String? = nil
        var id: String { name }
    }
    enum Tab: String, CaseIterable { case look = "Look", colour = "Colour", wear = "Wear", camera = "Camera" }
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
    ]

    @State private var tab: Tab = .look

    static let back = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)     // the back pills' colour
    static let chosen = Color(red: 0x3F / 255.0, green: 0x26 / 255.0, blue: 0x08 / 255.0)   // the selected pill's colour
    static let rowH: CGFloat = 48
    /// the sheet's height: room for the longest tab (Wear, five rows), nothing more
    static let height: CGFloat = 32 + 36 + 24 + 40 + 16 + (5 * rowH + 8) + 16

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer().frame(height: 24)
            tabs
            Spacer().frame(height: 16)
            if tab == .camera { cameraCard } else { sliderCard(Self.effects[tab] ?? []) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.top, 32)     // room to breathe (3 Dec): 32 under the sheet's top, 16 at the sides
        .foregroundStyle(R8.text)
        .background(Color.black)
        .preferredColorScheme(.dark)
    }

    // MARK: - the film's name on the left; put back and done on the right
    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(film.name.capitalized).font(.title3.weight(.semibold))
                Text(film.about).font(.caption).foregroundStyle(R8.text.opacity(0.5)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { look = look.resetEffects(); UIImpactFeedbackGenerator(style: .light).impactOccurred() } label: {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(R8.text).frame(width: 36, height: 36)
                    .background(Circle().fill(Self.back))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Put every effect back")
            Button { dismiss() } label: {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(R8.accent).frame(width: 36, height: 36)
                    .background(Circle().fill(Self.chosen))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Done")
        }
        .frame(height: 36)
    }

    // MARK: - the four tabs
    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { t in
                Button { tab = t; tick() } label: {
                    Text(t.rawValue).font(.footnote)
                        .foregroundStyle(tab == t ? R8.accent : R8.text.opacity(0.6))
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .background { if tab == t { Capsule().fill(Self.chosen) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Self.back))
    }

    // MARK: - a card of sliders, all showing
    private func sliderCard(_ list: [Effect]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.1.id) { i, e in
                if i > 0 { divider }
                sliderRow(e)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Self.back))
    }

    /// one line, as the Photos app's edit sliders: name, slider, value
    private func sliderRow(_ e: Effect) -> some View {
        let v = look[keyPath: e.key]
        return HStack(spacing: 12) {
            Text(e.name).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 92, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { look[keyPath: e.key] = 0; tick() }       // double-tap the name to put it back
            FilmSlider(value: Binding(get: { look[keyPath: e.key] }, set: { look[keyPath: e.key] = $0 }), lo: e.lo)
                .frame(height: 32)
                .accessibilityElement()
                .accessibilityLabel(e.name)
                .accessibilityValue(label(e, v))
                .accessibilityAdjustableAction { d in
                    let step: Float = d == .increment ? 0.05 : -0.05
                    look[keyPath: e.key] = min(1, max(e.lo, ((v + step) * 100).rounded() / 100))
                }
            Text(short(v, e.lo)).font(.subheadline).monospacedDigit()
                .foregroundStyle(abs(v) < 0.005 ? R8.text.opacity(0.4) : R8.accent)
                .frame(width: 38, alignment: .trailing)
        }
        .frame(height: Self.rowH)
    }

    private func short(_ v: Float, _ lo: Float) -> String {
        let n = Int((v * 100).rounded()); return lo < 0 && n > 0 ? "+\(n)" : "\(n)"
    }

    private func label(_ e: Effect, _ v: Float) -> String {
        let n = Int((v * 100).rounded())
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
                Toggle("Auto exposure", isOn: $look.autoExposure).font(.subheadline).frame(height: Self.rowH)
                divider
                Toggle("Light leak when a clip starts", isOn: $look.leak).font(.subheadline).frame(height: Self.rowH)
            }
            .tint(R8.accent)
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Self.back))
            Text("Film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0).")
                .font(.caption2).foregroundStyle(R8.text.opacity(0.4)).multilineTextAlignment(.center)
        }
    }

    private var divider: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }

    private func pillRow(_ name: String, _ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(name).font(.subheadline)
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { i in
                    Button { pick(i); tick() } label: {
                        Text(items[i]).font(.footnote).monospacedDigit()
                            .foregroundStyle(i == selected ? R8.accent : R8.text)
                            .frame(width: 52, height: 28)
                            .background { if i == selected { Capsule().fill(Self.chosen) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(Color.black))
            .opacity(recording ? 0.5 : 1)
        }
        .frame(height: Self.rowH)
    }

    private func tick() { UISelectionFeedbackGenerator().selectionChanged() }
}

/// The settings slider: a thin track, orange from the zero point to the value (sliders that go both ways start
/// from a small mark in the middle), and a cream knob. Drag anywhere along it; a tick in the hand at zero and the ends.
struct FilmSlider: View {
    @Binding var value: Float
    let lo: Float
    private let knob: CGFloat = 18

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - knob, x0 = knob / 2
            let px = x0 + CGFloat((value - lo) / (1 - lo)) * w
            let pz = x0 + CGFloat((max(lo, 0) - lo) / (1 - lo)) * w
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12)).frame(height: 4)
                if lo < 0 { Rectangle().fill(Color.white.opacity(0.3)).frame(width: 2, height: 10).offset(x: pz - 1) }
                Capsule().fill(R8.accent).frame(width: abs(px - pz), height: 4).offset(x: min(px, pz))
                Circle().fill(R8.text).frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .offset(x: px - knob / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                let t = Float(max(0, min(1, (d.location.x - x0) / max(w, 1))))
                var v = ((lo + t * (1 - lo)) * 100).rounded() / 100
                if abs(v) < 0.03 { v = 0 }                     // a little catch at zero
                if v != value {
                    if v == 0 || v == lo || v == 1 { UISelectionFeedbackGenerator().selectionChanged() }
                    value = v
                }
            })
        }
    }
}

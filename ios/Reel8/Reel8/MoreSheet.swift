import SwiftUI

/// Settings (3 Dec), in the camera screen's own look, as a half-height sheet so the live picture stays in sight above it
/// and every change shows as you make it. Pull it up for more room.
/// Film in use at the top; then Look, Colour, Wear and Camera; finer controls one tap deeper.
struct MoreSheet: View {
    @Binding var look: Look
    @ObservedObject var cam: CameraModel
    let film: Film
    @Binding var fps: Int
    @Binding var shape: String
    var recording: Bool
    @Environment(\.dismiss) private var dismiss

    private static let card = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)     // the back pills' colour
    private static let chosen = Color(red: 0x3F / 255.0, green: 0x26 / 255.0, blue: 0x08 / 255.0)   // the selected pill's colour

    var body: some View {
        let _ = ScreenMeter.sheet += 1
        NavigationStack {
            List {
                Section { Text(film.about).font(.footnote).foregroundStyle(R8.text.opacity(0.6)).frame(maxWidth: .infinity).listRowBackground(Self.card) }
                Section(header: head("Look")) {
                    row("Grain", \.grain, lo: -1)
                    row("Glow", \.glow, lo: 0)
                    row("Bloom", \.bloom, lo: -1)
                    row("Diffusion", \.diffusion, lo: 0)
                }
                Section(header: head("Colour")) {
                    row("Warmth", \.filter, lo: -1, left: "Cool", right: "Warm")
                    NavigationLink("Darkroom colour dials") { dials }.listRowBackground(Self.card)
                }
                Section(header: head("Wear")) {
                    row("Dark corners", \.corners, lo: -1)
                    NavigationLink("Flicker, wobble, dust, smudge") { wear }.listRowBackground(Self.card)
                }
                Section(header: head("Camera")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Frame rate")
                        pills(["18 fps", "24 fps"], selected: fps == 18 ? 0 : 1) { i in
                            guard !recording else { return }
                            fps = i == 0 ? 18 : 24
                        }
                    }
                    .listRowBackground(Self.card)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Shape")
                        let shapes = ["1:1", "4:3", "16:9"]
                        pills(shapes, selected: shapes.firstIndex(of: shape) ?? 1) { i in
                            guard !recording else { return }
                            shape = shapes[i]
                        }
                    }
                    .listRowBackground(Self.card)
                    Toggle("Auto exposure", isOn: $look.autoExposure).listRowBackground(Self.card)
                    Toggle("Light leak when a clip starts", isOn: $look.leak).listRowBackground(Self.card)
                }
                Section {
                    Button { look = look.resetEffects() } label: {
                        Text("Put the effects back").foregroundStyle(R8.accent).frame(maxWidth: .infinity)
                    }
                    .listRowBackground(Self.card)
                } footer: {
                    Text("Film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0). Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "").")
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                }
            }
            .modifier(R8List())
            .navigationTitle(film.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.tint(R8.accent) } }
        }
        .tint(R8.accent)
        .preferredColorScheme(.dark)
    }

    private var dials: some View {
        List {
            Section {
                row("Cyan", \.cyan, lo: -1, left: "Red", right: "Cyan")
                row("Magenta", \.magenta, lo: -1, left: "Green", right: "Magenta")
                row("Yellow", \.yellow, lo: -1, left: "Blue", right: "Yellow")
            } footer: { Text("Like the colour dials on a darkroom enlarger: each one shifts the whole picture's colour.") }
        }
        .modifier(R8List())
        .navigationTitle("Colour dials")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var wear: some View {
        List {
            Section {
                row("Flicker", \.flicker, lo: -1)
                row("Wobble", \.wobble, lo: -1)
                row("Dust and hairs", \.dust, lo: -1)
                row("Lens smudge", \.smudge, lo: 0)
            }
        }
        .modifier(R8List())
        .navigationTitle("Wear")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func head(_ s: String) -> some View { Text(s).font(.caption).foregroundStyle(R8.text.opacity(0.55)).textCase(nil) }

    /// The camera screen's own choice pills: the chosen one in the brown pill with orange text.
    private func pills(_ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                Button { pick(i); UISelectionFeedbackGenerator().selectionChanged() } label: {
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
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .opacity(recording ? 0.5 : 1)
    }

    private func row(_ name: String, _ key: WritableKeyPath<Look, Float>, lo: Float, left: String? = nil, right: String? = nil) -> some View {
        let v = look[keyPath: key], n = Int((v * 100).rounded())
        let text: String = left != nil ? (n > 0 ? "\(right!) \(n)" : n < 0 ? "\(left!) \(-n)" : "None") : (lo < 0 && n > 0 ? "+\(n)" : "\(n)")
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name)
                Spacer()
                Text(text).foregroundStyle(R8.text.opacity(0.55)).monospacedDigit()
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { look[keyPath: key] = 0 }   // double-tap the name to reset; not on the slider, where it made every drag wait
            Slider(value: Binding(get: { look[keyPath: key] }, set: { look[keyPath: key] = ($0 * 100).rounded() / 100 }), in: lo...1)
                .tint(R8.accent)
        }
        .padding(.vertical, 2)
        .listRowBackground(Self.card)
    }
}

/// Lists in the camera's look: black behind, dark cards, cream text.
private struct R8List: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .foregroundStyle(R8.text)
            .environment(\.defaultMinListRowHeight, 44)
            .listSectionSpacing(12)
    }
}

import SwiftUI

/// Every effect on its own, for when the pad is not enough. A plain iOS list, as in Settings.
struct MoreSheet: View {
    @Binding var look: Look
    @ObservedObject var cam: CameraModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Look") {
                    row("Diffusion", \.diffusion, lo: 0)
                    row("Bloom", \.bloom, lo: -1)
                    row("Glow", \.glow, lo: 0)
                    row("Grain", \.grain, lo: -1)
                    row("Colour filter", \.filter, lo: -1, left: "Cool", right: "Warm")
                }
                Section {
                    row("Cyan", \.cyan, lo: -1, left: "Red", right: "Cyan")
                    row("Magenta", \.magenta, lo: -1, left: "Green", right: "Magenta")
                    row("Yellow", \.yellow, lo: -1, left: "Blue", right: "Yellow")
                } header: { Text("Colour head") } footer: { Text("Like the colour dials on a darkroom enlarger: each one shifts the whole picture's colour.") }
                Section {
                    row("Dark corners", \.corners, lo: -1)
                    row("Flicker", \.flicker, lo: -1)
                    row("Wobble", \.wobble, lo: -1)
                    row("Dust and hairs", \.dust, lo: -1)
                    row("Lens smudge", \.smudge, lo: 0)
                } header: { Text("Wear") } footer: { Text("The pad on the camera moves corners, flicker, wobble, dust and grain together.") }
                Section("Camera") {
                    Toggle("Light leak as a clip starts", isOn: $look.leak)
                    Toggle("Auto exposure", isOn: $look.autoExposure)
                    Toggle("Torch", isOn: Binding(get: { cam.torch }, set: { cam.setTorch($0) }))
                    LabeledContent("HDR picture", value: cam.hdr ? "On" : "Not on this phone")
                }
                Section {
                    Button("Put every effect back") { look = look.resetEffects() }
                } footer: {
                    Text("Film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0). Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "").")
                }
            }
            .navigationTitle("Look")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ name: String, _ key: WritableKeyPath<Look, Float>, lo: Float, left: String? = nil, right: String? = nil) -> some View {
        let v = look[keyPath: key], n = Int((v * 100).rounded())
        let text: String = left != nil ? (n > 0 ? "\(right!) \(n)" : n < 0 ? "\(left!) \(-n)" : "None") : (lo < 0 && n > 0 ? "+\(n)" : "\(n)")
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name)
                Spacer()
                Text(text).foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: Binding(get: { look[keyPath: key] }, set: { look[keyPath: key] = ($0 * 100).rounded() / 100 }), in: lo...1)
        }
        .padding(.vertical, 2)
        .onTapGesture(count: 2) { look[keyPath: key] = 0 }
    }
}

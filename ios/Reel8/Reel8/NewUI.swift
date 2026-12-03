import SwiftUI

/// The new design, on trial (3 Dec, Pulkit: "test this without changing the existing UI"). It sits beside the current
/// screens and is switched on with "Try the new design" in settings; the current design stays the default.
/// From the winning mock-up ("simple first"): the camera shows only what you need to shoot; Adjust holds five
/// effects and one ruler; Advanced holds everything else as short pages like iPhone Settings, so nothing scrolls far.
enum NewUI {
    /// the five effects on the Adjust row (the ones that change the picture most and need no explaining)
    static let quick: [(name: String, icon: String, key: WritableKeyPath<Look, Float>, lo: Float)] = [
        ("Grain", "circle.dotted", \.grain, -1),
        ("Glow", "sun.max", \.glow, 0),
        ("Warmth", "thermometer.medium", \.filter, -1),
        ("Corners", "viewfinder", \.corners, -1),
        ("Dust", "sparkles", \.dust, -1),
    ]
    static func value(_ v: Float, lo: Float) -> String {
        let n = Int((v * 100).rounded())
        return lo < 0 && n > 0 ? "+\(n)" : "\(n)"
    }
}

/// Advanced: everything that is not on the Adjust row, as a short list; each item opens one short page.
struct AdvancedSheet: View {
    @Binding var look: Look
    let film: Film
    @Binding var fps: Int
    var recording: Bool
    @Binding var newUI: Bool
    @Environment(\.dismiss) private var dismiss
    @AppStorage("filmSound") private var filmSound = true
    @AppStorage("whirr") private var whirr = false
    @AppStorage("cartridge") private var cartridge = false
    @AppStorage("photoFrame") private var photoFrame = 0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { page("Look", MoreSheet.effects[.look] ?? []) } label: { row("Look", summary(MoreSheet.effects[.look] ?? [])) }
                    NavigationLink { page("Colour", MoreSheet.effects[.colour] ?? []) } label: { row("Colour", summary(MoreSheet.effects[.colour] ?? [])) }
                    NavigationLink { page("Wear", MoreSheet.effects[.wear] ?? []) } label: { row("Wear", summary(MoreSheet.effects[.wear] ?? [])) }
                }
                Section {
                    NavigationLink { cameraPage } label: { row("Camera", "\(fps) fps") }
                    NavigationLink { soundPage } label: { row("Sound and extras", filmSound ? "Film sound" : "Off") }
                    NavigationLink { labPage } label: { row("Lab", labSummary) }
                }
                Section {
                    Toggle("Try the new design", isOn: $newUI).tint(R8.accent)
                } footer: {
                    Text("Film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0).")
                }
            }
            .navigationTitle("Advanced")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset all") { withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { look = look.resetEffects() }; Haptics.reset() }
                        .foregroundStyle(R8.accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold).foregroundStyle(R8.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(R8.accent)
    }

    // MARK: - rows and pages
    private func row(_ name: String, _ detail: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            if detail != "Off" && detail != "None" { Circle().fill(R8.accent).frame(width: 6, height: 6) }
            Text(detail).foregroundStyle(.secondary).lineLimit(1)
        }
    }
    private func summary(_ list: [MoreSheet.Effect]) -> String {
        let on = list.filter { abs(look[keyPath: $0.key]) > 0.005 }.map { $0.name }
        return on.isEmpty ? "None" : on.prefix(2).joined(separator: ", ") + (on.count > 2 ? " +\(on.count - 2)" : "")
    }
    private var labSummary: String {
        let l = look.lab
        let n = [l.print > 0, abs(l.push) > 0.005, abs(l.punch) > 0.005, l.age > 0.005, l.bypass > 0.005, l.cross > 0.005, l.rolloff > 0.005].filter { $0 }.count
        return n == 0 ? "Off" : "\(n) on"
    }

    private func page(_ title: String, _ list: [MoreSheet.Effect]) -> some View {
        List { ForEach(list) { e in slider(e) } }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }

    private func slider(_ e: MoreSheet.Effect) -> some View {
        let v = look[keyPath: e.key]
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(e.name)
                Spacer()
                Text(label(e, v)).font(.footnote.monospacedDigit()).foregroundStyle(abs(v) < 0.005 ? .secondary : R8.accent)
            }
            Slider(value: Binding(get: { Double(look[keyPath: e.key]) },
                                  set: { n in var x = Float((n * 100).rounded() / 100); if abs(x) < 0.03 { x = 0 }; look[keyPath: e.key] = x }),
                   in: Double(e.lo)...1)
        }
        .padding(.vertical, 2)
    }
    private func label(_ e: MoreSheet.Effect, _ v: Float) -> String {
        if let f = e.fmt { return f(v) }
        let n = Int((v * 100).rounded())
        if let l = e.left, let r = e.right { return n == 0 ? "None" : n > 0 ? "\(r) \(n)" : "\(l) \(-n)" }
        return e.lo < 0 && n > 0 ? "+\(n)" : "\(n)"
    }

    private var labPage: some View {
        let can = Lab.negative[film.id] != nil
        return List {
            Section {
                Picker("Print", selection: $look.lab.print) {
                    ForEach(Lab.prints.indices, id: \.self) { i in Text(Lab.prints[i].short).tag(i) }
                }
                .pickerStyle(.menu)
                .disabled(!can)
            } footer: {
                Text(can ? Lab.prints[min(look.lab.print, Lab.prints.count - 1)].about : "This film has no print choice.")
            }
            Section { ForEach(MoreSheet.effects[.lab] ?? []) { e in slider(e) } }
        }
        .navigationTitle("Lab").navigationBarTitleDisplayMode(.inline)
    }

    private var cameraPage: some View {
        List {
            Picker("Frame rate", selection: Binding(get: { fps }, set: { n in guard !recording else { return }; fps = n })) {
                Text("18 fps").tag(18); Text("24 fps").tag(24)
            }
            Toggle("Auto exposure", isOn: $look.autoExposure)
            Toggle("Light leak when a clip starts", isOn: $look.leak)
        }
        .tint(R8.accent)
        .navigationTitle("Camera").navigationBarTitleDisplayMode(.inline)
    }

    private var soundPage: some View {
        List {
            Toggle("Film sound", isOn: $filmSound)
            Toggle("Camera whirr", isOn: $whirr)
            Toggle("Roll countdown (3:20 a cartridge)", isOn: $cartridge)
            Picker("Photo frame", selection: $photoFrame) {
                Text("None").tag(0); Text("Film").tag(1); Text("Date").tag(2)
            }
        }
        .tint(R8.accent)
        .navigationTitle("Sound and extras").navigationBarTitleDisplayMode(.inline)
    }
}

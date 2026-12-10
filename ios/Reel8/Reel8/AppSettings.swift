import SwiftUI
import UIKit
import PhotosUI

/// (10 Dec, Pulkit: "I want setting revamped with separate icon", "should be understood by a 8 year old to 80 year old")
/// How the app behaves: saving, helpers on the screen, sound, selfies. No look sliders here; those are under the
/// sliders button. Every switch has one line saying what it does. The same stored values as before, so nothing a
/// person had set is lost. The test tools that sat in the Lab are under Advanced.
struct AppSettingsSheet: View {
    @ObservedObject var cam: CameraModel
    var recording: Bool
    var looksOn = false
    var onTestSheet: (() -> Void)? = nil
    var onChartSheet: (() -> Void)? = nil
    var onColourCheck: (() -> Void)? = nil
    var onLookPhotos: (([UIImage]) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var lookPicks: [PhotosPickerItem] = []
    @AppStorage("showNumbersV2") private var showNumbers = false
    @AppStorage("autoPhotos") private var autoPhotos = false
    @AppStorage("gridOn") private var gridOn = false
    @AppStorage("levelOn") private var levelOn = false
    @AppStorage("gridKind") private var gridKind = 0
    @AppStorage("zebraOn") private var zebraOn = false
    @AppStorage("hdrPicture") private var hdrPicture = false
    @AppStorage("stressTest") private var stressTest = false
    @AppStorage("realismCheck") private var realismCheck = false
    @AppStorage("devSession") private var devSession = false
    @AppStorage("camPageOn") private var camPageOn = true
    @AppStorage("looksPageOn") private var looksPageOn = true
    @AppStorage("placeOn") private var placeOn = false
    @AppStorage("shutterBuzz") private var shutterBuzz = true
    @AppStorage("dateStamp") private var dateStamp = true
    @AppStorage("recordSound") private var recordSound = true
    @AppStorage("mirrorFront") private var mirrorFront = true
    @AppStorage("qolOn") private var qolOn = true
    @AppStorage("albumOn") private var albumOn = true
    @AppStorage("graphOn") private var graphOn = false
    @AppStorage("rollLen") private var rollLen = 0
    @AppStorage("rollUsed") private var rollUsed = 0.0
    @AppStorage("screenFlash") private var screenFlash = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings").font(.system(size: 28, weight: .semibold))
                Spacer()
                Button { Haptics.tick(); dismiss() } label: {
                    Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                        .modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .buttonStyle(GlassPress()).accessibilityLabel("Done")
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 6)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    group("Where your shots go") {
                        row("Also save to Photos", "Every shot lands in your Photos app too", $autoPhotos)
                        if qolOn { line; row("Reel 8 album", "Keeps them together in one album in Photos", $albumOn) }
                        line
                        row("Remember the place", "Adds where each photo was taken", $placeOn)
                            .onChange(of: placeOn) { _, on in if on { Place.shared.start() } else { Place.shared.stop() } }
                        line
                        row("Date stamp", "The date in the corner, like old prints", $dateStamp)
                    }
                    group("Help while you shoot") {
                        row("Grid", "Lines to help you frame", $gridOn)
                        if gridOn { gridKinds }
                        line
                        row("Level", "Shows when you are holding it straight", $levelOn)
                        line
                        row("Too-bright warning", "Parts that are too bright blink", $zebraOn)
                        if qolOn {
                            line
                            HStack(spacing: 8) {
                                words("Roll counter", "Counts down like a real roll of film")
                                Spacer(minLength: 12)
                                GlassChoices(items: ["Off", "3:20", "10:00"], selected: rollLen == 200 ? 1 : rollLen == 600 ? 2 : 0) { i in
                                    rollLen = [0, 200, 600][i]; rollUsed = 0
                                }
                                .frame(width: 180)
                            }
                            .frame(minHeight: Self.rowH)
                        }
                    }
                    group("Sound and feel") {
                        row("Record sound", "Turn off for silent clips", $recordSound)
                        line
                        row("Shutter tap", "A small tap you can feel when you shoot", $shutterBuzz)
                    }
                    group("Selfies") {
                        row("Mirror selfies", "Selfies look the way you see yourself in a mirror", $mirrorFront)
                        if qolOn { line; row("Screen flash", "The screen lights up your face in the dark", $screenFlash) }
                    }
                    group("Advanced") {
                        row("Numbers on the picture", "Film speed and exposure in the corners", $showNumbers)
                        if qolOn { line; row("Brightness graph", "A small graph of light and dark", $graphOn) }
                        if looksOn {
                            line
                            row("Camera page", "The page with cameras and films", $camPageOn)
                                .onChange(of: camPageOn) { _, on in if !on && !looksPageOn { looksPageOn = true } }
                            line
                            row("Looks page", "The page with ready-made looks", $looksPageOn)
                                .onChange(of: looksPageOn) { _, on in if !on && !camPageOn { camPageOn = true } }
                        }
                        line
                        row("New features (test)", "Album, graph, roll counter and screen flash", $qolOn)
                        line
                        row("HDR picture (test)", "Keeps more detail in lamps, windows and skies", $hdrPicture)
                            .disabled(recording)
                            .onChange(of: hdrPicture) { _, _ in cam.reconfigure() }
                    }
                    group("Test tools") {
                        if let onTestSheet { tool("Make a test sheet", "Every film on what the camera sees now", "square.grid.3x3") { onTestSheet() }; line }
                        if let onChartSheet { tool("Colour chart sheet", "Every film on a known colour chart", "swatchpalette") { onChartSheet() }; line }
                        if let onColourCheck { tool("Colour check", "Every film on every camera, one sheet each", "checkmark.seal") { onColourCheck() }; line }
                        if let onLookPhotos {
                            PhotosPicker(selection: $lookPicks, maxSelectionCount: 6, matching: .images) {
                                HStack(spacing: 8) {
                                    words("Every look on my photos", "Pick up to 6 photos")
                                    Spacer()
                                    Image(systemName: "photo.stack").font(R8.iconRow).foregroundStyle(R8.accent)
                                }
                                .frame(minHeight: Self.rowH).contentShape(Rectangle())
                            }
                            .buttonStyle(GlassPress()).disabled(recording)
                            .onChange(of: lookPicks) { _, items in
                                guard !items.isEmpty else { return }
                                lookPicks = []
                                Task {
                                    var ims: [UIImage] = []
                                    for it in items { if let d = try? await it.loadTransferable(type: Data.self), let im = UIImage(data: d) { ims.append(im) } }
                                    await MainActor.run { if !ims.isEmpty { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onLookPhotos(ims) } } }
                                }
                            }
                            line
                        }
                        row("Developer session", "The next shutter press runs a set of test shots", $devSession).disabled(recording)
                        line
                        row("Stress test", "The next shutter press runs the stress test", $stressTest).disabled(recording)
                        line
                        row("Realism check", "The next shutter press runs the realism check", $realismCheck).disabled(recording)
                    }
                    // the credit must stay in sight (CC BY-SA); it is also at the foot of the Lab
                    Text("About").font(.footnote).foregroundStyle(R8.text.opacity(0.55)).padding(.leading, 20).padding(.top, 20).padding(.bottom, 8)
                    Text("Film colours and prints use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0). The VHS camera follows ntsc-rs by valadaptive (MIT). Some looks use colour grades from t3mujinpack by João Almeida (MIT).")
                        .font(.caption).foregroundStyle(R8.text.opacity(0.55))
                        .padding(.horizontal, 20).padding(.bottom, 36)
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private static let rowH: CGFloat = 60
    private var line: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
    private func words(_ name: String, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.subheadline)
            Text(hint).font(.caption).foregroundStyle(R8.text.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func row(_ name: String, _ hint: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            words(name, hint)
            Spacer(minLength: 8)
            Toggle(name, isOn: on).labelsHidden().tint(R8.accent).fixedSize()
        }
        .padding(.vertical, 8).frame(minHeight: Self.rowH)
        .accessibilityElement(children: .combine)
    }
    private func tool(_ name: String, _ hint: String, _ sign: String, _ run: @escaping () -> Void) -> some View {
        Button {
            Haptics.tick(); dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { run() }      // the sheet is away before the camera screen starts the work
        } label: {
            HStack(spacing: 8) {
                words(name, hint)
                Spacer()
                Image(systemName: sign).font(R8.iconRow).foregroundStyle(R8.accent)
            }
            .padding(.vertical, 8).frame(minHeight: Self.rowH).contentShape(Rectangle())
        }
        .buttonStyle(GlassPress()).disabled(recording)
    }
    private func group<C: View>(_ title: String, @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.footnote).foregroundStyle(R8.text.opacity(0.55)).padding(.leading, 20).padding(.top, 20).padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 0) { rows() }
                .padding(.horizontal, 19)
                .containerGlass(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
    }
    /// which grid: the same pills as before, the chosen one lit
    private var gridKinds: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { k in
                let on = gridKind == k
                Text(["Thirds", "Centre", "Square"][k]).font(R8.small)
                    .foregroundStyle(on ? R8.accent : R8.text.opacity(0.7))
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(Capsule().fill(on ? R8.selectedPillColour : Color.white.opacity(0.08)))
                    .contentShape(Capsule())
                    .onTapGesture { gridKind = k; Haptics.tick() }
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 10)
    }
}

import SwiftUI
import UIKit
import PhotosUI

/// Settings (3 Dec, Pulkit's pick: mockup A). A short sheet so the live picture stays in sight.
/// The film's name on the left, put-back and done on the right; four tabs; under them one card with every
/// control of that tab showing at once. Spacing to Pulkit's system: 12 at the sides, 16 between blocks, 8 between items.
struct MoreSheet: View {
    /// (4 Dec) a photo from the library is being developed: the camera-only rows (shape, step print) are left out
    var developing = false
    @Binding var look: Look
    @ObservedObject var cam: CameraModel
    let film: Film
    @Binding var fps: Int
    var fillH: CGFloat? = nil         // (14 Dec 22:48) the card's whole height, reaching the screen's foot (nil: as before)
    @Binding var shape: String
    var recording: Bool
    /// (3 Dec, Pulkit's idea C) shown in place of the buttons under the picture, not as a sheet
    var inline = false
    var onDone: (() -> Void)? = nil
    /// (6 Dec, one mode) the film test sheet, which was a press and hold on Pro's readout
    var onTestSheet: (() -> Void)? = nil
    var onChartSheet: (() -> Void)? = nil      // (7 Dec) every film on the colour chart, for the colour sign-off
    var onColourCheck: (() -> Void)? = nil     // (8 Dec) every film on every camera, on one known picture
    var onLookPhotos: (([UIImage]) -> Void)? = nil   // (8 Dec, Pulkit: hero looks) every look on photos you pick, true app renders
    @State private var lookPicks: [PhotosPickerItem] = []
    /// (8 Dec, Pulkit: "Reel 8 + Creme (as a recipe)", "have an undo button there") the pair being tuned, and Undo
    var recipeTitle: String = ""
    var canUndo = false
    var onUndo: (() -> Void)? = nil
    var canRedo = false                 // (10 Dec, Pulkit: "undo + redo as well")
    var onRedo: (() -> Void)? = nil
    /// (10 Dec, Pulkit's presets) the camera and film pair the presets belong to ("" for none), and a way to say a word
    var presetKey: String = ""
    var say: (String) -> Void = { _ in }
    /// what a version starts as before it has been touched: the camera as it comes
    var freshLook: (() -> Look)? = nil
    @AppStorage("showNumbersV2") private var showNumbers = false    // (6 Dec) off by default, a choice in Lab
    @Environment(\.dismiss) private var dismiss
    @AppStorage("whiteBalance") private var whiteBalance = 0
    @AppStorage("autoPhotos") private var autoPhotos = false
    @AppStorage("gridOn") private var gridOn = false
    @AppStorage("levelOn") private var levelOn = false
    @AppStorage("gridKind") private var gridKind = 0          // (7 Dec, quality of life) 0 thirds, 1 centre cross, 2 square
    @AppStorage("zebraOn") private var zebraOn = false        // (7 Dec, quality of life) blown-out whites flicker on the screen
    @AppStorage("hdrPicture") private var hdrPicture = false
    @AppStorage("stressTest") private var stressTest = false   // (8 Dec) the shutter starts the stress test
    @AppStorage("realismCheck") private var realismCheck = false   // (8 Dec) the shutter runs the realism check
    @AppStorage("devSession") private var devSession = false   // (8 Dec) the shutter runs the developer session   // (8 Dec) test: the camera's 10-bit HDR picture
    @AppStorage("camPageOn") private var camPageOn = true     // (8 Dec, Pulkit) either page of the card can be turned off, not both
    @AppStorage("looksPageOn") private var looksPageOn = true
    @AppStorage("placeOn") private var placeOn = false        // (7 Dec, quality of life) photos keep where they were taken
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
    @AppStorage("sharpPicture") private var sharpPicture = false
    @AppStorage("desqueeze") private var desqueeze = 1.0
    @AppStorage("motionBlur") private var motionBlur = false     // (11 Dec) the film shutter's smear on moving things (test)       // (11 Dec) anamorphic adapter: 1, 1.33 or 1.5
    @AppStorage("stepPrint") private var stepPrint = 0
    @AppStorage("stepStrength") private var stepStrength = 2
    /// how tall the settings part is when shown under the picture: four settings, the rest scrolls
    static let inlineBodyH: CGFloat = 4 * 60 + 22         // (4 Dec) four settings, and the top of a fifth peeking when there is more
    static let tabIcons: [Tab: String] = [.look: "circle.lefthalf.filled", .colour: "circle.lefthalf.filled", .lens: "camera.aperture",
                                          .wear: "camera", .lab: "film"]
    static let icons: [String: String] = [
        "Grain": "circle.dotted", "Glow": "sun.max", "Halation": "sun.max", "Bloom": "sun.haze", "Diffusion": "circle.circle",
        "Warmth": "thermometer.medium", "Highlights": "sun.max", "Shadows": "moon", "Whites": "circle", "Blacks": "circle.fill", "Saturation": "drop.halffull", "Vibrance": "paintpalette", "Shadow colour": "circle.bottomhalf.filled", "Shadow strength": "circle.bottomhalf.filled",
        "Light colour": "circle.tophalf.filled", "Anamorphic": "arrow.left.and.right", "Motion blur": "wind", "85 filter": "camera.filters", "Light strength": "circle.tophalf.filled", "Cyan": "drop", "Magenta": "drop.halffull", "Yellow": "drop.fill",
        "Dark corners": "camera.aperture", "Flicker": "lightbulb", "Wobble": "water.waves", "Dust and hairs": "allergens", "Lens smudge": "hand.point.up",
        "Push / pull": "plusminus", "Colour punch": "paintpalette", "Expired film": "hourglass",
        "Bleach bypass": "drop.triangle", "Cross process": "arrow.triangle.swap", "Highlight roll-off": "sun.max.trianglebadge.exclamationmark",
        "Edge outline": "square.dashed", "Colour smear": "paintbrush.pointed", "Print": "photo",
        "Frame rate": "speedometer", "Picture": "sparkles.rectangle.stack", "Shape": "rectangle", "White balance": "sun.min", "Auto exposure": "plusminus.circle",
        "Light leak when a clip starts": "bolt", "Film frame": "rectangle.inset.filled", "Camera whirr": "gearshape.2",
        "Films in the strip": "square.stack", "Show numbers": "number", "Save to Photos too": "photo.on.rectangle", "Grid": "grid",
        "Level": "level", "Shutter vibration": "iphone.radiowaves.left.and.right", "Date stamp": "calendar", "Record sound": "mic",
        "Mirror selfies": "person.crop.rectangle",
    ]
    private func icon(_ name: String) -> some View {
        Image(systemName: Self.icons[name] ?? "slider.horizontal.3").font(R8.iconRow)
            .foregroundStyle(R8.text.opacity(0.7)).frame(width: 22)
    }
    private func named(_ name: String) -> some View {
        Text(name).font(.subheadline).lineLimit(1)
    }
    /// (7 Dec, quality of life) which grid: our pills, the chosen one lit
    private var gridKinds: some View {
        GlassChoices(items: ["Thirds", "Centre", "Square"], selected: gridKind) { gridKind = $0 }
            .frame(width: 240).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 8)
    }
    private func switchRow(_ name: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            named(name)
            Spacer(minLength: 8)
            Toggle(name, isOn: on).labelsHidden().tint(R8.accent).fixedSize()
        }
        .frame(height: inline ? 60 : Self.rowH)
    }
    private var bodyH: CGFloat { inline ? Self.inlineBodyH + Self.barH + 14 : Self.labH }

    struct Effect: Identifiable {
        let name: String; let key: WritableKeyPath<Look, Float>; let lo: Float
        var left: String? = nil; var right: String? = nil
        var fmt: ((Float) -> String)? = nil
        /// (4 Dec) a few plain words beside a technical name
        var hint: String? = nil
        /// (8 Dec, Pulkit: "either it is 0 or 100, there shouldn't be negative") shown 0 to 100: 0 none, 50 the film's own amount
        var half = false
        /// (10 Dec) the value's own size when it is not -1...1: Brightness is kept in stops, -3...3
        var scale: Float = 1
        /// (10 Dec, Pulkit: "warmth slider can have gradient... glow slider can glow once it reaches 100") the colours the
        /// ruler is painted with, left to right (red, green, blue each 0...1), and whether the knob glows near the top
        var paint: [[Double]]? = nil
        var glow = false
        var id: String { name }
    }
    enum Tab: String, CaseIterable { case look = "Picture", colour = "Colour", lens = "Lens", wear = "Camera", lab = "Film" }
    /// (4 Dec, Pulkit: "the previous menu was better in terms of control") every slider one tap away again, in five
    /// tabs. Wear's sliders sit in Look. Film sound, roll countdown and photo frame were taken out of the app (4 Dec);
    /// they are in the project's history if they come back.
    // (5 Dec, Pulkit agreed the layout) each tab answers one question. Look: how light behaves on the film. Colour: the colours
    // you want. Lens: what the glass does. Wear: faults and age (it replaces Camera, whose settings went to the picture's
    // own buttons). Lab: how the film is developed and printed.
    // (14 Dec, Pulkit with the DOP and colourist: "jumping between them is crazy") four tabs, each setting where it happens
    // on a real camera: Picture (light and colour), Film (the film and the lab), Lens (the glass and what is on it),
    // Camera (the body). The old Colour tab's sliders are in Picture; the case stays only so old code keeps compiling.
    static let shown: [Tab] = [.look, .lab, .lens, .wear]
    /// (14 Dec, Pulkit picked "b") print timing: the lab's printer lights in plain words. One printer point is 1/12 of a stop
    static let printEffects: [Effect] = [
        Effect(name: "Print brightness", key: \.lab.prBright, lo: -1, left: "Darker", right: "Lighter", hint: "The lab's printer light, up to 12 points (1 stop)", paint: [[0.30, 0.28, 0.26], [1, 0.97, 0.90]]),
        Effect(name: "Print warmth", key: \.lab.prWarm, lo: -1, left: "Cool", right: "Warm", hint: "Blue and red printer light, up to 6 points", paint: [[0.31, 0.55, 1], [0.85, 0.83, 0.80], [1, 0.56, 0.02]]),
        Effect(name: "Print tint", key: \.lab.prTint, lo: -1, left: "Green", right: "Magenta", hint: "Green printer light, up to 8 points", paint: [[0.25, 0.76, 0.35], [0.85, 0.83, 0.80], [0.88, 0.25, 0.78]]),
    ]
    static let effects: [Tab: [Effect]] = {
        let all = Array(effectsByOld.values.joined()), find = { (n: String) in all.first { $0.name == n } }
        let pick = { (ns: [String]) in ns.compactMap(find) }
        return [.look: pick(["Brightness", "Contrast", "Highlights", "Shadows", "Whites", "Blacks", "Soft highlights", "Warmth", "Tint",
                             "Saturation", "Vibrance", "Red or cyan", "Blue or yellow", "Shadow colour", "Shadow strength",
                             "Light colour", "Light strength", "Colour punch"]),
                .lab: pick(["Grain", "Grain size", "Dust and hairs", "Halation", "Fade", "Push / pull", "Flash", "Bleach bypass", "Cross process"]),
                .lens: pick(["Mist", "Bloom", "Star filter", "Colour fringing", "Purple fringing", "Old glass", "Soft edges",
                             "Lens smudge", "Lens bend", "Dark corners"]),
                .wear: pick(["Wobble", "Flicker", "Edge outline", "Colour smear"])]   // (14 Dec 23:01) Dust and hairs moved to Film, with the grain
    }()
    /// the sliders by name, for the tabs above (names must match the list above exactly)
    static func named(_ t: Tab, _ ns: [String]) -> [Effect] { (effects[t] ?? []).filter { ns.contains($0.name) } }
    static let effectsByOld: [Tab: [Effect]] = [
        // (10 Dec, Pulkit: settings "should be understood by a 8 year old to 80 year old") the first tab is Basics: the
        // sliders most people need, in plain words, then the rest of Look below them. Warmth came here from Colour.
        // Fade is the Lab's "Expired film" (the same setting), so it is here only.
        .look: [Effect(name: "Brightness", key: \.ev, lo: -1, left: "Darker", right: "Brighter", scale: 3, paint: [[0.30, 0.28, 0.26], [1, 0.97, 0.90]]),
                Effect(name: "Contrast", key: \.contrast, lo: -1, left: "Softer", right: "Punchier", paint: [[0.50, 0.48, 0.46], [0.50, 0.48, 0.46], [1, 0.97, 0.90]]),
                // (13 Dec, Pulkit: "make the photo editor as rich as possible") the scan's own tones, after the film
                Effect(name: "Highlights", key: \.lab.hi, lo: -1, left: "Darker", right: "Brighter", hint: "Only the bright parts", paint: [[0.30, 0.28, 0.26], [1, 0.97, 0.90]]),
                Effect(name: "Shadows", key: \.lab.sh, lo: -1, left: "Darker", right: "Brighter", hint: "Only the dark parts", paint: [[0.30, 0.28, 0.26], [1, 0.97, 0.90]]),
                Effect(name: "Whites", key: \.lab.wh, lo: -1, left: "Duller", right: "Brighter", hint: "How bright the brightest parts go", paint: [[0.30, 0.28, 0.26], [1, 0.97, 0.90]]),
                Effect(name: "Blacks", key: \.lab.bl, lo: -1, left: "Deeper", right: "Lifted", hint: "How dark the darkest parts go", paint: [[0.30, 0.28, 0.26], [1, 0.97, 0.90]]),
                Effect(name: "Warmth", key: \.filter, lo: -1, left: "Cool", right: "Warm", paint: [[0.31, 0.55, 1], [0.85, 0.83, 0.80], [1, 0.56, 0.02]]),
                // (10 Dec, Pulkit picked "Smooth Warmth + Tint") Tint came here from Colour ("Green or magenta"), right under Warmth
                Effect(name: "Tint", key: \.magenta, lo: -1, left: "Green", right: "Magenta", paint: [[0.25, 0.76, 0.35], [0.85, 0.83, 0.80], [0.88, 0.25, 0.78]]),
                Effect(name: "Grain", key: \.grain, lo: -1, hint: "The speckle of film", half: true, paint: [[0.45, 0.43, 0.40], [1, 0.97, 0.90]]),
                Effect(name: "Grain size", key: \.lab.grainSize, lo: -1, left: "Fine", right: "Chunky", paint: [[0.45, 0.43, 0.40], [1, 0.97, 0.90]]),
                /* (10 Dec, Pulkit: "halation isn't glow") was "Glow" */ Effect(name: "Halation", key: \.glow, lo: 0, hint: "Red halo round bright lights", paint: [[0.80, 0.74, 0.66], [1, 0.35, 0.16]], glow: true),
                Effect(name: "Fade", key: \.lab.age, lo: 0, hint: "Like old, faded film", paint: [[1, 0.56, 0.02], [0.72, 0.69, 0.63]]),
                Effect(name: "Bloom", key: \.bloom, lo: 0, hint: "Soft haze over bright areas, as from a hazy lens", paint: [[0.45, 0.43, 0.40], [1, 0.90, 0.70]]),
                Effect(name: "Mist", key: \.diffusion, lo: 0, hint: "A mist filter on the lens, 1/8 to 2", paint: [[0.45, 0.43, 0.40], [0.80, 0.88, 1]]),   // (14 Dec) a real filter now (spektrafilm); its type is the row below
                Effect(name: "Soft highlights", key: \.lab.rolloff, lo: 0, hint: "Bright areas fade out gently", paint: [[0.45, 0.43, 0.40], [1, 0.97, 0.90]])],
        .colour: [Effect(name: "Saturation", key: \.lab.sat, lo: -1, left: "Less", right: "More", hint: "All colours", paint: [[0.54, 0.52, 0.50], [1, 0.42, 0.16]]),
                  Effect(name: "Vibrance", key: \.lab.vib, lo: -1, left: "Less", right: "More", hint: "Quiet colours most, strong ones less", paint: [[0.54, 0.52, 0.50], [0.25, 0.60, 1]]),
                  Effect(name: "Red or cyan", key: \.cyan, lo: -1, left: "Red", right: "Cyan", paint: [[1, 0.30, 0.24], [0.85, 0.83, 0.80], [0.13, 0.78, 0.84]]),
                  Effect(name: "Blue or yellow", key: \.yellow, lo: -1, left: "Blue", right: "Yellow", paint: [[0.24, 0.42, 1], [0.85, 0.83, 0.80], [1, 0.82, 0.12]]),
                  // (11 Dec) colour for the dark parts and the bright parts on their own (Lightroom's split toning)
                  Effect(name: "Shadow colour", key: \.lab.shHue, lo: -1, left: "Warm", right: "Cool", hint: "Which colour the dark parts take", paint: [[1, 0.30, 0.55], [1, 0.55, 0.15], [0.80, 0.85, 0.15], [0.20, 0.80, 0.40], [0.25, 0.60, 1], [0.60, 0.35, 1], [1, 0.30, 0.55]]),
                  Effect(name: "Shadow strength", key: \.lab.shAmt, lo: 0, hint: "How much of it", paint: [[0.45, 0.43, 0.40], [0.20, 0.80, 0.40]]),
                  Effect(name: "Light colour", key: \.lab.liHue, lo: -1, left: "Warm", right: "Cool", hint: "Which colour the bright parts take", paint: [[1, 0.30, 0.55], [1, 0.55, 0.15], [0.80, 0.85, 0.15], [0.20, 0.80, 0.40], [0.25, 0.60, 1], [0.60, 0.35, 1], [1, 0.30, 0.55]]),
                  Effect(name: "Light strength", key: \.lab.liAmt, lo: 0, hint: "How much of it", paint: [[0.45, 0.43, 0.40], [1, 0.86, 0.62]]),
                  Effect(name: "Colour punch", key: \.lab.punch, lo: -1, left: "Calmer", right: "Deeper", paint: [[0.54, 0.52, 0.50], [0.80, 0.60, 0.45], [1, 0.42, 0.16]])],
        .lens: [Effect(name: "Lens bend", key: \.lens.bend, lo: -1, left: "Pinch", right: "Bulge", hint: "Lines curve in or out"),
                Effect(name: "Colour fringing", key: \.lens.fringe, lo: 0, hint: "Red and blue edges", paint: [[0.45, 0.43, 0.40], [1, 0.30, 0.24], [0.24, 0.42, 1]]),
                Effect(name: "Purple fringing", key: \.lens.purple, lo: 0, hint: "Purple edge on bright things", paint: [[0.45, 0.43, 0.40], [0.70, 0.35, 1]]),
                Effect(name: "Star filter", key: \.lens.star, lo: 0, hint: "Bright points turn into stars", paint: [[0.45, 0.43, 0.40], [1, 0.85, 0.35]]),
                // (10 Dec, Pulkit: "remove the prism filter") Rainbow streaks is out of the list; looks saved with it draw without it
                Effect(name: "Old glass", key: \.lens.glass, lo: 0, hint: "Dirty, smudged, yellowed lens", paint: [[0.45, 0.43, 0.40], [0.80, 0.66, 0.36]]),
                Effect(name: "Soft edges", key: \.lens.soft, lo: 0, hint: "Blurry, colours split toward the corners"),
                Effect(name: "Dark corners", key: \.corners, lo: -1, half: true, paint: [[0.85, 0.83, 0.80], [0.22, 0.20, 0.19]]),
                Effect(name: "Lens smudge", key: \.smudge, lo: 0, hint: "A hazy lens", paint: [[0.45, 0.43, 0.40], [0.85, 0.88, 0.92]])],
        .wear: [Effect(name: "Dust and hairs", key: \.dust, lo: -1, half: true), Effect(name: "Flicker", key: \.flicker, lo: -1, hint: "The light wavers", half: true, paint: [[0.45, 0.43, 0.40], [1, 0.88, 0.45]]),
                Effect(name: "Wobble", key: \.wobble, lo: -1, hint: "The picture shakes", half: true),
                Effect(name: "Edge outline", key: \.lab.edge, lo: 0, hint: "Like old video tape"),
                Effect(name: "Colour smear", key: \.lab.smear, lo: 0, hint: "Like old video tape", paint: [[1, 0.30, 0.24], [0.25, 0.76, 0.35], [0.24, 0.42, 1]])],
        .lab: [Effect(name: "Push / pull", key: \.lab.push, lo: -1, fmt: { v in
                    let st = Double(v) * 2
                    return abs(st) < 0.05 ? "None" : String(format: st > 0 ? "Push %.1f stop" : "Pull %.1f stop", abs(st)) + (abs(st) > 1.05 ? "s" : "")
               }, paint: [[0.30, 0.28, 0.26], [1, 0.97, 0.90]]),
               Effect(name: "Flash", key: \.lab.flash, lo: 0, hint: "Light given to the film before the shot: murky, lifted shadows", paint: [[0.10, 0.11, 0.10], [0.45, 0.50, 0.44]]),
               Effect(name: "Bleach bypass", key: \.lab.bypass, lo: 0, hint: "Silver left in: deeper blacks, quieter colour", paint: [[1, 0.56, 0.02], [0.78, 0.80, 0.82]]),
               Effect(name: "Cross process", key: \.lab.cross, lo: 0, hint: "Shifted colours", paint: [[0.25, 0.76, 0.35], [0.85, 0.83, 0.80], [0.88, 0.25, 0.78]])],
    ]

    @State private var tab: Tab = .look
    static let titleH: CGFloat = 40
    @State private var touched = ""            // (4 Dec) the slider last moved: only it shows its plain-words hint
    @Namespace private var tabNS
    // the extras (3 Dec), kept apart from the look so older saved looks still load
    @AppStorage("whirr") private var whirr = false
    @AppStorage("glassStyle") private var glassStyle = 0
    @AppStorage("glassDark") private var glassDark = 0.3
    @AppStorage("favs") private var favs = ""
    @AppStorage("filmShow") private var filmShow = "all"
    private var starred: Bool { Self.favList(favs).contains(film.id) }
    static func favList(_ s: String) -> [String] { s.split(separator: ",").map(String.init) }
    // (4 Dec, Pulkit) "My films": the starred films ARE the strip, ten at most
    // (5 Dec, Pulkit: "for my testing sake give me all the filters. no capping") the row has no limit while testing; it was 10
    static let stackMax = 99
    // (5 Dec) a new user starts with the 13 films of the grid: one of each colour and strength, and black and white
    static let starter = Films.gridOrder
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

    static let back = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)     // the back pills' colour
    static let chosen = Color(red: 0x3F / 255.0, green: 0x26 / 255.0, blue: 0x08 / 255.0)   // the selected pill's colour
    static let rowH: CGFloat = 52
    // The redo (3 Dec, mockup v2): on black, no cards; light text tabs with an orange dot; ruler sliders.
    // Room to breathe: 20 at the sides, 28 under the sheet's top, 28 to the tabs, 18 between settings.
    private static let top: CGFloat = 28, side: CGFloat = 20, headH: CGFloat = 40, tabsH: CGFloat = 34, settingH: CGFloat = 66, hintH: CGFloat = 44
    /// the sheet fits the tab that is open, so there is never empty space at the bottom
    static func height(_ t: Tab) -> CGFloat {
        let body: CGFloat = t == .lab ? labH + 8 : CGFloat(effects[t]?.count ?? 4) * settingH + hintH + (t == .lens ? 84 : 0)     // (10 Dec) Basics also holds the grain type row
        return top + headH + 28 + tabsH + 8 + body + 12
    }
    static let height: CGFloat = height(.look)
    private static let labH: CGFloat = 5 * settingH + 8          // the Lab scrolls: it has more than fits

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            card
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.height(Self.height(tab))])
    }

    /// (14 Dec 22:48) reaching the screen's foot, the card's bottom corners follow the phone's own (about 55, less the 12 at the sides)
    static var homeBar: CGFloat { (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first?.safeAreaInsets.bottom ?? 0 }
    private var cardShape: UnevenRoundedRectangle {
        let b: CGFloat = inline && Self.homeBar > 0 ? 43 : 30
        return UnevenRoundedRectangle(cornerRadii: .init(topLeading: 30, bottomLeading: b, bottomTrailing: b, topTrailing: 30), style: .continuous)
    }
    /// the least height of the card: four settings and a peek, the line, the tabs, and the home-bar strip
    static var inlineMinH: CGFloat { 10 + (inlineBodyH + 14 - 11) + 1 + barH + 4 + homeBar }
    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            // (10 Dec, Pulkit, of the row standing between the cards: "i don't like this. revert to it being inside")
            // (14 Dec 21:28, Pulkit: "cramped with the preset up top", picked B) the presets row is no longer pinned: it is
            // the first thing in the list and scrolls away; Undo and Redo moved up beside the tick on the picture.
            // (21:38, his drawing: an arrow from the presets to the picture's top right) the presets now sit there (PresetPill)
            Spacer().frame(height: 10)
            if !inline {
                header
                Spacer().frame(height: 28)
            }
            if !inline { tabs; Spacer().frame(height: 8) }
            if inline {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        tabContent
                    }
                    .padding(.horizontal, 11).padding(.bottom, 14)
                }
                    // (8 Dec, Pulkit's recording of Claude's app; "bad execution" of a frosted band, which showed as a grey box)
                    // ("still not right" with rows blurring one by one) Apple's own soft scroll edge, the one Claude's app uses
                    // under its top bar: a short bar of air at the top, and what scrolls under it blurs and dims progressively
                    .modifier(AppleSoftEdge())
                    .mask(fade)                                     // the fade first: put on after the widening, it cut the knob at the margin
                    .padding(.horizontal, -11)                      // the scroll view reaches into the margin, so a knob at the far end is whole
                    // (5 Dec, Pulkit: "the entire sliders can be merged with the bottom pane, making it one section") the
                    // settings and their tabs are one glass card now: the settings scroll inside it, above a thin line
                    // and the row of tabs. Before, the settings lay loose on black and the tabs floated in a bar of their own.
                    .frame(height: fillH.map { $0 - 10 - 1 - Self.barH - 4 - Self.homeBar } ?? (bodyH - Self.barH - 1 - 10))
                    .scrollBounceBehavior(.basedOnSize)
                    // (4 Dec, Pulkit: "scroll comes over the nos.") no scroll bar: it sat on top of the values. The fade at the
                    // foot and the row peeking through it say there is more below
                    .scrollIndicators(.hidden)
                Rectangle().fill(R8.text.opacity(0.1)).frame(height: 1).padding(.horizontal, -19)
                tabBar
            } else { tabContent }
            if !inline { Spacer(minLength: 0) }
        }
        // (4 Dec, Pulkit: "align the labels with the main text") 19 at the sides: every label now starts under the film's
        // name on the picture, and every value ends under its tick button
        .padding(.horizontal, inline ? 19 : Self.side).padding(.top, inline ? 0 : Self.top).padding(.bottom, inline ? 4 + Self.homeBar : 0)
        .foregroundStyle(R8.text)
        .background {
            if inline { Color.clear.containerGlass(cardShape) } else { Color.black }
        }
        .clipShape(inline ? cardShape : UnevenRoundedRectangle(cornerRadii: .init(), style: .continuous))   // (8 Dec) nothing pokes past the card's rounded edge
        .animation(.spring(response: 0.35, dampingFraction: 0.9), value: tab)
    }

    // MARK: - presets (10 Dec): three versions of the look for each camera and film pair
    // (10 Dec, Pulkit, of the first build: "i made tweak and clicked on abc. all of them saved. so confusing") no plus, no
    // Save, no Update. A, B and C are three versions and one is always lit: the sliders on screen are the lit one's, and
    // stay with it. Tapping a letter only moves to that version. The lit version is the film's own look (kept as before);
    // the other two wait here.
    /// (10 Dec, Pulkit: "if you made a change then - we should show that the changes have been made") an orange dot on a
    /// preset whose sliders differ from how the camera comes, and on a tab that holds one of those sliders
    private func tabHasChanges(_ t: Tab) -> Bool {
        guard !presetKey.isEmpty, let f = freshLook?() else { return false }
        if (Self.effects[t] ?? []).contains(where: { abs(look[keyPath: $0.key] - f[keyPath: $0.key]) > 0.004 }) { return true }
        switch t {
        case .lens: return look.lens.kind != f.lens.kind || look.lab.mistKind != f.lab.mistKind || look.lens.starKind != f.lens.starKind || look.lens.starGrid != f.lens.starGrid
        case .lab: return look.lab.print != f.lab.print || look.lab.grainKind != f.lab.grainKind
            || Self.printEffects.contains(where: { abs(look[keyPath: $0.key] - f[keyPath: $0.key]) > 0.004 })
        default: return false
        }
    }
    private var changeDot: some View { Circle().fill(R8.accent).frame(width: 6, height: 6) }
    @ViewBuilder private var tabContent: some View {
        switch tab {
        case .lab: labRows
        case .wear:
            // Camera: the body. Edge outline and colour smear are video tape's faults, so only the tape cameras show them
            let tape = ["minidv", "vhs"].contains(UserDefaults.standard.string(forKey: "cam") ?? "")
            VStack(spacing: 0) {
                group("Movement") { rows(.wear, ["Wobble", "Flicker"]); motionPick; stepPick }
                group("Wear") { wearSwitches }
                if tape { group("Tape") { rows(.wear, ["Edge outline", "Colour smear"]) } }
            }
        case .lens:
            // Lens: the glass, the filters screwed on it (85, mist, star) and its flaws. Mist type sits under the Mist slider
            VStack(spacing: 0) {
                group("Filters") {
                    if FilmRenderer.tungsten.contains(Films.pairB[film.id] ?? film.id) { filter85Pick }
                    rows(.lens, ["Mist"]); mistPick; rows(.lens, ["Bloom", "Star filter"]); starKindPick
                }
                group("Flaws") { rows(.lens, ["Colour fringing", "Purple fringing", "Old glass", "Soft edges", "Lens smudge", "Lens bend", "Dark corners"]) }
                // (16 Dec, Pulkit: "Lens can be way down as it's not used that frequently") the lens rows go last in the tab
                group("Lens") { if Lens.kinds.count > 1 { lensKindPick }; picturePick; desqueezePick }   // (14 Dec) one lens left: no row to pick from
            }
        default:
            VStack(spacing: 0) {
                group("Exposure") { rows(.look, ["Brightness", "Contrast"]) }
                group("Tones") { rows(.look, ["Highlights", "Shadows", "Whites", "Blacks", "Soft highlights"]) }
                group("White balance") { rows(.look, ["Warmth", "Tint"]) }
                group("Colour") { rows(.look, ["Saturation", "Vibrance", "Colour punch", "Red or cyan", "Blue or yellow"]) }
                group("Split tone") { rows(.look, ["Shadow colour", "Shadow strength", "Light colour", "Light strength"]) }
            }
        }
    }
    private var fade: some View {
        // (8 Dec, Pulkit: "the ellipse is merging") a longer fade at the top, so a knob scrolling up melts away before the
        // card's rounded top instead of sitting on its edge
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.03),
                               .init(color: .black, location: 0.95), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    // MARK: - the film's name on the left; put back and done on the right
    private var header: some View {
        FilmHeader(film: film)
    }

    // MARK: - the four tabs: words, the open one bright with an orange dot under it
    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Self.shown, id: \.self) { t in
                let on = tab == t
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { tab = t }; tick() } label: {
                    VStack(spacing: 5) {
                        Image(systemName: Self.tabIcons[t] ?? "circle").font(R8.iconTab)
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
                Image(systemName: Self.tabIcons[t] ?? "circle").font(R8.iconTab)
                    .symbolEffect(.bounce, value: on)
                    .frame(height: 22)
                    .overlay(alignment: .topTrailing) { if tabHasChanges(t) { changeDot.offset(x: 9, y: -3) } }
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
    /// (4 Dec, Pulkit) the same liquid glass as the buttons under the viewfinder: the dark glass pill behind, and the
    /// lens that sits under the chosen tab, slides to the next one and bends what is under it. The bar reaches the
    /// picture's own left and right edges.
    private var tabBar: some View {
        let main = Self.shown
        return GlassGroup(spacing: 0) {
            GeometryReader { g in
                let slot = (g.size.width - 8) / CGFloat(main.count), idx = main.firstIndex(of: tab)
                let x = 4 + slot * CGFloat(idx ?? 0)
                ZStack(alignment: .leading) {
                    LensBody(press: 0).frame(width: slot, height: Self.barH - 8).offset(x: x).opacity(idx == nil ? 0 : 1)
                    HStack(spacing: 0) { ForEach(main, id: \.self) { t in tabItem(t) } }
                        .padding(.horizontal, 4)
                }
                .frame(width: g.size.width, height: Self.barH, alignment: .leading)       // no glass of its own: it is the card's last row
            }
            .frame(height: Self.barH)
        }
        .padding(.horizontal, -15)                               // to the card's edges, less the 4 the lens keeps from them
    }

    /// (10 Dec, Pulkit picked "Both") the kind of grain, as the Lab's Print row: its name, what it is, the pills
    private var grainPick: some View {
        let k = Lab.grains.indices.contains(look.lab.grainKind) ? look.lab.grainKind : 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                named("Type")
                Spacer()
                Text(Lab.grains[k].about).font(.caption).foregroundStyle(R8.accent).lineLimit(1)
            }
            GlassChoices(items: Lab.grains.map { $0.short }, selected: k) { i in look.lab.grainKind = i }
        }
        .padding(.top, 14).padding(.bottom, 6)
    }

    /// (14 Dec, Pulkit: "do it") the mist filter's type, as Grain type: its name, what it is, the pills. Mist above is its strength
    /// (15 Dec) the star filter's kind, shown once the star filter is on
    @ViewBuilder private var starKindPick: some View {
        if look.lens.star > 0.004 {
            pillRow("Star type", ["Cross", "Rainbow"], selected: min(look.lens.starKind, 1)) { i in
                guard !recording else { return }
                look.lens.starKind = i; tick()
            }
            pillRow("Grid", ["Fine", "Medium", "Coarse"], selected: min(max(look.lens.starGrid, 0), 2)) { i in
                guard !recording else { return }
                look.lens.starGrid = i; tick()
            }
        }
    }
    private var mistPick: some View {
        let k = Lab.mists.indices.contains(look.lab.mistKind) ? look.lab.mistKind : 1
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                named("Mist type")
                Spacer()
                Text(Lab.mists[k].about).font(.caption).foregroundStyle(R8.accent).lineLimit(1)
            }
            GlassChoices(items: Lab.mists.map { $0.short }, selected: k) { i in look.lab.mistKind = i }
        }
        .padding(.top, 14).padding(.bottom, 6)
    }

    // MARK: - the Lab: darkroom choices for people who want them. All off to start
    private var labRows: some View {
        // (11 Dec) on 16mm every film with its own real-film table has the print choice (Vision3 50D had none)
        let own16 = UserDefaults.standard.string(forKey: "cam") == "16mm" && !FilmRenderer.slides16.contains(film.id)
            && Bundle.main.url(forResource: "sf_r16_" + FilmRenderer.r16Name(film.id), withExtension: "png") != nil
        let can = own16 || Lab.negative[film.id] != nil || (Films.pairB[film.id] != nil && !FilmRenderer.slides16.contains(Films.pairB[film.id] ?? "")), pr = look.lab.print   // (11 Dec) real-film stocks too
        return VStack(alignment: .leading, spacing: 0) {
            // Film: the film itself (grain, halation, age), how the lab develops it, then how it is printed
            group("Grain") { rows(.lab, ["Grain", "Grain size"]); grainPick; rows(.lab, ["Dust and hairs"]) }   // (14 Dec 23:01, Pulkit: "dust, hairs and grains should be grouped")
            group("Light on the film") { rows(.lab, ["Halation", "Fade"]) }
            group("Developing") { rows(.lab, ["Push / pull", "Flash", "Bleach bypass", "Cross process"]) }
            if can {                                        // a film with no print choice shows no Print card
              group("Print") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        named("Print")
                        Spacer()
                        Text(Lab.prints[min(pr, Lab.prints.count - 1)].about).font(.caption).foregroundStyle(R8.accent).lineLimit(1)
                    }
                    let hide = Lab.samePrint[FilmRenderer.r16Name(film.id)] ?? []
                    let shown = Lab.prints.indices.filter { !hide.contains($0) && (Lab.prints[$0].tag != "sc" || Lab.scanFilms.contains(FilmRenderer.r16Name(film.id))) }
                    GlassChoices(items: shown.map { Lab.prints[$0].short }, selected: shown.firstIndex(of: pr) ?? 0) { i in look.lab.print = shown[i] }
                }
                .padding(.top, 14).padding(.bottom, 6)
                // (14 Dec, Pulkit picked "b") the print's timing, as the lab's printer lights: real (split) films only
                if let si = FilmRenderer.splitInfo[FilmRenderer.r16Name(Films.pairB[film.id] ?? film.id)], !si.positive {
                    ForEach(Self.printEffects) { e in sliderRow(e) }
                }
              }
            }
            // (10 Dec, Pulkit: "I want setting revamped with separate icon") the app's own switches (saving, grid, sound,
            // selfies, test tools) left the Lab for Settings, behind its own button on the camera screen (AppSettings.swift)
            // (10 Dec, Pulkit: "no need to have credits in the lab section since it's there in setting section") the credit
            // (CC BY-SA) is in Settings, under About, where it stays in sight
        }
    }

    // MARK: - sister settings in one card (14 Dec, Pulkit: "sister settings can be clubbed")
    /// (14 Dec 22:02, Pulkit: "icons along with exposure and a very small supporting copy", agreed sheet) each group's
    /// icon (Apple's outline symbols; none repeats a tab's icon) and one short line under its name
    static let groupInfo: [String: (icon: String, note: String)] = [
        "Exposure": ("sun.max", "How bright, how punchy"),
        "Tones": ("slider.vertical.3", "The bright and the dark parts"),
        "White balance": ("thermometer.medium", "Warm or cool light"),
        "Colour": ("paintpalette", "How rich the colours are"),
        "Split tone": ("square.split.diagonal", "Tint the shadows and the lights"),
        "Lens": ("circle.circle", "The glass in front of the film"),
        "Filters": ("camera.filters", "What screws onto the lens"),
        "Flaws": ("drop", "Smudges, soft edges, dark corners"),
        "Grain": ("circle.grid.3x3", "The film's texture, dust and hairs"),
        "Light on the film": ("rays", "Glow around bright lights"),
        "Developing": ("testtube.2", "How the lab treats the film"),
        "Print": ("photo", "The paper it's printed on"),
        "Movement": ("arrow.up.and.down.and.arrow.left.and.right", "How the film runs through"),
        "Wear": ("sparkles", "Frame, light leak and sound"),
        "Tape": ("recordingtape", "Video tape's own faults"),
    ]
    @ViewBuilder private func groupHead(_ title: String) -> some View {
        if let g = Self.groupInfo[title] {
            HStack(spacing: 10) {
                // (22:20, Pulkit: "remove fill from the icons and make them bigger") bare icon, 20 pt
                Image(systemName: g.icon).font(.system(size: 20, weight: .medium)).foregroundStyle(R8.text.opacity(0.85))
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.footnote.weight(.semibold)).foregroundStyle(R8.text.opacity(0.85))
                    Text(g.note).font(.caption2).foregroundStyle(R8.text.opacity(0.45)).lineLimit(1)
                }
            }
        } else {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(R8.text.opacity(0.6))
        }
    }
    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        // (14 Dec, Pulkit: "the boxes were better ... in liquid glass style"; "'exposure' should stay out of the box, above
        // it") the group's name sits above its box, lined up with the names inside. The box is in the glass buttons'
        // family without being glass on glass (the panel already is): a faint fill and the thin even rim chosen for the
        // round buttons on 5 Dec. Inside, sliders sit closer (rows 58 tall)
        VStack(alignment: .leading, spacing: 0) {
            groupHead(title)
                .padding(.leading, 0).padding(.bottom, 10)     // (14 Dec 22:05, Pulkit: "empty space left of the icon") the icon lines up with the box's edge
            // (14 Dec 20:42, Pulkit's iPhone contact card as "good padding": text 20 in from the box edge, ~19 above
            // and below, round corners ~26) rows already carry ~14 of air on top, so 6 more on top and 20 below
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(R8.text.opacity(0.035)))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(R8.text.opacity(0.1), lineWidth: 0.75))
        }
        .padding(.top, 12).padding(.bottom, 14)
    }
    /// (14 Dec) inside a group named for them, sliders drop the repeated word: Grain > Amount, Size (Grain type > Type)
    static let shortName: [String: String] = ["Grain": "Amount", "Grain size": "Size"]
    /// the named sliders of a tab, in the order given
    private func rows(_ t: Tab, _ ns: [String]) -> some View {
        let all = Self.effects[t] ?? [], list = ns.compactMap { n in all.first { $0.name == n } }
        return VStack(alignment: .leading, spacing: 0) { ForEach(list) { e in sliderRow(e) } }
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
        let raw = look[keyPath: e.key] / e.scale, v = e.half ? (raw + 1) / 2 : raw
        let toLook: (Float) -> Float = { (e.half ? $0 * 2 - 1 : $0) * e.scale }
        let dead = e.name == "Halation" && Films.stopsHalation(film.id)     // (12 Dec) this film stops halation: greyed, says so
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                named(Self.shortName[e.name] ?? e.name)
                if let h = e.hint, touched == e.name { Text(h).font(.caption).foregroundStyle(R8.text.opacity(0.45)).lineLimit(1).minimumScaleFactor(0.8).truncationMode(.tail).transition(.opacity) }
                Spacer()
                if dead { Text("Not on this film").font(.footnote).foregroundStyle(R8.text.opacity(0.45)) } else {
                // (14 Dec, Pulkit: "Brighter" clips into the box's right side going +5 -> -5) the rolling-number animation was
                // on the whole label, so the word was rolled letter by letter while its width changed. Now only the number
                // rolls; the word swaps with a fade, and the label keeps its full width, pinned right
                valueLabel(label(e, v), v)
                    .foregroundStyle(abs(v) < 0.005 ? R8.text.opacity(0.35) : R8.accent)
                }
            }
            RulerSlider(value: Binding(get: { e.half ? (look[keyPath: e.key] / e.scale + 1) / 2 : look[keyPath: e.key] / e.scale }, set: { look[keyPath: e.key] = toLook($0); if touched != e.name { withAnimation(.easeOut(duration: 0.2)) { touched = e.name } } }), lo: e.half ? 0 : e.lo, paint: e.paint, glow: e.glow,
                        reset: { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { look[keyPath: e.key] = 0 }; tick() })   // double-tap the row to put it back
                .frame(height: 22)
                .opacity(dead ? 0.3 : 1).allowsHitTesting(!dead)
                .padding(.horizontal, inline ? -19 : 0)        // the knob's room hangs into the margin, so the ticks start exactly under the label and end under the value (14 Dec, Pulkit: "padding feels off": they sat 8 in from both)
                .accessibilityElement()
                .accessibilityLabel(e.name)
                .accessibilityValue(label(e, v))
                .accessibilityAdjustableAction { d in
                    let step: Float = d == .increment ? 0.05 : -0.05
                    look[keyPath: e.key] = toLook(min(1, max(e.half ? 0 : e.lo, ((v + step) * 100).rounded() / 100)))
                }
        }
        .frame(height: inline ? 58 : Self.settingH, alignment: .bottom)      // (4 Dec) 8 more between sliders: it looked crowded
    }

    private func valueLabel(_ s: String, _ v: Float) -> some View {
        // only a plain number at the end rolls ("Darker 5" -> word "Darker", number "5"); anything else ("+1 stop",
        // "Normal") stays one piece that fades
        let parts = s.split(separator: " ")
        let isNum: (Substring) -> Bool = { t in !t.isEmpty && t.allSatisfy { "0123456789+-.%".contains($0) } && t.contains(where: \.isNumber) }
        let num = parts.last.map { isNum($0) ? String($0) : "" } ?? ""
        let word = num.isEmpty ? s : parts.dropLast().joined(separator: " ")
        return HStack(spacing: 4) {
            if !word.isEmpty { Text(word).id(word).transition(.opacity) }
            if !num.isEmpty { Text(num).contentTransition(.numericText(value: Double(v))) }
        }
        .font(.footnote.monospaced()).lineLimit(1).fixedSize().layoutPriority(1)
        .animation(.snappy(duration: 0.2), value: s)
    }

    private func label(_ e: Effect, _ v: Float) -> String {
        let n = Int((v * 100).rounded())
        if let f = e.fmt { return f(v) }
        if let l = e.left, let r = e.right { return n == 0 ? "0" : n > 0 ? "\(r) \(n)" : "\(l) \(-n)" }   // (10 Dec) a two-way slider rests at 0, not "None"
        // (6 Dec, seen in the Simulator: "0" and "None" side by side) at zero, a slider that only adds says None; one
        // that starts from the film's own amount (it can go either way) says Normal; anything else is the number
        if e.half { return n == 0 ? "None" : "\(n)" }
        if n == 0 { return e.lo < 0 ? "Normal" : "None" }
        return e.lo < 0 && n > 0 ? "+\(n)" : "\(n)"
    }

    // MARK: - the few settings that are not sliders, each in the tab it belongs to (5 Dec)
    /// Lens: (4 Dec, Pulkit) Film: the small, soft frame the app began with. Sharp: about four times the detail
    /// Lens: (14 Dec, Pulkit) the lens itself, ray traced from its real glass (tools/lens)
    private var lensKindPick: some View {
        pillRow("Lens", Lens.kinds.map { $0.short }, selected: min(look.lens.kind, Lens.kinds.count - 1)) { i in look.lens.kind = i }
    }
    private var picturePick: some View {
        pillRow("Picture", ["Film", "Sharp"], selected: sharpPicture ? 1 : 0) { i in guard !recording else { return }; sharpPicture = i == 1 }
    }
    /// Lab: (11 Dec, Pulkit: "movement is too crisp") moving things smear as with a film shutter at 1/48 (24) or 1/36 (18)
    private var motionPick: some View {
        pillRow("Motion blur", ["Off", "On"], selected: motionBlur ? 1 : 0) { i in
            guard !recording else { return }
            motionBlur = i == 1; FilmRenderer.motionBlur = i == 1
        }
    }
    /// Lab: (11 Dec, Pulkit) Kodak's 85 filter, which lamp-balanced film needs in daylight. Off: daylight comes out blue.
    /// Shown only for lamp-balanced (tungsten) films.
    private var filter85Pick: some View {
        pillRow("85 filter", ["On", "Off"], selected: look.lab.no85 ? 1 : 0) { i in look.lab.no85 = i == 1 }
    }
    /// Lens: (11 Dec, Pulkit) an anamorphic adapter's squeezed picture, shown at its true shape
    private var desqueezePick: some View {
        let steps: [Double] = [1, 1.33, 1.5]
        return pillRow("Anamorphic", ["Off", "1.33×", "1.5×"], selected: steps.firstIndex { abs($0 - desqueeze) < 0.01 } ?? 0) { i in
            guard !recording else { return }
            desqueeze = steps[i]; FilmRenderer.desqueeze = Float(steps[i])
        }
    }
    /// Look: (4 Dec, Pulkit's idea) smeared, stuttering movement, as in Chungking Express. This is how strong it is;
    /// it is switched on from the camera screen
    private var stepPick: some View {
        pillRow("Step print strength", ["Soft", "Hard"], selected: stepStrength - 1) { i in
            guard !recording else { return }
            stepStrength = i + 1
            if stepPrint > 0 { stepPrint = i + 1; cam.renderer?.step = i + 1 }
        }
    }
    /// (6 Dec, Pulkit: "a visual control in settings") the buttons' material, seen before it is chosen: three small
    /// pictures, each with a pill in that look over it, and how dark the glass is. Every pill in the app follows at once.
    private var glassPick: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                named("Buttons")
                Spacer()
                Text(["Glass", "Liquid", "Solid"][min(glassStyle, 2)]).font(.caption).foregroundStyle(R8.accent)
            }
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    let on = glassStyle == i
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { glassStyle = i }
                        Haptics.tick()
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                // (6 Dec, Pulkit: gradients are "not our style") a real picture from the camera behind each
                                // glass, so how much shows through can be seen; plain dark until the camera has made one
                                if let k = FilmPicker.kept.keys.sorted().first, let im = FilmPicker.kept[k] {
                                    Image(uiImage: im).resizable().scaledToFill()
                                } else { R8.backPillColour }
                                Text("easy").font(R8.body).kerning(R8.bodyKern).foregroundStyle(R8.text)
                                    .frame(width: 64, height: 32)
                                    .background { R8GlassBase(shape: Capsule(), style: i, dark: glassDark) }
                            }
                            .frame(height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(on ? R8.accent : Color.white.opacity(0.08), lineWidth: on ? 1.5 : 1))
                            Text(["Glass", "Liquid", "Solid"][i]).font(.caption).foregroundStyle(on ? R8.accent : R8.text.opacity(0.6))
                        }
                    }
                    .buttonStyle(GlassPress())
                    .accessibilityLabel(["Glass", "Liquid", "Solid"][i])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    named("Darkness")
                    Spacer()
                    Text("\(Int((glassDark * 100).rounded()))").font(.footnote.monospaced())
                        .contentTransition(.numericText(value: glassDark)).animation(.snappy(duration: 0.2), value: glassDark)
                        .foregroundStyle(R8.accent)
                }
                RulerSlider(value: Binding(get: { Float(glassDark) }, set: { glassDark = Double($0) }), lo: 0,
                            reset: { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { glassDark = 0.3 }; Haptics.tick() })
                    .frame(height: 22)
                    .accessibilityElement().accessibilityLabel("Darkness").accessibilityValue("\(Int((glassDark * 100).rounded()))")
            }
        }
        .padding(.vertical, 14)
    }

    /// Wear: what the camera and the film's handling add
    private var wearSwitches: some View {
        VStack(spacing: 0) {
            switchRow("Film frame", $look.lab.border)        // (4 Dec) a soft black frame round the picture, as on scanned film
            divider
            switchRow("Light leak when a clip starts", $look.leak)
            divider
            switchRow("Camera whirr", $whirr)
            divider
            glassPick
        }
        .tint(R8.accent).padding(.top, 8)
    }

    private var divider: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }

    /// (14 Dec 23:08, Pulkit: "the toggles can be inline system wide", picked B) one row, the name on the left and the
    /// control on the right, as in Apple's Settings: an Off / On choice is the app's on/off switch (it slides and snaps, and
    /// matches every other on/off row); two to four choices are the glass pill, sized to its words. A row whose name and
    /// choices cannot share one line keeps the name above and the choices under it (14 Dec: names were cut to "Motion…").
    static let inlineRoom: CGFloat = 276        // the width inside a group's box on a 393-wide phone
    private func pillRow(_ name: String, _ items: [String], icons: [String]? = nil, selected: Int, pick: @escaping (Int) -> Void) -> some View {
        let onOff = items.count == 2 && Set(items) == ["Off", "On"]
        let pillW: CGFloat = items.reduce(8) { $0 + CGFloat($1.count) * 8.5 + 36 }
        let nameW: CGFloat = CGFloat(name.count) * 9 + 16
        let fits = icons == nil && items.count <= 4 && nameW + pillW <= Self.inlineRoom
        return Group {
            if onOff {
                HStack(spacing: 8) {
                    named(name)
                    Spacer(minLength: 8)
                    Toggle(name, isOn: Binding(get: { items[min(max(selected, 0), 1)] == "On" },
                                               set: { v in if let i = items.firstIndex(of: v ? "On" : "Off"), i != selected { pick(i) } }))
                        .labelsHidden().tint(R8.accent).fixedSize()
                        .opacity(recording ? 0.5 : 1)
                }
                .frame(height: 60)
            } else if fits {
                HStack(spacing: 8) {
                    named(name)
                    Spacer(minLength: 8)
                    GlassChoices(items: items, icons: icons, selected: selected, pick: pick)
                        .frame(width: pillW)
                        .opacity(recording ? 0.5 : 1)
                }
                .frame(height: 60)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    named(name)
                    GlassChoices(items: items, icons: icons, selected: selected, pick: pick)
                        .opacity(recording ? 0.5 : 1)
                }
                .padding(.top, 14).padding(.bottom, 6)
            }
        }
    }

    private func tick() { Haptics.tick() }
}

/// The ruler slider (3 Dec, mockup v2): fine tick marks like a lens ring, lit orange from zero to the value,
/// a taller mark at zero for settings that go both ways, and a thin cream marker. Drag anywhere along it.
struct RulerSlider: View {
    @Binding var value: Float
    let lo: Float
    var paint: [[Double]]? = nil        // (10 Dec) the ruler's own colours, left to right
    var glow = false                    // (10 Dec) the knob lights up as the value nears the top
    /// two taps anywhere on the row: back to where it starts
    var reset: (() -> Void)? = nil

    var body: some View {
        GeometryReader { g in
            // (14 Dec, Pulkit: "fix the clipping of the slider at the edge") 11 at each end was less than the knob's warm halo
            // at 100 (13 wide plus its blur): 20 now, which holds the knob, its rim and the halo whole
            let w = g.size.width - 40, x0: CGFloat = 20        // room at each end for the round knob
            let heat = glow ? CGFloat(max(0, min(1, (value - 0.5) / 0.5))) : 0
            RulerDrawing(value: CGFloat(value), lo: lo, paint: paint, heat: heat)
                // (10 Dec, Pulkit: "glow slider clips") the halo was wider than the room beside the knob at 100 and was cut
                // by the card's edge. It is small now (it ends inside the margin) and the knob itself turns warm.
                .background {
                    if glow {
                        Circle().fill(Color(red: 1, green: 0.35, blue: 0.16))
                            .frame(width: 24, height: 24).blur(radius: 3)
                            .opacity(Double(heat))
                            .position(x: x0 + CGFloat((value - lo) / (1 - lo)) * w, y: g.size.height / 2)
                            .allowsHitTesting(false)
                            .animation(.easeOut(duration: 0.15), value: heat)
                    }
                }
                // (4 Dec, Pulkit: "i keep dragging, nothing happens") the finger had to land on the ruler itself, a strip
                // 22 points tall; a touch a little above it, on the name, did nothing. Now the whole row takes the drag.
                .overlay(SidewaysDrag(doubleTap: reset) { x in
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
                }.padding(.top, -30).padding(.bottom, -8))
        }
    }
}

/// The ruler itself, drawn for a value that can glide (so "put back" sweeps the marker home instead of jumping).
private struct RulerDrawing: View, Animatable {
    var value: CGFloat
    let lo: Float
    var paint: [[Double]]? = nil
    var heat: CGFloat = 0               // (10 Dec) 0...1: how far the Glow knob has warmed
    var animatableData: CGFloat { get { value } set { value = newValue } }
    /// the painted ruler's colour at a place along it, 0 (left) to 1 (right)
    private func tint(_ u: Double) -> Color? {
        guard let p = paint, p.count >= 2 else { return nil }
        let f = max(0, min(1, u)) * Double(p.count - 1), i = min(p.count - 2, Int(f)), k = f - Double(i)
        let a = p[i], b = p[i + 1]
        guard a.count == 3, b.count == 3 else { return nil }
        return Color(red: a[0] + (b[0] - a[0]) * k, green: a[1] + (b[1] - a[1]) * k, blue: a[2] + (b[2] - a[2]) * k)
    }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width - 40, x0: CGFloat = 20, v = Float(value)     // (14 Dec) the same 20 at each end as the drag
            let n = 100                                               // (4 Dec) the same fine ticks on every slider, one way or two
            let a = min(v, max(lo, 0)), b = max(v, max(lo, 0))
            for i in 0...n {
                let t = lo + Float(i) / Float(n) * (1 - lo)
                let x = x0 + CGFloat(Float(i) / Float(n)) * w
                let lit = t >= a - 0.001 && t <= b + 0.001 && abs(v) > 0.005
                let tall = i % 10 == 0
                let h: CGFloat = tall ? 10 : 6
                // (10 Dec) a painted ruler shows its colours along its whole length, quietly; the part you have set is bright
                let ink: Color = tint(Double(i) / Double(n)).map { $0.opacity(lit ? (tall ? 1 : 0.85) : (tall ? 0.5 : 0.3)) }
                    ?? (lit ? R8.accent.opacity(tall ? 1 : 0.7) : Color.white.opacity(tall ? 0.3 : 0.12))
                ctx.fill(Path(CGRect(x: x - 0.5, y: (size.height - h) / 2, width: 1, height: h)),
                         with: .color(ink))      // (4 Dec) the small ticks step back, the tens stay
            }
            if lo < 0 {
                let xz = x0 + CGFloat((0 - lo) / (1 - lo)) * w
                ctx.fill(Path(roundedRect: CGRect(x: xz - 1, y: (size.height - 16) / 2, width: 2, height: 16), cornerRadius: 1), with: .color(Color.white.opacity(0.4)))
            }
            let xv = x0 + CGFloat((v - lo) / (1 - lo)) * w
            // (4 Dec, Pulkit) a round knob in place of the thin marker: plainly something to take hold of
            let r = min(10, size.height / 2), cy = size.height / 2
            ctx.fill(Path(ellipseIn: CGRect(x: xv - r - 1.5, y: cy - r - 1.5, width: 2 * r + 3, height: 2 * r + 3)), with: .color(.black))   // a dark rim, so the ticks stop short of it
            let k = Double(heat)
            let knob = k > 0 ? Color(red: 0.965 + (1 - 0.965) * k, green: 0.925 - 0.345 * k, blue: 0.847 - 0.547 * k) : R8.text
            ctx.fill(Path(ellipseIn: CGRect(x: xv - r, y: cy - r, width: 2 * r, height: 2 * r)), with: .color(knob))
        }
    }
}


/// (4 Dec) A drag that only starts when the finger moves sideways. Up-or-down never starts it, so the list underneath
/// scrolls as if the slider were not there (SwiftUI's own drag, even "simultaneous", made the list stick).
struct SidewaysDrag: UIViewRepresentable {
    var doubleTap: (() -> Void)? = nil
    var changed: (CGFloat) -> Void
    func makeCoordinator() -> C { C(self) }
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.backgroundColor = .clear
        let p = UIPanGestureRecognizer(target: context.coordinator, action: #selector(C.pan(_:)))
        p.delegate = context.coordinator
        v.addGestureRecognizer(p)
        let t = UITapGestureRecognizer(target: context.coordinator, action: #selector(C.tapped(_:)))
        t.numberOfTapsRequired = 2
        v.addGestureRecognizer(t)
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.p = self }
    final class C: NSObject, UIGestureRecognizerDelegate {
        var p: SidewaysDrag
        init(_ p: SidewaysDrag) { self.p = p }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            if g.state == .began || g.state == .changed { p.changed(g.location(in: g.view).x) }
        }
        @objc func tapped(_ g: UITapGestureRecognizer) { p.doubleTap?() }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            // (4 Dec) a drag that starts a little on the slant still counts: before, anything not mostly sideways in its
            // first instant was refused for the whole touch, and the slider sat still however far the finger went
            return abs(v.x) > abs(v.y) * 0.6
        }
    }
}


/// The film's name, its words and the real film it is based on, on the foot of the picture (4 Dec, Pulkit's pick:
/// "the clear version"). The buttons live in a row under the picture, each saying what it does.
struct FilmHeader: View {
    let film: Film
    /// (10 Dec, Pulkit picked "Super 8 + Pro 160Ns" on the picture) the camera's name goes before the film's
    var camera: String? = nil
    var roomRight: CGFloat = 224        // the buttons at the picture's foot: undo/redo (93) and done (44), plus reset (44) when shown
    /// (11 Dec, Pulkit: "imported lut shows different stock on screen") with his own LUT on, the film under it is a plain
    /// one, so the LUT's own name is shown, not the film picked before
    var lut: String? = nil

    /// "Everyday snaps, fresh greens. In the spirit of Fujicolor C200" -> ("Everyday snaps, fresh greens.", "Fujicolor C200")
    static func split(_ about: String) -> (words: String, stock: String?) {
        guard let r = about.range(of: ". In the spirit of ") else { return (about, nil) }
        return (String(about[..<r.lowerBound]) + ".", String(about[r.upperBound...]))
    }

    var body: some View {
        let (words0, stock0) = Self.split(film.about)
        let words = lut == nil ? words0 : "Your LUT", stock = lut == nil ? stock0 : nil
        let name = lut ?? (film.name.prefix(1).uppercased() + film.name.dropFirst())
        VStack(alignment: .leading, spacing: 3) {
            // (10 Dec) the name was written "Pro 160Ns" here and "Pro 160NS" on the sheet: the film's own capitals stay now
            Text((camera.map { $0 + " + " } ?? "") + name)
                .font(.title2.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                // (14 Dec 21:47, Pulkit ":/" at "16mm + / Vision3 500T" broken over two lines) the name takes the picture's whole
                // width: it sits above the buttons. Only the line(s) beside the buttons keep clear of them
                .padding(.trailing, 18 - roomRight)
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
        .padding(.leading, 18).padding(.trailing, roomRight).padding(.bottom, 16)   // room on the right for reset and done
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// (4 Dec, Pulkit) Reset and Done side by side at the foot of the picture, on the right
struct FinderActions: View {
    @Binding var look: Look
    /// what Reset goes back to: the camera as it comes (nil: every effect to zero)
    var fresh: (() -> Look)? = nil
    var onReset: () -> Void = {}       // (10 Dec, Pulkit: "pressing reset should have a toast of confirmation")
    var onDone: () -> Void
    var showReset = true                // (10 Dec) false where Reset stands by the presets instead
    var canUndo = false
    var onUndo: (() -> Void)? = nil
    var canRedo = false
    var onRedo: (() -> Void)? = nil
    @State private var ask = false      // (10 Dec, Pulkit: "reset should have a pop of yes or no, no accidental damage")

    var body: some View {
        HStack(spacing: 10) {
            if showReset {
            Button { ask = true } label: {
                Image(systemName: "arrow.counterclockwise").foregroundStyle(R8.text)
                    .modifier(RoundAction(fill: RoundAction.grey, glyph: 16))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Reset every effect")
            .alert("Reset all settings?", isPresented: $ask) {
                Button("Reset", role: .destructive) {
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = fresh?() ?? look.resetEffects() }; Haptics.reset(); onReset()
                }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The sliders go back to how this camera starts.") }
            }
            // (14 Dec 21:28, Pulkit picked B) Undo and Redo beside the tick, in the same glass capsule they had in the card.
            // (21:40, Pulkit: "consistent in size with the tick button") 44 tall, icons at the round buttons' size
            if let onUndo {
                HStack(spacing: 0) {
                    Button { onUndo() } label: {
                        Image(systemName: "arrow.uturn.backward").font(R8.iconFont)
                            .foregroundStyle(canUndo ? R8.accent : R8.text.opacity(0.3))
                            .frame(width: R8.round, height: R8.round).contentShape(Rectangle())
                    }
                    .buttonStyle(GlassPress()).disabled(!canUndo)
                    .accessibilityLabel("Undo the last change")
                    if let onRedo {
                        Rectangle().fill(R8.text.opacity(0.18)).frame(width: 1, height: 22)
                        Button { onRedo() } label: {
                            Image(systemName: "arrow.uturn.forward").font(R8.iconFont)
                                .foregroundStyle(canRedo ? R8.accent : R8.text.opacity(0.3))
                                .frame(width: R8.round, height: R8.round).contentShape(Rectangle())
                        }
                        .buttonStyle(GlassPress()).disabled(!canRedo)
                        .accessibilityLabel("Redo the change you undid")
                    }
                }
                .padding(.horizontal, 2).containerGlass(Capsule())
            }
            Button(action: onDone) {
                Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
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
            Image(systemName: starred ? "star.fill" : "star")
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
    @AppStorage("gotFilms") private var got = ""
    @State private var fetching: Set<String> = []       // (5 Dec, Pulkit: "once i tap get i get no visual response") being fetched now
    @State private var fetched: Set<String> = []        // just arrived: shows a tick for a moment before it moves up to "In your app"
    /// (5 Dec, Pulkit: "let's not delete them... make the filters downloadable") Fourteen films that each look different
    /// come with the app. The rest are under "More films" with a Get button. For now they are still inside the app, so
    /// Get is instant; later it will fetch them from the cloud. Which fourteen: measured on Pulkit's own recording, no two
    /// of them are more than about 75% alike.
    static let core: Set<String> = ["200T", "K64", "BW", "GOLD", "EKTAR", "VELVIA", "400H", "ROSEL", "CHAI", "LAGRA", "NOCTAR", "ESPRESSO", "CINDRA"]
    /// in the app: the fourteen, anything fetched with Get, and anything already in a film row (so nothing in use disappears)
    /// (8 Dec, Pulkit: "unlocking the filters is painful") every film is in the app from the start; nothing to Get
    static func owned(got: String, favs: String) -> Set<String> { Set(Films.all.map { $0.id }) }
    /// the last pictures, so the wall is full at once the next time it opens
    /// (5 Dec, Pulkit's screenshot: the tray's cards were empty) They are now also kept on the phone, so the tray has
    /// pictures from the first moment of every launch, not only after the wall had been opened in that sitting.
    static var kept: [String: UIImage] = {                // the film tray shows these too
        var d: [String: UIImage] = [:]
        for f in Films.all { if let im = UIImage(contentsOfFile: keptFile(f.id).path) { d[f.id] = im } }
        return d
    }()
    private static let keptDir: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("FilmThumbs3", isDirectory: true)       // "3": the film set was re-tuned on 5 Dec (audit 4), so the small pictures saved before that showed the old colours
        try? FileManager.default.removeItem(at: u.deletingLastPathComponent().appendingPathComponent("FilmThumbs2", isDirectory: true))   // the old ones are no use to anyone
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    private static func keptFile(_ id: String) -> URL { keptDir.appendingPathComponent(id + ".jpg") }
    static func keep(_ id: String, _ small: UIImage) {
        kept[id] = small
        let file = keptFile(id)
        DispatchQueue.global(qos: .utility).async { if let d = small.jpegData(compressionQuality: 0.8) { try? d.write(to: file) } }
    }

    static func group(_ f: Film) -> Int {
        switch f.family {
        case "latte": return 2
        case "bw": return 3
        case "odd": return 4
        // (5 Dec, Pulkit: brand names "out completely") the films modelled on real ones are listed here by our own ids: their
        // descriptions no longer name the film they recall
        default: return Self.modelled.contains(f.id) ? 0 : 1
        }
    }
    static let modelled: Set<String> = ["BW", "NOIRA", "PEACH", "NEON", "SAGE", "ZEST", "P160", "P800", "C200", "VERITA", "PROVIA", "IWIDE", "C400D", "ETERNA", "LPURPLE"]
    /// real films first, then everyday, latte, black and white, odd
    static let films: [Film] = Films.all.enumerated().sorted { a, b in
        // (5 Dec) the grid's 13 first, in the grid's order; the rest after them, grouped as before
        let ra = Films.rank(a.element.id), rb = Films.rank(b.element.id)
        let ka = ra < 100 ? (-1, ra) : (group(a.element), a.offset), kb = rb < 100 ? (-1, rb) : (group(b.element), b.offset)
        return ka < kb
    }.map { $0.element }
    /// two heights only, in a steady pattern: tall beside short, then short beside tall
    static let tall: CGFloat = 230, short: CGFloat = 160
    static func height(row: Int, col: Int) -> CGFloat { (row + col) % 2 == 0 ? tall : short }
    private static let columns: [[(film: Film, h: CGFloat)]] = {
        var cols: [[(film: Film, h: CGFloat)]] = [[], []]
        for (k, f) in films.enumerated() { let c = k % 2; cols[c].append((f, height(row: cols[c].count, col: c))) }
        return cols
    }()

    // (5 Dec, Pulkit: "revamp the UI... if this is our cash cow, it should be well designed", then four rounds of drawings;
    // he chose the fourth) The screen is "Films", in two tabs so each has one job and room to breathe. Yours: the films in
    // the app as large cards, two across, a star to put one in the camera's row. Discover: the store, with one featured
    // pack and a roomy list of films to get. Under every film sit three small bars of its own colours (shadows, middle,
    // bright parts), taken from its picture, so films can be told apart at a glance. 20 at the sides, 14 to 16 corners.
    @State private var tab = 0
    @Namespace private var segNS
    @State private var swatches: [String: [Color]] = [:]
    @AppStorage("cam") private var camID = "16mm"
    private static let dim = R8.text.opacity(0.55)
    static let nightPack = ["NOCTAR", "NEON", "500T", "P800"]

    var body: some View {
        let mine = MoreSheet.favList(favs)
        let have = Self.owned(got: got, favs: favs)
        let inApp = Self.films.filter { have.contains($0.id) }, more = Self.films.filter { !have.contains($0.id) }
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Text("Films").font(.system(size: 28, weight: .semibold))
                Spacer()
                if tab == 0 { PickForMe().transition(.scale(scale: 0.6).combined(with: .opacity)) }
                Button { dismiss() } label: { Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02)).modifier(RoundAction(fill: R8.accent, glyph: 13)) }
                    .buttonStyle(GlassPress())
                    .accessibilityLabel("Done")
            }
            .padding(.horizontal, 20).padding(.top, 26)
            segmented.padding(.horizontal, 20).padding(.top, 20)
            ScrollView {
                Group {
                    if tab == 0 { yours(inApp, mine) } else { discover(more, have) }
                }
                .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 56)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .onAppear { for (id, im) in shots where swatches[id] == nil { swatches[id] = Self.swatch(im) } }
        .task { await shoot() }
        .onDisappear { cam.renderer?.film = current; cam.holdPicture(false) }           // whatever happens, the camera goes back to its film
    }

    /// Yours / Discover: the orange pill slides from one to the other
    private var segmented: some View {
        HStack(spacing: 0) {
            ForEach(0..<2, id: \.self) { i in
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { tab = i }
                    Haptics.tick()
                } label: {
                    Text(i == 0 ? "Yours" : "Discover").font(.subheadline.weight(tab == i ? .semibold : .regular))
                        .foregroundStyle(tab == i ? R8.accent : Self.dim)
                        .frame(maxWidth: .infinity).frame(height: 36)
                        .background { if tab == i { Capsule().fill(R8.selectedPillColour).matchedGeometryEffect(id: "seg", in: segNS) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == i ? .isSelected : [])
            }
        }
        .padding(4)
        .containerGlass(Capsule())
    }

    // MARK: Yours
    private func yours(_ inApp: [Film], _ mine: [String]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(inApp.count) films. Starred ones are in your \(Cameras.named(camID).name) row")
                .font(.footnote).foregroundStyle(Self.dim)
                .modifier(Shake(n: CGFloat(nudge)))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 24) {
                ForEach(inApp, id: \.id) { f in ownCard(f, on: mine.contains(f.id)) }
            }
        }
        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .opacity))
    }
    private func picture(_ f: Film) -> some View {
        Color(white: 0.1).overlay {
            if let im = shots[f.id] { Image(uiImage: im).resizable().scaledToFill().transition(.opacity) }
            else { Image(systemName: f.icon).font(.system(size: 22)).foregroundStyle(R8.text.opacity(0.25)) }
        }
    }
    private func mood(_ f: Film) -> String {
        var w = FilmHeader.split(f.about).words
        while w.hasSuffix(".") { w.removeLast() }
        return w
    }
    private func bars(_ id: String) -> some View {
        let c = swatches[id] ?? []
        return HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(c.indices.contains(i) ? c[i] : Color(white: 0.16)).frame(width: 16, height: 5)
            }
        }
        .animation(.easeOut(duration: 0.3), value: c.count)
        .accessibilityHidden(true)
    }
    private func ownCard(_ f: Film, on: Bool) -> some View {
        Button {
            var s = favs
            switch MoreSheet.toggle(f.id, in: &s) {
            case .full, .last: Haptics.edge(); withAnimation(.linear(duration: 0.35)) { nudge += 1 }
            default: withAnimation(.spring(response: 0.32, dampingFraction: 0.6)) { favs = s }; Haptics.tick()
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                picture(f).aspectRatio(0.8, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: on ? "star.fill" : "star").font(R8.iconSmall)
                            .foregroundStyle(on ? Color(red: 0.1, green: 0.06, blue: 0.02) : .white)
                            .contentTransition(.symbolEffect(.replace)).symbolEffect(.bounce, value: on)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(on ? R8.accent : Color.black.opacity(0.45)))
                            .overlay(Circle().strokeBorder(Color.white.opacity(on ? 0 : 0.28), lineWidth: 0.5))
                            .scaleEffect(on ? 1.06 : 1)
                            .padding(8)
                    }
                bars(f.id).padding(.top, 10)
                Text(f.name.capitalized).font(.subheadline.weight(.semibold)).padding(.top, 8)
                Text(mood(f)).font(.caption).foregroundStyle(Self.dim).lineLimit(1).padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(f.name)
        .accessibilityValue(on ? "In your row" : "Not in your row")
    }

    // MARK: Discover
    private func discover(_ more: [Film], _ have: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            packCard(have)
            if more.isEmpty {
                Text("You have every film. More are on the way.").font(.footnote).foregroundStyle(Self.dim).padding(.top, 28)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("More films, free").font(.footnote).foregroundStyle(Self.dim)
                    Spacer()
                    Button { fetch(more.map { $0.id }) } label: { Text("Get all").font(.footnote.weight(.semibold)).foregroundStyle(R8.accent).frame(height: 44) }
                        .buttonStyle(GlassPress())
                }
                .padding(.top, 20)
                ForEach(more, id: \.id) { f in
                    Button { fetch([f.id]) } label: {
                        HStack(spacing: 14) {
                            picture(f).frame(width: 48, height: 60).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(f.name.capitalized).font(.subheadline.weight(.semibold))
                                Text(mood(f)).font(.caption).foregroundStyle(Self.dim).lineLimit(1)
                                bars(f.id).padding(.top, 3)
                            }
                            Spacer(minLength: 8)
                            getPill(busy: fetching.contains(f.id), ok: fetched.contains(f.id))
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(GlassPress())
                    .accessibilityLabel("Get \(f.name)")
                }
            }
        }
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
    }
    /// The featured pack: four films for the dark, shown as one strip of their four pictures. Get brings in the ones not yet in the app.
    private func packCard(_ have: Set<String>) -> some View {
        let films = Self.nightPack.compactMap { id in Films.all.first { $0.id == id } }
        let missing = films.map { $0.id }.filter { !have.contains($0) }
        let busy = missing.contains { fetching.contains($0) }, ok = missing.isEmpty || missing.allSatisfy { fetched.contains($0) }
        return VStack(spacing: 0) {
            HStack(spacing: 0) { ForEach(films, id: \.id) { f in picture(f).frame(maxWidth: .infinity).frame(height: 132).clipped() } }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Night pack").font(.subheadline.weight(.semibold))
                    Text("\(films.count) films for city lights").font(.caption).foregroundStyle(Self.dim)
                }
                Spacer(minLength: 8)
                Button { fetch(missing) } label: { getPill(busy: busy, ok: ok, solid: true) }
                    .buttonStyle(GlassPress())
                    .disabled(missing.isEmpty)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
        .background(Color(white: 0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    /// Get, Getting (with a spinner), then an orange Added with a tick
    private func getPill(busy: Bool, ok: Bool, solid: Bool = false) -> some View {
        HStack(spacing: 5) {
            if busy { ProgressView().controlSize(.mini).tint(solid ? .black : R8.text) }
            else if ok { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
            Text(busy ? "Getting" : ok ? "Added" : "Get").font(.footnote.weight(.semibold)).contentTransition(.opacity)
        }
        .foregroundStyle(ok ? Color(red: 0.1, green: 0.06, blue: 0.02) : solid ? Color(white: 0.08) : R8.text)
        .padding(.horizontal, 16).frame(height: 32)
        .background(Capsule().fill(ok ? R8.accent : solid ? R8.text : Color.clear))
        .overlay(Capsule().strokeBorder(R8.text.opacity(ok || solid ? 0 : 0.28), lineWidth: 0.5))
        .scaleEffect(ok ? 1.06 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: ok)
        .animation(.easeOut(duration: 0.15), value: busy)
    }

    /// Get, with something to see: the button turns to "Getting" with a spinner, then to an orange "Added" with a tick
    /// and a tap in the hand, and then the film leaves the list and arrives in Yours. (The films are still inside
    /// the app, so the wait is for show; when they come from the cloud, the same steps will be real.)
    private func fetch(_ ids: [String]) {
        let ids = ids.filter { !fetching.contains($0) && !fetched.contains($0) }
        guard !ids.isEmpty else { return }
        Haptics.tick()
        for (k, id) in ids.enumerated() {
            let wait = Double(k) * 0.07
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { fetching.insert(id) }
            DispatchQueue.main.asyncAfter(deadline: .now() + wait + 0.6) { fetching.remove(id); fetched.insert(id); Haptics.tick() }
        }
        let end = Double(ids.count - 1) * 0.07 + 0.6 + 0.55
        DispatchQueue.main.asyncAfter(deadline: .now() + end) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                got = (MoreSheet.favList(got) + ids).joined(separator: ",")
                fetched.subtract(ids)
            }
            Haptics.compare()
        }
    }

    /// Three colours that sum up a film's picture: its dark parts, its middle and its bright parts.
    static func swatch(_ im: UIImage) -> [Color] {
        guard let cg = im.cgImage else { return [] }
        let w = 12, h = 16
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [] }
        var all: [[Double]] = []
        for i in 0..<(w * h) {
            let r = Double(px[i * 4]) / 255, g = Double(px[i * 4 + 1]) / 255, b = Double(px[i * 4 + 2]) / 255
            all.append([0.299 * r + 0.587 * g + 0.114 * b, r, g, b])
        }
        all.sort { $0[0] < $1[0] }
        let n = all.count
        func mean(_ lo: Int, _ hi: Int) -> Color {
            let part = all[lo..<max(lo + 1, hi)], k = Double(part.count)
            return Color(red: part.reduce(0) { $0 + $1[1] } / k, green: part.reduce(0) { $0 + $1[2] } / k, blue: part.reduce(0) { $0 + $1[3] } / k)
        }
        return [mean(n / 12, n / 3), mean(n * 5 / 12, n * 7 / 12), mean(n * 2 / 3, n * 11 / 12)]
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
                withAnimation(.easeOut(duration: 0.2)) { shots[f.id] = small; swatches[f.id] = Self.swatch(small) }
                Self.keep(f.id, small)
            }
        }
        r.film = current
    }
}

/// a small sideways shake, for "no, it is full"
struct Shake: GeometryEffect {
    var n: CGFloat
    var animatableData: CGFloat { get { n } set { n = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(n * .pi * 4), y: 0))
    }
}

struct RoundAction: ViewModifier {
    /// a solid grey disc: the see-through dark one melted into dark pictures and looked smaller than the orange one
    static let grey = Color(white: 0.22)
    let fill: Color
    /// the glyph's box: the tick is a heavier shape than the arrow or the star, so it gets a smaller box to look the same size
    var glyph: CGFloat = 16
    /// (4 Dec) on a black screen the button is the same dark pill as the camera's buttons (6% grey, a thin light edge);
    /// on a picture it stays the solid grey disc, which does not melt into dark pictures
    var onBlack = false
    func body(content: Content) -> some View {
        // (5 Dec, Pulkit: "same width and height universally... pills and icon consistency") every round button is the same
        // 44 circle with its icon at one type size (R8.iconFont). Before, each icon was stretched to fit a box of its own
        // size, so a chevron, a plus and a ticked circle all came out different. `glyph` is no longer used.
        content.font(R8.iconFont)
            .frame(width: R8.round, height: R8.round)
            .contentShape(Circle())
            .background {
                // (4 Dec) on black: exactly the camera screen's own button material, not a look-alike with a drawn outline
                if onBlack || fill == RoundAction.grey { Color.clear.barGlass(Circle()) }       // one glass, on black and on the picture
                // (4 Dec, Pulkit) on the picture: Liquid Glass. Grey buttons are clear glass; the orange tick is glass tinted orange.
                else if R8.realGlass { Color.clear.glass(Circle(), tint: fill.opacity(0.9)) }
                else { Circle().fill(fill) }
            }
    }
}


private struct ActionPill: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.subheadline.weight(.medium)).labelStyle(.titleAndIcon)
            .padding(.horizontal, 16).frame(height: R8.round)
            .background(Capsule().fill(Color.white.opacity(0.1)))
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
                            .frame(maxWidth: .infinity).frame(height: R8.round).background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                    Button(action: confirm) {
                        Text(action).font(.body.weight(.semibold)).foregroundStyle(Color(red: 0.1, green: 0.02, blue: 0.01))
                            .frame(maxWidth: .infinity).frame(height: R8.round).background(Capsule().fill(Color(red: 1, green: 0.42, blue: 0.38)))
                    }
                }
                .buttonStyle(GlassPress())
                .padding(.top, 18)
            }
            .foregroundStyle(R8.text)
            .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 18)
            .barGlass(RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous))            // floating: the floating glass
            .padding(.horizontal, 12).padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}


/// (4 Dec, from Apple's Liquid Glass guide) A row of choices: Apple's own control, which turns to glass under the finger.
/// The chosen word is orange. No glass of our own here: glass is kept for the things that float.
struct GlassChoices: View {
    let items: [String]
    var icons: [String]? = nil          // (4 Dec, Pulkit) pictures in place of words, e.g. white balance
    let selected: Int
    var height: CGFloat = R8.round   // (14 Dec 22:17, Pulkit: "the switches have to be as per our guidelines") every key 44 (his 30 Nov rule), as the presets pill, Undo/Redo and the tick
    var pick: (Int) -> Void
    @Namespace private var lensNS                 // (14 Dec 22:24) one lens that glides between the choices
    @State private var hover: Int? = nil          // where a sliding finger has the lens now
    // (10 Dec, Pulkit: "don't like the treatment of print sliders - weak points wherever this slider has come... can we
    // harmonise them?") every row of choices in the app is this one control now, made as the Presets pill: the app's glass
    // capsule, and the glass lens with orange words on the one chosen. It was Apple's grey segmented control.
    // ("don't you think it looks cramped?") up to four choices share the width; more than four keep their own width with
    // air round each word, and the row slides sideways, the chosen one brought into view.
    private func cell(_ i: Int, wide: Bool) -> some View {
        let on = (hover ?? selected) == i
        return Button { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { pick(i) }; Haptics.tick() } label: {
            Group {
                if let icons, i < icons.count { Image(systemName: icons[i]).accessibilityLabel(items[i]) } else { Text(items[i]) }
            }
            .font(.subheadline.weight(on ? .semibold : .regular))
            .foregroundStyle(on ? R8.accent : R8.text.opacity(0.7))
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity).frame(height: height - 8)   // the lit lens 36 tall in a 44 pill, exactly as A/B/C
            .background { if on { LensOnly().matchedGeometryEffect(id: "lens", in: lensNS) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    var body: some View {
        // (14 Dec 22:19, Pulkit: "they aren't magnetic") every row of choices snaps, as the 6 Dec rule made the photo / video switch do.
        // (14 Dec 22:24, Pulkit's screenshot "toggles aren't right": the strip left two or three names crowded at the left)
        // up to four choices share the width equally again, now magnetic: one lens slides under the finger, snaps to each
        // choice with a tick, and the one under the finger on letting go is picked. Five or more stay the sliding strip.
        Group {
            if items.count > 4 {
                // (10 Dec, Pulkit, of a plain sliding row: "not our standard... not how we have made our sliders... not as per
                // our liquid glass guidelines") a long row is the app's own strip, the one the films, cameras and looks use:
                // the names slide under one glass lens and settle on the nearest, with a tick as each passes
                FilmScrubber(names: items, icons: icons ?? [], index: Binding(get: { selected }, set: { i in if i != selected { pick(i) } }),
                             iconsOnly: icons != nil, label: "Choice")
                    .padding(.horizontal, 4)
            } else {
                GeometryReader { g in
                    let w = (g.size.width - 8) / CGFloat(max(items.count, 1))
                    HStack(spacing: 0) { ForEach(items.indices, id: \.self) { i in cell(i, wide: true).frame(width: w) } }
                        .padding(.horizontal, 4)
                        .frame(height: g.size.height)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 4)
                            .onChanged { v in
                                let i = min(max(Int((v.location.x - 4) / max(w, 1)), 0), items.count - 1)
                                if hover != i { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { hover = i }; Haptics.tick() }
                            }
                            .onEnded { _ in
                                if let i = hover, i != selected { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { pick(i) } }
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { hover = nil }
                            })
                }
            }
        }
        .frame(height: R8.round)
        .containerGlass(Capsule())
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selected)
    }
}

extension View {
}

/// (8 Dec, as Claude's app) iOS 26's soft scroll edge at the top, under a thin clear bar; older phones keep the plain fade
/// (12 Dec, Pulkit: "the top fade while scrolling is so good in Claude app, I want something similar in our app") a
/// screen's top row (back, title, buttons) floats over its list, and what scrolls under it fades and blurs softly, as in
/// Claude's app: Apple's own soft scroll edge (iOS 26). Before iOS 26: the row sits above the list, as before.
struct SoftHeader<H: View>: ViewModifier {
    let header: H
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .safeAreaBar(edge: .top) { header }
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            VStack(spacing: 0) { header; content }
        }
    }
}
extension View {
    func softHeader<H: View>(@ViewBuilder _ header: () -> H) -> some View { modifier(SoftHeader(header: header())) }
}

struct AppleSoftEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .safeAreaBar(edge: .top) { Color.clear.frame(height: 10) }
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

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
    var onLiveTest: (() -> Void)? = nil        // (16 Dec) every film on what the camera sees, measured and printed in Xcode
    var onCompareTest: (() -> Void)? = nil     // (16 Dec) yesterday's colour handling vs today's, every film, printed in Xcode
    var onColourCheck: (() -> Void)? = nil
    var onLookPhotos: (([UIImage]) -> Void)? = nil
    /// (10 Dec, Pulkit: "both can be ways to add luts") your own LUTs: add one here too, and delete the ones you have
    var luts: [UserLut] = []
    var onAddLut: (() -> Void)? = nil
    var onDeleteLut: ((String) -> Void)? = nil
    @State private var lutToDelete: UserLut?
    @Environment(\.dismiss) private var dismiss
    @State private var lookPicks: [PhotosPickerItem] = []
    @AppStorage("showNumbersV2") private var showNumbers = false
    @AppStorage("autoPhotos") private var autoPhotos = false
    @AppStorage("gridOn") private var gridOn = false
    @AppStorage("levelOn") private var levelOn = false
    @AppStorage("gridKind") private var gridKind = 0
    @AppStorage("zebraOn") private var zebraOn = false
    @AppStorage("hdrPicture") private var hdrPicture = false
    @AppStorage("trueFilmColour") private var trueFilmColour = true     // (12 Dec) every film held to its own light
    @AppStorage("labNeutral") private var labNeutral = false   // (16 Dec, Pulkit: "yes") grey to grey is a choice, off by default
    @AppStorage("labScan") private var labScan = true     // (12 Dec, Pulkit: "yes") the lab sets the colour once per photo or clip
    @AppStorage("stressTest") private var stressTest = false
    @AppStorage("realismCheck") private var realismCheck = false
    @AppStorage("devSession") private var devSession = false
    @AppStorage("testChart") private var testChart = false     // (10 Dec) the shutter opens the test chart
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
        let _ = ScreenMeter.sheet += 1                      // (12 Dec) lag measure
        VStack(spacing: 0) {
            // (10 Dec, Pulkit: "settings should follow similar syntax as the gallery section") the Gallery's own top: back at
            // the left, the big title under it. A switch takes effect at once, so there is nothing to confirm with a tick.
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Settings").font(.largeTitle.weight(.bold))
                        Text("How Reel 8 behaves").font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                    }
                    .padding(.leading, 2).padding(.top, 10).padding(.bottom, 0)
                    if let onAddLut {
                        group("Your own looks") {
                            Button { Haptics.tick(); onAddLut() } label: {
                                HStack(spacing: 8) {
                                    words("Add a LUT", "Bring in a .cube file from Files. It joins your films")
                                    Spacer()
                                    Image(systemName: "plus").font(R8.iconRow).foregroundStyle(R8.accent)
                                }
                                .padding(.vertical, 12).frame(minHeight: Self.rowH).contentShape(Rectangle())
                            }
                            .buttonStyle(GlassPress()).disabled(recording)
                            ForEach(luts) { l in
                                line
                                HStack(spacing: 8) {
                                    words(l.name, "Your LUT. Find it at the end of the film row")
                                    Spacer()
                                    Button("Delete") { lutToDelete = l }
                                        .font(.subheadline).foregroundStyle(R8.text.opacity(0.6))
                                }
                                .padding(.vertical, 12).frame(minHeight: Self.rowH)
                            }
                        }
                        .alert("Delete this LUT?", isPresented: Binding(get: { lutToDelete != nil }, set: { if !$0 { lutToDelete = nil } })) {
                            Button("Delete", role: .destructive) { if let l = lutToDelete { onDeleteLut?(l.id) }; lutToDelete = nil }
                            Button("Cancel", role: .cancel) { lutToDelete = nil }
                        } message: { Text(lutToDelete?.name ?? "") }
                    }
                    group("Where your shots go") {
                        row("Save to Photos", "Each shot also goes to your Photos app", $autoPhotos)
                        if qolOn { line; row("Reel 8 album", "Collects your Reel 8 shots in one album", $albumOn) }
                        line
                        row("Location", "Saves where you took each photo, so it shows on the map in Photos", $placeOn)
                            .onChange(of: placeOn) { _, on in if on { Place.shared.start() } else { Place.shared.stop() } }
                        line
                        row("Date stamp", "Prints the date in the corner, like old photos", $dateStamp)
                    }
                    group("Help while you shoot") {
                        row("Grid", "Lines on the screen to help you line things up", $gridOn)
                        if gridOn { gridKinds }
                        line
                        row("Level", "A line that tells you when the phone is straight", $levelOn)
                        line
                        row("Too-bright warning", "Blinks on parts so bright they will turn plain white", $zebraOn)
                        if qolOn {
                            line
                            // (10 Dec, Pulkit agreed the mockup) on its own line, so its words are not squeezed
                            VStack(alignment: .leading, spacing: 12) {
                                words("Roll counter", "A countdown, like a real roll of film running out")
                                GlassChoices(items: ["Off", "3:20", "10:00"], selected: rollLen == 200 ? 1 : rollLen == 600 ? 2 : 0) { i in
                                    rollLen = [0, 200, 600][i]; rollUsed = 0
                                }
                                .frame(width: 216)
                            }
                            .padding(.vertical, 14)
                        }
                    }
                    group("Sound and feel") {
                        row("Record sound", "Turn off and your clips are silent", $recordSound)
                        line
                        row("Shutter tap", "A small buzz you feel when you shoot", $shutterBuzz)
                    }
                    group("Selfies") {
                        row("Mirror selfies", "Keeps selfies the way you see them on the screen", $mirrorFront)
                        if qolOn { line; row("Screen flash", "Lights up the screen to brighten your face in the dark", $screenFlash) }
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
                        // (12 Dec, Pulkit: "yes") the camera holds the light the film is made for, as real film does: overcast
                        // comes out cool, tubes green, street lamps orange; off: the phone corrects every light to white
                        row("True film colour", "Lights keep their real colour, as on film: tubes green, lamps orange", $trueFilmColour)
                        line
                        // (12 Dec, Pulkit: "yes") as a real lab scans each frame once: set when the photo is taken, or when a
                        // clip starts and kept for the whole clip. Never while framing. Off: the raw negative's colour.
                        row("Lab scan", "The lab sets each photo's colour once, as real labs do. Off: raw negative colour", $labScan)
                        row("Neutral lab", "The lab turns greys to plain grey in daylight. Off: each film keeps its own colour", $labNeutral)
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
                        if let onLiveTest { tool("Live colour test", "Hold still on the sky or a grey wall, about 1.5 minutes", "scope") { onLiveTest() }; line }
                        if let onCompareTest { tool("Yesterday vs today", "Hold still on any scene, about 3 minutes", "arrow.left.arrow.right") { onCompareTest() }; line }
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
                        line
                        row("Test chart", "The next shutter press opens a test chart in place of the camera", $testChart).disabled(recording)
                    }
                    // the credit must stay in sight (CC BY-SA); it is also at the foot of the Lab
                    Color.clear.frame(height: 16)       // (10 Dec) no heading here either; the credits themselves stay
                    Text("Film colours and prints use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0). Instax Wide, CineStill 400D, Eterna 500 and LomoChrome Purple use tables made from Fotufilm's film profiles (fotufilm.com, © MUAStudio Inc., CC BY-SA 4.0; changed: stored as colour tables). The VHS camera follows ntsc-rs by valadaptive (MIT). Some looks use colour grades from t3mujinpack by João Almeida (MIT).")
                        .font(.caption).foregroundStyle(R8.text.opacity(0.55))
                        .padding(.horizontal, 20).padding(.bottom, 36)
                }
                .padding(.horizontal, 14)
            }
            .softHeader {   // (12 Dec, Pulkit: "the top fade while scrolling is so good in Claude app") the top floats over the list, which fades and blurs under it
            HStack {
                Button { Haptics.tick(); dismiss() } label: {
                    Image(systemName: "chevron.left").foregroundStyle(R8.text).modifier(RoundAction(fill: RoundAction.grey, glyph: 16, onBlack: true))
                }
                .buttonStyle(GlassPress()).accessibilityLabel("Back to the camera")
                Spacer()
            }
            .padding(.horizontal, R8.side).padding(.top, 16).padding(.bottom, 2)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private static let rowH: CGFloat = 72       // (10 Dec, Pulkit: "no breathing space in the cards") taller rows, air in the cards, bolder headings
    private var line: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
    private func words(_ name: String, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.callout.weight(.medium))
            Text(hint).font(.footnote).foregroundStyle(R8.text.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func row(_ name: String, _ hint: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            words(name, hint)
            Spacer(minLength: 8)
            Toggle(name, isOn: on).labelsHidden().tint(R8.accent).fixedSize()
        }
        .padding(.vertical, 12).frame(minHeight: Self.rowH)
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
            .padding(.vertical, 12).frame(minHeight: Self.rowH).contentShape(Rectangle())
        }
        .buttonStyle(GlassPress()).disabled(recording)
    }
    private func group<C: View>(_ title: String, @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // (10 Dec, Pulkit: "no need to have the labels like your own looks, where your shots go") the cards stand without headings
            VStack(alignment: .leading, spacing: 0) { rows() }
                .padding(.horizontal, 20).padding(.vertical, 8)
                .containerGlass(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .padding(.top, 16)
    }
    /// which grid: the same pills as before, the chosen one lit
    private var gridKinds: some View {
        GlassChoices(items: ["Thirds", "Centre", "Square"], selected: gridKind) { gridKind = $0 }
            .frame(width: 240).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 14)
    }
}

/// (14 Dec 21:38, Pulkit's drawing: the presets row circled, an arrow to the picture's top-right corner) A, B, C and
/// their Reset, on the picture's top right while the settings are open. Same pill, same rules as when it sat in the card
/// (10 Dec): three versions per camera and film pair, one always lit, tapping a letter only moves to that version.
struct PresetPill: View {
    @Binding var look: Look
    let presetKey: String
    var freshLook: (() -> Look)? = nil
    var say: (String) -> Void = { _ in }
    @State private var presets: [Look?] = PresetStore.letters.map { _ in nil }
    @State private var presetOn = 0
    @Namespace private var lensNS               // the one lens glides from letter to letter
    @State private var hover: Int? = nil        // (14 Dec 22:22) where a sliding finger has the lens now
    private var changeDot: some View { Circle().fill(R8.accent).frame(width: 6, height: 6) }

    var body: some View {
        presetPill
            .onAppear { loadPresets() }
            .onChange(of: presetKey) { _, _ in loadPresets() }
    }

    private func loadPresets() {
        presets = PresetStore.load(presetKey)
        let i = UserDefaults.standard.integer(forKey: "presetOn." + presetKey)
        presetOn = presets.indices.contains(i) ? i : 0
    }
    private func usePreset(_ j: Int) {
        guard j != presetOn, presets.indices.contains(j), presets.indices.contains(presetOn) else { return }
        presets[presetOn] = PresetStore.norm(look)                       // the version being left keeps its sliders
        var n = presets[j] ?? freshLook?() ?? look.resetEffects()        // one never touched starts as the camera comes
        n.leak = look.leak; n.autoExposure = look.autoExposure; n.compare = false
        PresetStore.save(presets, presetKey)
        presetOn = j; UserDefaults.standard.set(j, forKey: "presetOn." + presetKey)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { look = n }
        Haptics.tick()
    }
    private var presetTweaked: Bool {
        guard let f = freshLook?() else { return false }
        return PresetStore.norm(f) != PresetStore.norm(look)
    }
    @State private var presetResetAsk = false
    private var presetReset: some View {
        let letter = PresetStore.letters[min(presetOn, PresetStore.letters.count - 1)]
        return Button { presetResetAsk = true } label: {
            Image(systemName: "arrow.counterclockwise").font(R8.iconSmall).foregroundStyle(R8.text.opacity(0.7))   // (10 Dec, Pulkit) as A, B and C
                .frame(width: 36, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Reset preset \(letter)")
        .transition(.scale(scale: 0.6).combined(with: .opacity))
        .alert("Reset preset \(letter)?", isPresented: $presetResetAsk) {
            Button("Reset", role: .destructive) {
                guard var f = freshLook?() else { return }
                f.leak = look.leak; f.autoExposure = look.autoExposure; f.compare = false
                withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = f }
                Haptics.reset(); say("Preset \(letter) reset")
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Its sliders go back to how this camera starts.") }
    }
    private func presetHasChanges(_ i: Int, fresh: Look?) -> Bool {
        guard let fresh else { return false }
        let l = i == presetOn ? look : presets[i]
        return l.map { PresetStore.norm($0) != PresetStore.norm(fresh) } ?? false
    }
    private var presetPill: some View {
        let fresh = freshLook?()
        return HStack(spacing: 2) {
            HStack(spacing: 2) {
            ForEach(presets.indices, id: \.self) { i in
                let on = (hover ?? presetOn) == i, letter = PresetStore.letters[i]
                Button { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { usePreset(i) } } label: {
                    Text(letter).font(.subheadline.weight(.semibold))
                        .foregroundStyle(on ? R8.accent : R8.text.opacity(0.7))
                        .frame(width: 36, height: 36)
                        // (10 Dec, Pulkit: "Liquid glass please, i don't want to repeat this again") the app's own glass lens
                        // marks the lit letter, as on the films, the zoom and the ways to shoot; it was a flat fill
                        .background { if on { LensOnly().matchedGeometryEffect(id: "lens", in: lensNS) } }
                        .overlay(alignment: .topTrailing) { if presetHasChanges(i, fresh: fresh) { changeDot.offset(x: -3, y: 2) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Preset \(letter)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            }
            // (14 Dec 22:22, Pulkit: "system wide magnetic system") slide along the letters: the lens follows the finger,
            // snaps to each letter with a tick, and the one under the finger on letting go is picked
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .local)
                .onChanged { v in
                    let i = min(max(Int(v.location.x / 38), 0), presets.count - 1)
                    if hover != i { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { hover = i }; Haptics.tick() }
                }
                .onEnded { _ in
                    if let i = hover, i != presetOn { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { usePreset(i) } }
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { hover = nil }
                })
            if presetTweaked {
                Rectangle().fill(R8.text.opacity(0.18)).frame(width: 1, height: 22).padding(.horizontal, 2)
                presetReset
            }
        }
        .padding(.horizontal, 4).frame(height: R8.round).containerGlass(Capsule())   // (14 Dec) 44 tall, as Undo/Redo and the tick beside it
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: presetTweaked)
    }

}

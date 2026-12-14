import SwiftUI

/// (5 Dec, Pulkit: "you enter the cam > you see > super 8, VCR, plastic cam > effects, filters in them")
/// A camera is how the app shoots: the picture's size, the film speed and a set of effects. Each camera keeps its own
/// short list of films (any other film can be added with the plus) and remembers what you changed while using it.
/// The film gives the colour; the camera gives everything else.
struct ReelCamera: Identifiable, Equatable {
    let id: String
    let name: String
    let about: String
    let icon: String
    /// nil: the app's own camera, which keeps whatever you had set. Otherwise the starting effects (RecipeCode's keys, in hundredths)
    let vals: [String: Int]?
    let sharp: Bool
    let fps: Int
    let films: [String]            // the films it starts with, by id
    var soon = false               // drawn on the shelf, not yet made
}

enum Cameras {
    static let all: [ReelCamera] = [
        // (5 Dec, Pulkit: "no guess work") How these numbers were set. With every slider at 0 the app already draws Super 8: its
        // grain, wobble, flicker, dust and dark corners were matched to Super 8 earlier (the s8 numbers in WebData). So Super 8
        // changes nothing, and the other two are worked out from it by the size of the real film frame:
        //   Super 8 frame 5.79 x 4.01 mm (Kodak), 16mm 10.3 x 7.5 mm (Arri 16SR3 manual), plastic camera 56 x 56 mm (Holga 120N).
        ReelCamera(id: "super8", name: "8mm", about: "Soft, grainy and wobbly. Home movies on Super 8.", icon: "film",
               vals: ["bd": 1], sharp: false, fps: 18,
               films: ["CHAI", "K64_B", "200T_B", "50D_B", "500T_B", "EKTAR_B", "P400_B", "MOCHA"]),   // (11 Dec, Pulkit: "let's just keep b ones"; Chai first on every film camera)   // (11 Dec) each real film beside its B, to compare   // (9 Dec, Pulkit: "add latte and mocha as well")
        // 16mm. The frame is 1.78 times wider, so the same film is enlarged 0.56 times as much:
        //   grain 0.56 of Super 8 (grain seen goes with enlargement) -> -44; dust specks 0.56 the size -> -44.
        //   wobble: a registration pin holds the film; the professional limit is 0.1% of the picture's height (Anton Wilson,
        //   American Cinematographer, Nov 1975). The app's own wobble is about 0.1% as an average, so 0.4 of it -> -60.
        //   flicker: a crystal motor keeps each frame's exposure time the same -> nearly none, -90.
        //   dark corners: no measured difference found, left as they are.
        // (8 Dec, Pulkit: "banding in 16mm... let's remove 16mm for now") it was hidden from the shelf.
        // (10 Dec, Pulkit: "activate 16mm, but get the grains right") back, between 8mm and 35mm. Its grain is no longer the
        // separate scan picture (the last thing changed before the banding showed): it is the same grain as the other two
        // film cameras, made inside the film, sized for a 16mm frame (FilmRenderer, camGs).
        ReelCamera(id: "16mm", name: "16mm", about: "Sharper and steadier than 8mm.", icon: "movieclapper",
               // (8 Dec, Pulkit's 16mm clip measured: grain a third of real 16mm's once the video was squeezed, corners down to a
               // sixth of the middle's brightness where a 16mm lens loses about half a stop) more grain, much lighter corners
               // (8 Dec, "make it 9.5") the film gate's soft rounded edge, as Super 8 has it
               // (10 Dec, Pulkit: "looser hand-wound one with more wobble and flicker") measured on the self-test's card at -60 and
               // -90: wobble 0.26 dots sideways and 0.38 up and down, flicker 0.035 of a stop, a registration-pin camera. A
               // hand-wound camera is aimed at: about 1.5 dots up and down, flicker near 0.09 of a stop (my figures, no source)
               // Second reading: wobble 1.2 dots each way at +60. Flicker at -70 read 0.005 of a stop (the 0.035 was the exposure
               // lag, not flicker); even Super 8's full flicker is 0.012, so 0.09 was out of reach and unsupported: +60, 1.6 times Super 8's
               // (11 Dec, Pulkit: "let's go with Arri") the official specs (Arri 16SR3 / 416: one pull-down claw and a registration
               // pin, a crystal motor, a 180-degree shutter) make 16mm an Arri, not a hand-wound Bolex: steady and even again,
               // wobble -60 and flicker -90 as measured for a registration-pin camera on 8 Dec
               // (11 Dec, Pulkit: "i kind of liked the before arri flicker (i may change it in future)") the hand-wound flicker (+60) stays
               vals: ["gr": 0, "du": -44, "wo": -60, "fl": 60, "co": -60, "bd": 1, "df": 20], sharp: true, fps: 24,   // (8 Dec) grain -10 measured only 15% up: +20; (8 Dec, references) -30, then on his clip "grain still wrong", faint once grey: 0
               // (8 Dec, "Further") Vision3 50D first, printed on cinema print; dune, laurel, latte and grafit kept; islands (200T) added for lamp light
               // (10 Dec, Pulkit: "add more most used colourful and beautiful stocks") six more, each with its own 16mm reference table
               // (11 Dec, Pulkit: "for 16mm only keep stocks that you have worked on") the eleven with a reference table; the
               // black-and-white film is off this strip (the reference has no black-and-white film to measure it against)
               films: ["CHAI", "V50D", "50D", "VERITA", "500T", "200T", "X400", "EKTAR", "K64", "100D", "P400", "GOLD", "VELVIA", "400H", "P160", "P800", "C200", "PROVIA", "ZEST", "SAGE"]),   // (11 Dec, Pulkit: "more stocks") six more with their own 16mm tables
        // (10 Dec, Pulkit: Reel 8 was "a line by line clone" of Super 8 without the frame: "no point having it"; and of a clean
        // camera to build on, "i am looking forward to this") Reel 8 is the clean camera now: the sharp picture, 24 frames a
        // second, no wobble, flicker, dust or dark corners, and the film's grain at 40%. Any film. The parts of an old camera
        // (lens bend, fringing, smudge, soft edges...) are yours to add in its settings. It had no numbers of its own before
        // (vals nil: "your settings, as you left them"), which is what made it Super 8 by another name.
        // (10 Dec, Pulkit: "instead of super 8 as the top layer, we can have [(8mm), (16mm), (35mm)]... reel 8 could be 35mm";
        // "agreed on renaming it") the three film cameras are named by the width of their film and stand in that order: the
        // wider the film, the cleaner the picture. This one (still "reel" inside) is 35mm. A 35mm camera's pin holds the
        // film steadier than a 16mm one's, so a touch of float is left (15% of Super 8's; 16mm has 40%), and no flicker.
        ReelCamera(id: "reel", name: "35mm", about: "Clean and sharp, like cinema. Any film, and yours to build on.", icon: "camera.aperture",
               // (10 Dec, Pulkit's 35mm grain clip, measured at mid grey: grey only, new every frame, each speck about one dot
               // of a 1080 picture, strength 0.034) the grain is now that fine and that grey (FilmRenderer, camGs), and at the
               // film's full amount (it was 40%): 0.021 on 500T, about 60% of his clip, so 35mm never out-grains 8mm
               vals: ["gr": 0, "wo": -85, "fl": -100, "du": -100, "co": -100], sharp: true, fps: 24, films: []),
        // Plastic camera (Holga 120N: one plastic lens, 60mm, marked f/8, on 56 mm film). A stills camera, so nothing moves:
        //   wobble and flicker off (-100). The frame is about ten times wider than Super 8: grain and dust nearly gone (-90).
        //   dark corners: the 60mm lens across a 79 mm diagonal loses 1 stop by geometry alone (cos^4 of 33 degrees), and the
        //   barrel cuts more ("close to black", "almost a circle" in users' reports) -> about 2.5 stops, +40.
        //   soft edges: a single lens focuses on a curved surface (radius about 1.49 x 60 mm); at the corner that is a blur of
        //   about 0.9% of the half diagonal -> 25. colour at the rims: about 0.2% of the picture's height -> 10.
        //   lines bow inward a little, as with any single lens whose opening sits behind it -> -10 (direction known, amount estimated).
        ReelCamera(id: "plastic", name: "Plastic cam", about: "Dark corners and soft edges from one plastic lens.", icon: "camera.macro",
               vals: ["gr": -90, "du": -90, "wo": -100, "fl": -100, "co": 40, "ls": 25, "lf": 10, "lb": -10],
               sharp: false, fps: 24, films: ["C200", "GOLD", "ZEST", "P400"]),
        // (7 Dec, Pulkit: "add cams like polaroid, minidv and more", picked 1 to 4) first versions, from the sliders the app
        // already has. Still to come for each: Instant's white frame and square picture, the date stamp on Disposable,
        // MiniDV and VHS, and VHS's tape lines. No brand names: the instant camera is "Instant".
        // Instant: a still, so nothing moves; soft, creamy, faded, lifted blacks, a little bloom
        ReelCamera(id: "instant", name: "Instant", about: "Soft, creamy instant photos.", icon: "photo.on.rectangle",
               vals: ["gr": -70, "du": -80, "wo": -100, "fl": -100, "ag": 30, "df": 25, "co": 25, "bl": 20, "ls": 20],
               sharp: false, fps: 24, films: ["400H", "CORTADO", "P400", "IWIDE"]),      // (10 Dec) Instax Wide joins the Instant camera's own films
        // Disposable: cheap plastic 35mm; grainy, dark corners, soft edges, colour fringes, punchy
        ReelCamera(id: "disposable", name: "Disposable", about: "A cheap throwaway camera. Grain and dark corners.", icon: "camera",
               vals: ["gr": 40, "co": 35, "ls": 25, "lf": 20, "pc": 20, "wo": -100, "fl": -100, "du": -85],   // (9 Dec, Pulkit) dust almost none, as Instant and Plastic
               sharp: false, fps: 24, films: ["GOLD", "C200", "P800"]),
        // MiniDV: 2000s tape video; no grain, steady, crisp edges with halos, colour smear
        ReelCamera(id: "minidv", name: "MiniDV", about: "2000s tape video. Crisp and steady.", icon: "video",
               vals: ["gr": -100, "du": -100, "wo": -100, "fl": -100, "ed": 55, "co": -60],   // (7 Dec) digital tape: crisp edges, no smear
               sharp: true, fps: 24, films: ["EKTAR", "200T"]),
        // VHS: home video tape; soft, colour bleeding, noise, a little jitter, faded
        ReelCamera(id: "vhs", name: "VHS", about: "Home video tape. Soft, bleeding colour.", icon: "tv",
               vals: ["gr": -100, "fl": -100, "wo": -100, "du": -100, "ls": 10, "ag": 20],   // (7 Dec) the tape itself (ntsc-rs method) now smears, bleeds and fizzes
               sharp: false, fps: 24, films: ["200T", "CORTADO"]),
    ]
    /// the ones you can shoot with, in the order a swipe goes through them
    /// (14 Dec, Pulkit: "remove 35 ... hiding is easier") off the shelf and out of the swipe; its code and its saved settings stay,
    /// so taking "reel" out of this set brings 35mm back as it was
    static let hiddenIDs: Set<String> = ["reel"]
    static let shelf: [ReelCamera] = all.filter { !hiddenIDs.contains($0.id) }
    static let usable: [ReelCamera] = all.filter { !$0.soon && !hiddenIDs.contains($0.id) }
    static func named(_ id: String) -> ReelCamera { usable.first { $0.id == id } ?? usable[0] }
    static func next(after id: String, by d: Int) -> ReelCamera {
        let i = usable.firstIndex { $0.id == id } ?? 0
        return usable[((i + d) % usable.count + usable.count) % usable.count]
    }
}

/// What each camera remembers between uses. The camera in use lives in the app's ordinary settings (look2, favs, film,
/// sharpPicture); the others wait here until they are picked again.
enum CameraStore {
    struct Kept { var look: Look; var films: String; var film: String; var fps: Int; var sharp: Bool }
    private static let d = UserDefaults.standard
    /// raised whenever the cameras' starting looks change, so a camera saved with older numbers takes the new ones (its films stay)
    static let presets = 9            // (10 Dec) 9: 16mm back, 35mm's grain at the film's full amount; (8 Dec) 3: the new 16mm (grain, corners, gate); 4: 16mm grain +20; 5: 16mm grade and grain; 6: its second pass; 8: Further, 50D on cinema print
    static func isCurrent(_ id: String) -> Bool { d.integer(forKey: "camPreset." + id) == presets }
    static func markCurrent(_ id: String) { d.set(presets, forKey: "camPreset." + id) }

    static func keep(_ id: String, _ k: Kept) {
        if let data = try? JSONEncoder().encode(k.look) { d.set(data, forKey: "camLook." + id) }
        d.set(k.films, forKey: "camFilms." + id); d.set(k.film, forKey: "camFilm." + id)
        d.set(k.fps, forKey: "camFps." + id); d.set(k.sharp, forKey: "camSharp." + id)
    }

    /// What a camera had when it was last used, or what it starts with. `base` gives the exposure, contrast and switches
    /// that belong to the shot, not to the camera.
    static func load(_ c: ReelCamera, base: Look, films: String, film: String) -> Kept {
        if let data = d.data(forKey: "camLook." + c.id), var l = try? JSONDecoder().decode(Look.self, from: data) {
            l.compare = false      // (10 Dec, Pulkit: brightness and contrast are "filter specific, not global") they stay with the camera and film they were set on
            let savedFilms = d.string(forKey: "camFilms." + c.id) ?? films, savedFilm = d.string(forKey: "camFilm." + c.id) ?? film
            if c.vals != nil && !isCurrent(c.id) {          // saved with older starting numbers: the new look, its own films
                var f = fresh(c, base: base, films: films, film: film); f.films = savedFilms; f.film = savedFilm
                markCurrent(c.id); return f
            }
            return Kept(look: l, films: d.string(forKey: "camFilms." + c.id) ?? films, film: d.string(forKey: "camFilm." + c.id) ?? film,
                        fps: d.integer(forKey: "camFps." + c.id) == 24 ? 24 : 18,
                        sharp: c.id == "super8" ? false : d.bool(forKey: "camSharp." + c.id))   // (9 Dec, Pulkit: "for super 8 default should be film not sharp") Super 8 always opens on Film
        }
        return fresh(c, base: base, films: films, film: film)
    }

    /// The camera as it comes, before anyone has changed it.
    static func fresh(_ c: ReelCamera, base: Look, films: String, film: String) -> Kept {
        markCurrent(c.id)
        var base = base; base.ev = 0; base.contrast = 0       // (10 Dec) a camera as it comes has no brightness or contrast change
        guard let v = c.vals else { return Kept(look: base, films: films, film: film, fps: c.fps, sharp: c.sharp) }
        let known = c.films.filter { id in Films.all.contains { $0.id == id } }
        return Kept(look: RecipeCode.apply(v, to: base), films: known.isEmpty ? films : known.joined(separator: ","),
                    film: known.first ?? film, fps: c.fps, sharp: c.sharp)
    }
}

/// The camera button at the left end of the film row: the camera in use; tap for the shelf.
struct CameraButton: View {
    let camera: ReelCamera
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            // (5 Dec, Pulkit picked this) a quiet round button: only the film in the row is orange. The name shows on the picture when the camera changes
            Image(systemName: camera.icon).font(R8.iconFont).foregroundStyle(R8.text)
                .frame(width: R8.round, height: R8.round)
                .barGlass(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Camera: \(camera.name). Choose another")
    }
}

/// The plus at the right end of the film row: opens the film wall, to add films to this camera.
struct AddFilmButton: View {
    /// inside the films' capsule: the plus alone, no glass of its own (the capsule is its glass)
    var inCapsule = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            if inCapsule {
                Image(systemName: "plus").font(R8.iconFont).foregroundStyle(R8.text)
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            } else {
                Image(systemName: "plus").font(R8.iconFont).foregroundStyle(R8.text)
                    .frame(width: R8.round, height: R8.round)
                    .barGlass(Circle())
                    .contentShape(Circle())
            }
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Add films to this camera")
    }
}

/// The distance the viewfinder has slid, kept apart from the screen so a drag redraws only the pieces that move.
extension Cameras {
    /// (5 Dec, Pulkit: "the camera can auto populate 10 filter/film in the film gallery for someone who isn't sure what
    /// to pick") Ten films for a camera: its own films first, then a spread that covers sun, lamps, night, soft colour
    /// and black and white.
    static func suggested(_ cam: ReelCamera) -> [String] {
        let spread = ["200T", "50D", "500T", "GOLD", "400H", "P400", "BW", "EKTAR", "K64", "C200", "VELVIA", "100D", "MOCHA"]
        let have = Set(Films.all.map { $0.id })
        var out: [String] = []
        for id in cam.films + spread where have.contains(id) && !out.contains(id) { out.append(id) }
        return Array(out.prefix(10))
    }
}

/// The round "pick for me" button: fills this camera's row with its ten suggested films.
struct PickForMe: View {
    @AppStorage("favs") private var favs = ""
    @AppStorage("cam") private var camID = "16mm"
    var done: (String) -> Void = { _ in }
    @State private var working = false
    @State private var sparks = 0
    var body: some View {
        Button {
            guard !working else { return }
            let cam = Cameras.named(camID)
            let ten = Cameras.suggested(cam)
            guard !ten.isEmpty else { return }
            // (5 Dec, Pulkit: "i want some animation to be added to show work was done") the wand lights up and sparkles,
            // and the films go into the row one after another, each with a small tick, so the picking can be watched
            working = true; sparks += 1
            for (i, _) in ten.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15 + Double(i) * 0.09) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { favs = ten.prefix(i + 1).joined(separator: ",") }
                    Haptics.tick()
                    if i == ten.count - 1 {
                        sparks += 1
                        withAnimation(.easeOut(duration: 0.3)) { working = false }
                        done(cam.name)
                    }
                }
            }
        } label: {
            Image(systemName: "wand.and.stars").foregroundStyle(working ? R8.accent : R8.text)
                .symbolEffect(.bounce, value: sparks)
                .modifier(RoundAction(fill: RoundAction.grey, glyph: 16))
        }
        .accessibilityLabel("Pick ten films for me")
    }
}

final class CamSlide: ObservableObject { @Published var x: CGFloat = 0 }
struct SlideX: ViewModifier {
    @ObservedObject var slide: CamSlide
    var base: CGFloat = 0
    var hideAtRest = false
    func body(content: Content) -> some View {
        content.offset(x: base + slide.x).opacity(hideAtRest && slide.x == 0 ? 0 : 1)
    }
}

/// The camera waiting beside the one in use: a dark card with its name in the middle. It slides in when you swipe and
/// stays over the picture for a moment while that camera gets ready.
struct CameraCard: View {
    let camera: ReelCamera
    var body: some View {
        RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous).fill(Color(white: 0.07))
            .overlay {
                VStack(spacing: 10) {
                    Image(systemName: camera.icon).font(.system(size: 28, weight: .semibold))
                    Text(camera.name).font(.title3.weight(.semibold))
                }
                .foregroundStyle(R8.text)
            }
            .accessibilityHidden(true)
    }
}

/// The shelf: every camera, to pick from.
struct CameraShelf: View {
    let current: String
    var pick: (ReelCamera) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // (5 Dec) the list scrolls and starts from the top, so the title is never cut when the cards are taller than the sheet
        ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cameras").font(.title2.weight(.semibold))
                    Text("Pick how it shoots. Then pick a film.").font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                        .modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Done")
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Cameras.shelf) { c in card(c) }
            }
        }
        .padding(.horizontal, R8.side + 4).padding(.top, 30).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.fraction(0.72), .large])
        .presentationDragIndicator(.visible)
    }

    private func card(_ c: ReelCamera) -> some View {
        let on = c.id == current
        return Button {
            guard !c.soon else { return }
            Haptics.tick(); pick(c); dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: c.icon).font(R8.iconFont).foregroundStyle(on ? R8.accent : R8.text)
                Text(c.name).font(.headline)
                Text(c.about).font(.caption).foregroundStyle(R8.text.opacity(0.6)).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(on ? "In use" : c.soon ? "Coming later" : " ").font(.caption2.weight(.semibold))
                    .foregroundStyle(on ? R8.accent : R8.text.opacity(0.55))
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? R8.accent : Color.white.opacity(0.12), lineWidth: on ? 2 : 1))
            .opacity(c.soon ? 0.55 : 1)
        }
        .buttonStyle(GlassPress())
        .disabled(c.soon)
        .accessibilityLabel(c.soon ? "\(c.name), coming later" : "\(c.name). \(c.about)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

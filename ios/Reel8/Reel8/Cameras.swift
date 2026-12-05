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
        ReelCamera(id: "reel", name: "Reel 8", about: "The app's own look. Your settings, as you left them.", icon: "camera.aperture",
               vals: nil, sharp: false, fps: 18, films: []),
        ReelCamera(id: "super8", name: "Super 8", about: "Soft, grainy and wobbly. Home movies.", icon: "film",
               vals: ["gr": 35, "wo": 40, "fl": 30, "du": 25, "co": 30, "gl": 25, "bd": 1], sharp: false, fps: 18,
               films: ["K64", "200T", "50D", "500T"]),
        ReelCamera(id: "16mm", name: "16mm", about: "Sharper and steadier. Looks like cinema.", icon: "movieclapper",
               vals: ["gr": -25, "wo": -60, "fl": -50, "du": -40, "co": -10, "gl": 15], sharp: true, fps: 24,
               films: ["250D", "500T", "VERITA", "BW"]),
        ReelCamera(id: "plastic", name: "Plastic cam", about: "Blurry edges, dark corners, colour at the rims.", icon: "camera.macro",
               vals: ["ls": 55, "co": 70, "lb": 25, "lf": 45, "lp": 30, "sm": 20, "gr": 10, "wo": -80, "fl": -80, "du": -60, "bl": 30],
               sharp: false, fps: 24, films: ["C200", "GOLD", "ZEST", "P400"]),
        ReelCamera(id: "vcr", name: "VCR", about: "Tape lines and a date stamp.", icon: "tv", vals: nil, sharp: false, fps: 24, films: [], soon: true),
    ]
    /// the ones you can shoot with, in the order a swipe goes through them
    static let usable: [ReelCamera] = all.filter { !$0.soon }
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

    static func keep(_ id: String, _ k: Kept) {
        if let data = try? JSONEncoder().encode(k.look) { d.set(data, forKey: "camLook." + id) }
        d.set(k.films, forKey: "camFilms." + id); d.set(k.film, forKey: "camFilm." + id)
        d.set(k.fps, forKey: "camFps." + id); d.set(k.sharp, forKey: "camSharp." + id)
    }

    /// What a camera had when it was last used, or what it starts with. `base` gives the exposure, contrast and switches
    /// that belong to the shot, not to the camera.
    static func load(_ c: ReelCamera, base: Look, films: String, film: String) -> Kept {
        if let data = d.data(forKey: "camLook." + c.id), var l = try? JSONDecoder().decode(Look.self, from: data) {
            l.compare = false; l.ev = base.ev; l.contrast = base.contrast
            return Kept(look: l, films: d.string(forKey: "camFilms." + c.id) ?? films, film: d.string(forKey: "camFilm." + c.id) ?? film,
                        fps: d.integer(forKey: "camFps." + c.id) == 24 ? 24 : 18, sharp: d.bool(forKey: "camSharp." + c.id))
        }
        return fresh(c, base: base, films: films, film: film)
    }

    /// The camera as it comes, before anyone has changed it.
    static func fresh(_ c: ReelCamera, base: Look, films: String, film: String) -> Kept {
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
            HStack(spacing: 6) {
                Image(systemName: camera.icon).font(.system(size: 14, weight: .semibold))
                Text(camera.name).font(.footnote.weight(.semibold)).lineLimit(1).fixedSize()
                Image(systemName: "chevron.up").font(.system(size: 10, weight: .bold)).opacity(0.7)
            }
            .foregroundStyle(R8.accent)
            .padding(.horizontal, 12).frame(height: R8.round)
            .barGlass(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Camera: \(camera.name). Choose another")
    }
}

/// The plus at the right end of the film row: opens the film wall, to add films to this camera.
struct AddFilmButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(R8.accent)
                .frame(width: R8.round, height: R8.round)
                .barGlass(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Add films to this camera")
    }
}

/// The camera waiting beside the one in use: a dark card with its name, which slides in when you swipe.
struct CameraCard: View {
    let camera: ReelCamera
    var body: some View {
        RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous).fill(Color(white: 0.1))
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 8) {
                    Image(systemName: camera.icon).font(.system(size: 18, weight: .semibold))
                    Text(camera.name).font(.title3.weight(.semibold))
                }
                .foregroundStyle(R8.text)
                .padding(.leading, 20).padding(.bottom, 76)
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
                    Image(systemName: "checkmark").resizable().scaledToFit().foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                        .modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .accessibilityLabel("Done")
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Cameras.all) { c in card(c) }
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
                Image(systemName: c.icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(on ? R8.accent : R8.text)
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

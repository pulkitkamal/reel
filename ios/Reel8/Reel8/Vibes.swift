import SwiftUI

/// (5 Dec, Pulkit: "we shouldn't be selling filters or effects, we should be selling vibe... the effect is there from the
/// start") A vibe is a whole look under one name: a camera, a film and every slider, set by one tap. It is a recipe the
/// app ships with. These five are first drafts, built from the sliders and films the app already has and written from
/// reference pictures Pulkit sent; none has been seen on the phone yet, so every number here is a starting point.
/// Where they live on the main screen is not decided: for now they sit at the top of Recipes.
struct Vibe: Identifiable {
    let recipe: Recipe
    let about: String
    let colours: [Color]
    let icon: String
    var id: UUID { recipe.id }
}

enum Vibes {
    private static func make(_ n: Int, _ name: String, film: String, cam: String, _ vals: [String: Int], _ about: String, _ a: Color, _ b: Color) -> Vibe {
        // a fixed id each, so the app can tell which vibe is on after a restart
        // (6 Dec) twelve digits: the first nine kept their ids; ten and above used to make an id that could not be read
        // (8 Dec) while 16mm is put away, its looks (Blue hour, Cool day, Silver, Violet city, Documentary, Duluth, Umbra)
        // run on the Reel 8 camera: same film, numbers and grade; no 16mm border or 16mm grain
        let cam = Cameras.usable.contains { $0.id == cam } ? cam : "16mm"   // (14 Dec) 35mm hidden: its four looks (Clean, Tape moon, Faded print, Golden hour) run on 16mm
        return Vibe(recipe: Recipe(id: UUID(uuidString: "5EE18000-0000-4000-8000-" + String(format: "%012d", n)) ?? UUID(), name: name, film: film, vals: vals, cam: cam),
             about: about, colours: [a, b], icon: icons[n - 1])
    }
    // A vibe's numbers replace the camera's own, so the 16mm ones carry 16mm's steadiness with them (wobble -60,
    // flicker -90, dust -44) and count their grain from 16mm's -44: -34 is a little more grain than plain 16mm.
    private static let icons = ["sparkles", "moon.stars", "sun.haze", "circle", "snowflake", "circle.lefthalf.filled", "moon.haze", "tv",
                                "photo", "lamp.street", "sun.horizon", "film", "cloud.rain", "leaf", "building.2",
                                "camera", "beach.umbrella", "cloud.fog", "sparkle", "video",
                                "photo", "heart", "bolt", "party.popper", "sun.max", "moon.stars", "figure.skating", "sofa", "building.2",
                                "tv", "backward", "moon", "tree", "moon.haze"]
    // (6 Dec, Pulkit: "keep the fair night, blue hour, sun haze", and of the first five, "a lot of them lean into warm")
    // (7 Dec, Pulkit: "retune the twins") twelve looks pushed apart after the 20-look sheet: grey four, washed two,
    // warm two, plain two, and Night street / Rainy window that did not feel like their names. Round two: the colour
    // sliders barely move the picture once the light is judged, so the films carry each identity (rosel, solane, rubra, mina, silvia200).
    // Eight looks, balanced: two warm (Fair night, Sun haze), one plain, four cool (Blue hour, Cool day, Violet city,
    // Tape moon), one black and white. Night cab and Postcard dusk, both warm, are gone.
    // A look's numbers replace its camera's own, so each carries its camera's steadiness: 16mm wobble -60, flicker -90,
    // dust -44; the plastic camera's corners, soft edges and still frame. Grain counts from that camera's own.
    /// (7 Dec, Pulkit: "yes add") four looks get a colour grade on top, from t3mujinpack (João Almeida, MIT): Golden hour
    /// richer gold, Toy camera punchier with hot reds, Beach day teal and lush green, Documentary gentle and true.
    static let grades: [Int: String] = [11: "grade_golden", 16: "grade_toy", 17: "grade_beach", 18: "grade_fog", 20: "grade_doc", 33: "grade_duluth", 34: "grade_umbra"]
    /// the grade of the look that is on (its id, as kept in "recipeNow"), if it has one
    /// (8 Dec) one of the looks the app ships with (they keep their own film and colour; 16mm's own finish stays off them)
    static func isShipped(_ id: String) -> Bool { id.uppercased().hasPrefix("5EE18000-0000-4000-8000-") }
    /// (8 Dec, Pulkit: "i can't find the new filters anywhere") the newest looks, shown first in the looks row, after Mine
    static let newest: [Int] = [34, 33]
    static func grade(forRecipe id: String) -> String? {
        let pre = "5EE18000-0000-4000-8000-"
        guard id.uppercased().hasPrefix(pre), let n = Int(id.dropFirst(pre.count)) else { return nil }
        return grades[n]
    }

    static let all: [Vibe] = [
        // from Pulkit's clips at the fair: night, string lights glowing, soft edges, close faces; kept from going orange
        make(1, "Fair night", film: "400H", cam: "plastic",
             ["gr": -60, "du": -90, "wo": -100, "fl": -100, "co": 30, "ls": 35, "lf": 15, "lb": -10, "ha": 45, "bl": 45, "df": 30],
             "Glowing lights at night", Color(red: 0.11, green: 0.16, blue: 0.27), Color(red: 0.86, green: 0.62, blue: 0.35)),
        make(2, "Blue hour", film: "200T", cam: "16mm",
             ["fi": -30, "pc": 30, "gr": -34, "ha": 30, "bl": 20, "df": 15, "wo": -60, "fl": -90, "du": -44],
             "Deep blue, warm lights", Color(red: 0.12, green: 0.31, blue: 0.60), Color(red: 0.85, green: 0.70, blue: 0.35)),
        // low sun through a soft lens: haze, bloom and a faded, home-movie feel
        make(3, "Sun haze", film: "SOLANE", cam: "super8",
             ["fi": 60, "ye": 35, "bl": 75, "ha": 60, "df": 50, "ag": 5, "gr": 15, "bd": 1],
             "Hazy low sun", Color(red: 0.37, green: 0.56, blue: 0.59), Color(red: 0.91, green: 0.66, blue: 0.35)),
        make(4, "Clean", film: "EKTAR", cam: "reel",
             ["gr": -60, "du": -100, "wo": -100, "fl": -100, "co": -60],
             "Natural colour, little grain", Color(red: 0.55, green: 0.55, blue: 0.53), Color(red: 0.86, green: 0.80, blue: 0.72)),
        make(5, "Cool day", film: "100D", cam: "16mm",                       // (seen: on 200T it was Blue hour's twin)
             ["fi": -80, "ye": -45, "pc": 30, "wo": -60, "fl": -90, "du": -44],
             "Crisp and cool", Color(red: 0.36, green: 0.55, blue: 0.65), Color(red: 0.82, green: 0.86, blue: 0.86)),
        make(6, "Silver", film: "BW", cam: "16mm",
             ["pc": 20, "gr": -20, "wo": -60, "fl": -90, "du": -44],
             "Black and white", Color(white: 0.18), Color(white: 0.75)),
        make(7, "Violet city", film: "NOCTAR", cam: "16mm",
             ["ma": 55, "cy": -10, "pc": 30, "ha": 60, "bl": 45, "df": 25, "gr": -25, "wo": -60, "fl": -90, "du": -44],
             "Violet night, glowing lights", Color(red: 0.23, green: 0.12, blue: 0.43), Color(red: 0.88, green: 0.35, blue: 0.63)),
        make(8, "Tape moon", film: "200T", cam: "reel",
             ["ed": 60, "se": 55, "lf": 45, "gr": 30, "ls": 20, "fi": -20, "pc": -15, "wo": -100, "du": -100, "fl": -60],
             "Old video tape at night", Color(red: 0.20, green: 0.29, blue: 0.35), Color(red: 0.55, green: 0.62, blue: 0.70)),
        // (6 Dec, Pulkit: "if we are in 16mm then the filters should be of 16mm") each camera shows only its own looks, so
        // each gets five. First drafts, from the sliders the app has, not yet seen on the phone.
        // Reel 8: the app's own steady, clean picture
        make(9, "Faded print", film: "ROSEL", cam: "reel",
             ["ag": 55, "ma": 50, "cy": -20, "fi": 5, "pc": -25, "df": 10, "gr": -30, "du": -100, "wo": -100, "fl": -100, "co": -40],
             "Soft, faded colour", Color(red: 0.62, green: 0.55, blue: 0.48), Color(red: 0.88, green: 0.80, blue: 0.68)),
        // (8 Dec, Pulkit: "remove or fix the night street filter, it's looking awful") Night street (10) is gone; its id stays unused
        make(11, "Golden hour", film: "GOLD", cam: "reel",
             ["fi": 35, "ye": 25, "pc": 20, "bl": 35, "ha": 35, "gr": -40, "du": -100, "wo": -100, "fl": -100, "co": -50],
             "Warm, low sun", Color(red: 0.60, green: 0.38, blue: 0.20), Color(red: 0.96, green: 0.78, blue: 0.45)),
        // Super 8: soft, grainy, wobbly home movies, with the frame's edge
        make(12, "Home movie", film: "RUBRA", cam: "super8",                  // (6 Dec, Pulkit picked option A: was Sun haze's twin)
             ["fi": 20, "pc": 60, "ye": 10, "ma": 10, "co": 30, "gr": 20, "bd": 1],
             "Bright, saturated home movie", Color(red: 0.48, green: 0.40, blue: 0.30), Color(red: 0.86, green: 0.74, blue: 0.56)),
        make(13, "Rainy window", film: "400H", cam: "super8",
             ["fi": -60, "ye": -30, "df": 65, "ha": 35, "by": 35, "pc": -20, "ls": 35, "gr": 20, "bd": 1],
             "Cool, rainy, lamps on", Color(red: 0.20, green: 0.28, blue: 0.36), Color(red: 0.70, green: 0.72, blue: 0.70)),
        make(14, "Garden", film: "VELVIA", cam: "super8",
             ["pc": 35, "ma": -25, "fi": -5, "gr": 10, "bd": 1],
             "Fresh greens, bright day", Color(red: 0.24, green: 0.42, blue: 0.24), Color(red: 0.82, green: 0.86, blue: 0.60)),
        // (Pulkit's mood pictures of 1990s New York: we keep the feeling, not the pictures)
        make(15, "Old city", film: "P400", cam: "super8",                  // (seen: 200T turned it blue in daylight)
             ["ag": 40, "pc": 10, "gr": 25, "fi": 10, "ha": 20, "bd": 1],
             "Faded city streets", Color(red: 0.30, green: 0.32, blue: 0.34), Color(red: 0.80, green: 0.66, blue: 0.50)),
        // Plastic cam: one plastic lens, dark corners, soft edges
        make(16, "Toy camera", film: "C200", cam: "plastic",
             ["cr": 60, "pc": 40, "co": 55, "ls": 30, "lf": 20, "gr": -20],
             "Punchy colour, dark corners", Color(red: 0.16, green: 0.30, blue: 0.52), Color(red: 0.92, green: 0.56, blue: 0.30)),
        make(17, "Beach day", film: "GOLD", cam: "plastic",
             ["cr": 40, "pc": 20, "co": 25, "cy": 15, "fi": 10],
             "Bright, sunny, a little faded", Color(red: 0.36, green: 0.62, blue: 0.70), Color(red: 0.95, green: 0.84, blue: 0.62)),
        // (7 Dec, Pulkit picked A "Fog") milky and low in contrast from its own grade (grade_fog, ours); soft from diffusion
        make(18, "Grey morning", film: "EKTAR", cam: "plastic",
             ["gr": -70, "du": -90, "wo": -100, "fl": -100, "co": 25, "ls": 25, "df": 45, "bl": 15],
             "Fog, milky and soft", Color(red: 0.42, green: 0.46, blue: 0.50), Color(red: 0.80, green: 0.82, blue: 0.82)),
        // (Pulkit: "highlights like this, can make a dreamy sequence")
        make(19, "Daydream", film: "P400", cam: "plastic",                 // (6 Dec, Pulkit picked option B: was Fair night's twin)
             ["df": 80, "bl": 70, "ha": 10, "ag": 30],
             "Milky white glow", Color(red: 0.70, green: 0.56, blue: 0.62), Color(red: 0.96, green: 0.88, blue: 0.80)),
        // 16mm: sharper and steadier
        make(20, "Documentary", film: "VERITA", cam: "16mm",
             ["by": 45, "pc": 25, "fi": -10, "gr": 10, "wo": -60, "fl": -90, "du": -44],
             "Plain and true, like a film crew", Color(red: 0.36, green: 0.36, blue: 0.32), Color(red: 0.78, green: 0.74, blue: 0.66)),
        // (7 Dec, Pulkit: new cameras) three looks each for Instant, Disposable, MiniDV and VHS; first versions
        // Instant: soft, creamy, a white frame
        make(21, "Snapshot", film: "400H", cam: "instant", ["ag": 20, "df": 20, "bl": 15],
             "Creamy, soft instant colour", Color(red: 0.62, green: 0.70, blue: 0.66), Color(red: 0.95, green: 0.93, blue: 0.86)),
        make(22, "Pink fade", film: "ROSEL", cam: "instant", ["ag": 45, "df": 25, "bl": 20],
             "Old instant photo, gone pink", Color(red: 0.72, green: 0.55, blue: 0.60), Color(red: 0.96, green: 0.86, blue: 0.84)),
        make(23, "Cold flash", film: "100D", cam: "instant", ["pc": 20, "ag": 15, "co": 35],
             "Blue-white, flash at night", Color(red: 0.40, green: 0.52, blue: 0.66), Color(red: 0.88, green: 0.92, blue: 0.96)),
        // Disposable: grain, dark corners, a date stamp
        make(24, "Party", film: "GOLD", cam: "disposable", ["pc": 35, "co": 45, "gr": 50],
             "Flash, grain, warm faces", Color(red: 0.55, green: 0.30, blue: 0.14), Color(red: 0.98, green: 0.78, blue: 0.40)),
        make(25, "Holiday", film: "C200", cam: "disposable", ["pc": 25, "co": 30, "gr": 35, "bl": 15],
             "Sunny trip, bright colour", Color(red: 0.20, green: 0.48, blue: 0.62), Color(red: 0.96, green: 0.84, blue: 0.52)),
        make(26, "Night out", film: "P800", cam: "disposable", ["pu": 40, "gr": 70, "co": 50, "ha": 35],
             "Dark, grainy, glowing lights", Color(red: 0.14, green: 0.12, blue: 0.16), Color(red: 0.86, green: 0.48, blue: 0.24)),
        // MiniDV: crisp 2000s video
        make(27, "Skate tape", film: "EKTAR", cam: "minidv", ["ed": 75, "pc": 30],
             "Crisp, punchy, sharp edges", Color(red: 0.18, green: 0.22, blue: 0.28), Color(red: 0.86, green: 0.62, blue: 0.30)),
        make(28, "Family video", film: "CHAI", cam: "minidv", ["ed": 45, "bl": 15],
             "Warm living-room video", Color(red: 0.50, green: 0.34, blue: 0.20), Color(red: 0.94, green: 0.78, blue: 0.56)),
        make(29, "Mall", film: "MATCHA", cam: "minidv", ["ed": 55, "fi": -15],
             "Cool, teal, fluorescent", Color(red: 0.24, green: 0.44, blue: 0.44), Color(red: 0.78, green: 0.90, blue: 0.86)),
        // VHS: soft, bleeding colour, tape lines
        make(30, "Home tape", film: "200T", cam: "vhs", ["gr": -100],
             "Soft home video", Color(red: 0.26, green: 0.36, blue: 0.44), Color(red: 0.80, green: 0.78, blue: 0.70)),
        make(31, "Rewind", film: "ROSEL", cam: "vhs", ["gr": -100, "ag": 40],
             "Worn tape, faded pink", Color(red: 0.56, green: 0.42, blue: 0.48), Color(red: 0.92, green: 0.80, blue: 0.80)),
        make(32, "Late night", film: "NOCTAR", cam: "vhs", ["gr": -100, "ha": 30],
             "Blue late-night tape", Color(red: 0.12, green: 0.14, blue: 0.36), Color(red: 0.62, green: 0.48, blue: 0.86)),
        // (8 Dec, Pulkit: "build this as a look, name it duluth", from his before/after picture) its colour is a table fitted
        // to that pair (grade_duluth, tools: fit_duluth.py; 3 levels of 255 off on average): cream walls and whites, teal sky,
        // deep green grass, warm trees. Heavy grain and orange halation as in the picture; 16mm's steadiness.
        make(33, "Duluth", film: "VERITA", cam: "16mm",
             ["gr": 70, "ha": 40, "df": 10, "wo": -60, "fl": -90, "du": -44],
             "Cream light, teal sky, heavy grain", Color(red: 0.36, green: 0.62, blue: 0.66), Color(red: 0.95, green: 0.90, blue: 0.74)),
        // (8 Dec, Pulkit: "build it as a look - call it Umbra", from his four cinema stills: car under the bridge, window,
        // hills, night street) its own grade (grade_umbra, tools/make_grade_umbra.py; no before/after, so made by hand and
        // checked against the stills: blacks 0.05, whites 0.79, contrast 0.61, colour 0.26): cream highlights leaning
        // yellow-green, warm skin and yellows kept rich, greens to yellow-green, blues deep and teal. Gentle halation and grain.
        make(34, "Umbra", film: "VERITA", cam: "16mm",
             ["gr": 20, "ha": 15, "df": 10, "wo": -60, "fl": -90, "du": -44],
             "Cream-green light, deep teal nights", Color(red: 0.20, green: 0.32, blue: 0.36), Color(red: 0.86, green: 0.86, blue: 0.70)),
    ]
    // (7 Dec, clean-up) the trial looks (Home movie A-C, Daydream A-C, Grey morning A-C) are gone; the picks live above
}


/// The vibes as cards, two across: its two colours, its name and a line about it. The one in use has an orange edge.
struct VibeGrid: View {
    let nowID: String
    var pick: (Vibe) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 16) {
            ForEach(Vibes.all) { v in
                let on = v.id.uuidString == nowID
                Button { pick(v) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 0) { v.colours[0]; v.colours[1] }
                            .frame(height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? R8.accent : Color.white.opacity(0.10), lineWidth: on ? 2 : 1))
                        Text(v.recipe.name).font(.subheadline.weight(.semibold)).foregroundStyle(on ? R8.accent : R8.text)
                        Text(v.about).font(.caption).foregroundStyle(R8.text.opacity(0.55)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("\(v.recipe.name). \(v.about)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: - (7 Dec, Pulkit: "can we import luts?" — "do it") the user's own LUTs.
// A .cube file is read on the phone, turned into the same 33-step colour table the looks' grades use (a 1089 x 33 strip,
// x = red + 33 x blue, y = green), and kept in the app's own folder. Only 3D .cube files; nothing leaves the phone.
struct UserLut: Codable, Identifiable, Equatable { var id: String; var name: String }

enum LutStore {
    enum Problem: LocalizedError {
        case notCube, tooBig, broken
        var errorDescription: String? {
            switch self {
            case .notCube: return "That file isn't a 3D .cube LUT."
            case .tooBig: return "That LUT is too large to use."
            case .broken: return "That LUT file looks broken."
            }
        }
    }
    static var dir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("LUTs", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func file(_ id: String) -> URL { dir.appendingPathComponent(id + ".png") }
    static func all() -> [UserLut] {
        guard let d = UserDefaults.standard.data(forKey: "luts"), let l = try? JSONDecoder().decode([UserLut].self, from: d) else { return [] }
        return l.filter { FileManager.default.fileExists(atPath: file($0.id).path) }
    }
    static func save(_ l: [UserLut]) { if let d = try? JSONEncoder().encode(l) { UserDefaults.standard.set(d, forKey: "luts") } }
    static func delete(_ id: String) {
        try? FileManager.default.removeItem(at: file(id))
        save(all().filter { $0.id != id })
    }

    /// reads a .cube file and keeps it; the name is the file's own, without ".cube"
    static func importCube(_ url: URL) throws -> UserLut {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size < 40_000_000 else { throw Problem.tooBig }
        // (10 Dec) a file kept in iCloud or another app is asked for properly, so one not yet on the phone is fetched first
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { data = try? Data(contentsOf: $0) }
        guard let data, let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .isoLatin1) else { throw Problem.broken }
        var n = 0, lo: [Float] = [0, 0, 0], hi: [Float] = [1, 1, 1]
        var vals: [Float] = []
        vals.reserveCapacity(65 * 65 * 65 * 3)
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let head = parts.first else { continue }
            switch head.uppercased() {
            case "LUT_3D_SIZE": n = Int(parts.dropFirst().first ?? "") ?? 0
            case "LUT_1D_SIZE": throw Problem.notCube
            case "DOMAIN_MIN": lo = parts.dropFirst().compactMap { Float($0) }
            case "DOMAIN_MAX": hi = parts.dropFirst().compactMap { Float($0) }
            case "TITLE", "LUT_3D_INPUT_RANGE", "LUT_1D_INPUT_RANGE": continue
            default:
                if parts.count >= 3, let r = Float(parts[0]), let g = Float(parts[1]), let b = Float(parts[2]) { vals += [r, g, b] }
            }
        }
        guard (2...256).contains(n) else { throw Problem.notCube }
        guard vals.count >= n * n * n * 3, lo.count == 3, hi.count == 3 else { throw Problem.broken }
        // the table, read at any point: red changes fastest in a .cube file
        func at(_ r: Int, _ g: Int, _ b: Int, _ c: Int) -> Float { vals[((b * n + g) * n + r) * 3 + c] }
        func look(_ x: Float, _ y: Float, _ z: Float) -> [Float] {
            let s = Float(n - 1)
            let fx = min(max(x, 0), 1) * s, fy = min(max(y, 0), 1) * s, fz = min(max(z, 0), 1) * s
            let x0 = Int(fx), y0 = Int(fy), z0 = Int(fz), x1 = min(x0 + 1, n - 1), y1 = min(y0 + 1, n - 1), z1 = min(z0 + 1, n - 1)
            let dx = fx - Float(x0), dy = fy - Float(y0), dz = fz - Float(z0)
            return (0..<3).map { c in
                let c00 = at(x0, y0, z0, c) * (1 - dx) + at(x1, y0, z0, c) * dx, c10 = at(x0, y1, z0, c) * (1 - dx) + at(x1, y1, z0, c) * dx
                let c01 = at(x0, y0, z1, c) * (1 - dx) + at(x1, y0, z1, c) * dx, c11 = at(x0, y1, z1, c) * (1 - dx) + at(x1, y1, z1, c) * dx
                return (c00 * (1 - dy) + c10 * dy) * (1 - dz) + (c01 * (1 - dy) + c11 * dy) * dz
            }
        }
        let N = 33, w = N * N
        var px = [UInt8](repeating: 255, count: w * N * 4)
        for g in 0..<N { for b in 0..<N { for r in 0..<N {
            let t = { (i: Int, k: Int) in (Float(i) / Float(N - 1) - lo[k]) / max(hi[k] - lo[k], 1e-6) }   // a 0-1 colour, inside the file's domain
            let o = look(t(r, 0), t(g, 1), t(b, 2))
            let p = (g * w + r + N * b) * 4
            for c in 0..<3 { px[p + c] = UInt8(min(max(o[c], 0), 1) * 255 + 0.5) }
        } } }
        guard let prov = CGDataProvider(data: Data(px) as CFData),
              let cg = CGImage(width: w, height: N, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: prov, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let png = UIImage(cgImage: cg).pngData() else { throw Problem.broken }
        // (10 Dec, Pulkit: "Luts gets added twice, if pressed twice") a LUT of the same name is kept once: the file added again
        // takes the place of the one already here
        let name = url.deletingPathExtension().lastPathComponent
        if let old = all().first(where: { $0.name == name }) {
            try png.write(to: file(old.id))
            return old
        }
        let lut = UserLut(id: UUID().uuidString, name: name)
        try png.write(to: file(lut.id))
        save(all() + [lut])
        return lut
    }
}

import Foundation

/// One film. Its colour table is baked from the web app's own film engine (some films there use spektrafilm tables by Andrea Volpato, CC BY-SA 4.0).
struct Film: Identifiable, Hashable {
    let id: String        // the stock, e.g. "200T"
    var name: String      // the name people see, e.g. "islands" (var since 8 Dec: real film names can be laid over it)
    let about: String     // one line, as on the web
    let family: String    // classic, latte, odd, bw
    /// each film's colour, baked from the web app's own engine
    var lut: String? { "web_" + (Films.pairB[id] ?? id) }
    /// black-and-white films: grain and dust stay grey
    var bw: Bool { family == "bw" }
    /// the film's own grain, from the web
    var grain: Float { Films.grain[id] ?? Films.grain[Films.pairB[id] ?? ""] ?? 0.45 }
    /// its little icon (Apple's SF Symbols), shown beside the name when the film is chosen (3 Dec, Pulkit's pick 1)
    var icon: String { Films.useIcons[id] ?? Films.useIcons[Films.pairB[id] ?? ""] ?? Films.icons[id] ?? Films.icons[Films.pairB[id] ?? ""] ?? "film" }
}

enum Films {
    // (5 Dec) one family for every film: sky, light, weather and growing things, with cups for the coffee films. The odd
    // ones went (a carrot, a beach umbrella, a party popper, a desk lamp, a person in a circle, a lightning bolt that read as flash).
    /// (12 Dec 14:13, Pulkit: "add icons like sun, moon etc to indicate when this stock should be used" — "Sure") each real
    /// film's sign says when it is made for, as its box does (its speed, daylight or tungsten): sun, a bright day (slow
    /// daylight films); cloud and sun, any daylight (400 speed daylight films); lamp, indoor lamps (tungsten films); moon,
    /// night (the fastest films). Our own looks with no real film behind them keep their icons below.
    static let useIcons: [String: String] = [
        "EKTAR": "sun.max", "GOLD": "sun.max", "C200": "sun.max", "VELVIA": "sun.max", "K64": "sun.max", "V50D": "sun.max",
        "100D": "sun.max", "PROVIA": "sun.max", "VERITA": "sun.max", "IWIDE": "sun.max",
        "P400": "cloud.sun", "ZEST": "cloud.sun", "50D": "cloud.sun", "P160": "cloud.sun", "400H": "cloud.sun", "SAGE": "cloud.sun",
        "C400D": "cloud.sun", "LPURPLE": "cloud.sun", "BW": "cloud.sun", "NOIRA": "cloud.sun",
        "200T": "lightbulb", "500T": "lightbulb", "ETERNA": "lightbulb", "X400": "cloud.sun",
        "NEON": "moon", "P800": "moon",
    ]
    static let icons: [String: String] = [
        "GULAL": "sunset",
        "200T": "water.waves", "50D": "cloud", "V50D": "sun.max.fill", "100D": "snowflake", "250D": "sunset", "500T": "tree",
        "K64": "sunrise", "VELVIA": "mountain.2", "400H": "drop", "P400": "building.columns", "GOLD": "sun.max",
        "EKTAR": "cup.and.saucer", "MOCHA": "mug", "CHAI": "cup.and.heat.waves", "MATCHA": "leaf", "ESPRESSO": "cloud.fog",
        "CORTADO": "cloud.sun", "BW": "camera.filters", "CINDRA": "sparkle", "SOLANE": "sun.horizon",
        "LAGRA": "shuffle", "ROSEL": "camera.macro", "NOCTAR": "moon", "UMBRIN": "hourglass", "RUBRA": "flame", "NOIRA": "moon.stars",
        "PEACH": "sun.haze", "NEON": "lightbulb.max", "SAGE": "laurel.leading", "ZEST": "sparkles",
        "P160": "wind", "P800": "fireplace", "C200": "bird", "X400": "tram", "VERITA": "sun.dust", "PROVIA": "sun.min",
        "IWIDE": "photo.on.rectangle", "C400D": "film", "ETERNA": "movieclapper", "LPURPLE": "paintpalette",
    ]
    /// every film ever made, kept in the code; the app shows only `all`
    static let everything: [Film] = web + PhoneFilms.films     // the web's films, then the iPhone's own (3 Dec)
    /// (8 Dec, Pulkit) "match the real film exactly": islands and laurel became the same film (Vision3 500T), and noctar and
    /// neon the same (CineStill 800T), so each pair is one film now. "Except coffee, remove all": our own looks with no
    /// real film behind them are taken off. All of them stay in the code; a choice saved on one of them moves to the film
    /// beside it here. To bring one back, take it out of this list.
    /// (12 Dec 18:20, Pulkit: "Portra and Velvia. Remove everything else except our own made stocks") the real films are
    /// rebuilt one by one, each checked before it comes back; until then only Portra 400 and Velvia 50 (rebuilt) stay, with
    /// our own: 1000island, latte, mocha, chai, matcha, espresso, cortado. Each entry points straight at a film that stays (one hop).
    static let replacedBy: [String: String] = [
        "NOCTAR": "P400",     // (9 Dec, Pulkit: "yes, name it 1000island. I want my same super 8") islands is its own film again
        "CINDRA": "P400", "SOLANE": "P400", "LAGRA": "P400", "UMBRIN": "P400", "RUBRA": "P400",
        "ROSEL": "P400", "PEACH": "P400", "GULAL": "P400",
        // (12 Dec 18:20) hidden until rebuilt
        "500T_B": "500T", "200T_B": "P400", "NEON": "500T",      // (12 Dec 19:02, Pulkit: "yes") Vision3 500T and 250D back, rebuilt
        "50D_B": "50D", "V50D": "50D", "VERITA": "50D", "ETERNA": "500T", "C400D": "50D",
        "P160": "P400", "P800": "P400", "P400_B": "P400", "400H": "P400", "SAGE": "P400", "C200": "P400", "IWIDE": "P400",
        "LPURPLE": "P400", "BW": "P400", "NOIRA": "P400",
        "100D": "VELVIA", "PROVIA": "VELVIA", "K64": "VELVIA", "K64_B": "VELVIA",
        "EKTAR_B": "P400", "GOLD": "P400", "ZEST": "P400",   // (12 Dec 18:21, Pulkit: "latte stays") latte (EKTAR) kept, under our own name
        // (13 Dec 08:45, Pulkit: "hide all the other filters, ours") our own films hidden too: only the real films stay
        // (Portra 400, Velvia 50, Vision3 250D and 500T). Hidden, not deleted: take a line out to bring a film back.
        // (13 Dec, Pulkit: "yes") Vision3 200T back as a real film (Kodak data on 2383, its own table): no longer hidden
        "EKTAR": "P400", "MOCHA": "P400", "CHAI": "P400", "MATCHA": "P400", "ESPRESSO": "P400", "CORTADO": "P400",
    ]
    /// (9 Dec, Pulkit: "keep the original names, Portra 400 etc. we'll change the names if there's an issue in future") each
    /// real film shows the name of the film it is matched to; our own names stay in the code. Set false to show ours again.
    static let realNames = true
    /// (11 Dec, Pulkit: "add your new filters right next to the existing so that I can a/b test them... it'll be
    /// porta400a/porta400b") each B film is the real-film version of the film it stands beside (its A): the film's own
    /// reference table, grain, softness and glow, matched to the film at Super 8's frame size. Key: the B, value: its A.
    /// (11 Dec) "V50D" stands for itself: a film that exists only as the real film (Vision3 50D), with no older A version
    /// (12 Dec 09:29, Pulkit: "our target is realism"; "yes" to greying it) the real films (Vision3, Portra, Ektar, Kodachrome)
    /// have a layer that stops halation, so off 16mm the renderer draws none for them (FilmRenderer, uHal) and the Halation
    /// slider is greyed out with a line saying so, instead of moving and doing nothing
    static func stopsHalation(_ id: String) -> Bool {
        let cam = UserDefaults.standard.string(forKey: "cam") ?? ""
        return cam != "16mm" && (pairB[id] != nil || (isReal(id) && ["super8", "reel"].contains(cam)))
    }
    /// (13 Dec night) a real film shown by its own name (Portra 400, Vision3 250D/500T/200T, Velvia, Superia): not hidden behind
    /// another, and made from its own real-film table
    static func isReal(_ id: String) -> Bool { realIDs.contains(id) }
    private static let realIDs: Set<String> = Set(realName.keys.filter { id in       // worked out once, safely from any thread
        replacedBy[id] == nil && pairB[id] == nil
            && Bundle.main.url(forResource: "sf_r16_" + FilmRenderer.r16Name(id), withExtension: "png") != nil
    })
    static let pairB: [String: String] = ["V50D": "V50D", "500T_B": "500T", "200T_B": "200T", "50D_B": "50D", "EKTAR_B": "EKTAR", "K64_B": "K64", "P400_B": "P400"]
    static let realName: [String: String] = [
        "200T": "Vision3 200T", "500T": "Vision3 500T", "V50D": "Vision3 50D", "50D": "Vision3 250D", "100D": "Ektachrome E100", "K64": "Kodachrome 64",
        "VELVIA": "Velvia 100", "400H": "Pro 400H", "P400": "Portra 400", "GOLD": "Gold 200",
        "BW": "HP5 Plus", "NOIRA": "Tri-X 400", "P160": "Pro 160NS", "C200": "C200", "X400": "Superia X-TRA 400", "VERITA": "Verita 200D",
        "IWIDE": "Instax Wide", "C400D": "CineStill 400D", "ETERNA": "Eterna 500", "LPURPLE": "LomoChrome Purple",
        "PROVIA": "Provia 100F", "ZEST": "UltraMax 400", "SAGE": "Superia 400", "NEON": "CineStill 800T", "P800": "Portra 800",
        "500T_B": "Vision3 500T", "200T_B": "1000island", "50D_B": "Vision3 250D", "K64_B": "Kodachrome 64", "P400_B": "Portra 400",   // (11 Dec) the A films left 8mm: no "B" needed
    ]
    static let all: [Film] = everything.filter { replacedBy[$0.id] == nil }.map { f in
        var g = f
        if realNames, let n = realName[f.id] { g.name = n }
        return g
    }
    /// (9 Dec) a film by the name a shot was saved with: today's name, or our own name from before real names ("latte")
    static func named(_ n: String) -> Film? {
        let k = n.lowercased()
        if let f = all.first(where: { $0.name.lowercased() == k }) { return f }
        guard let old = everything.first(where: { $0.name.lowercased() == k }), let i = index(of: old.id) else { return nil }
        return all[i]
    }
    /// where a film is in `all`, following a removed or merged film to the one that took its place
    static func index(of id: String) -> Int? {
        let to = replacedBy[id] ?? id
        return all.firstIndex { $0.id == to }
    }
    /// (5 Dec, Pulkit: "the spectrum should be uniformly built") the 13 films of the grid, in the order the film row and the
    /// store show them: cool, green, warm, pink-red, each from soft to bold, then black and white. Swiping along the row
    /// goes through the colours in turn. Films outside the grid follow, in their old order.
    static let gridOrder = ["P400", "VELVIA", "50D", "500T", "200T", "X400", "MATCHA", "CORTADO", "EKTAR", "MOCHA", "CHAI", "ESPRESSO"]   // (12 Dec 18:20) the films that stay   // (8 Dec) merged and removed films taken out; laurel and neon take the merged ones' places
    private static let ranks: [String: Int] = {
        var r: [String: Int] = [:]
        for (i, id) in gridOrder.enumerated() { r[id] = i }
        for (i, f) in all.enumerated() where r[f.id] == nil { r[f.id] = 100 + i }
        return r
    }()
    static func rank(_ id: String) -> Int { ranks[id] ?? 999 }
    static let web: [Film] = [
        Film(id: "200T", name: "islands", about: "Lamp film, fine grain. Night and indoors", family: "classic"),
        Film(id: "50D", name: "clario50", about: "Airy, pale and soft", family: "classic"),
        Film(id: "100D", name: "silvia200", about: "Cold silver-blue morning", family: "classic"),
        // (5 Dec, Pulkit: "remove velo, completely") velo (250D) is gone from the app. Its colour data stays, because dune and gulal are built on it.
        Film(id: "500T", name: "laurel", about: "Dark and moody. Green shadows", family: "classic"),
        Film(id: "K64", name: "crème", about: "Creamy and yellowed. Old home movies", family: "classic"),
        Film(id: "VELVIA", name: "verda", about: "Vivid greens and blues. Landscapes", family: "classic"),
        Film(id: "400H", name: "mina", about: "Cool, pale and minty", family: "classic"),
        Film(id: "P400", name: "temple", about: "Dusty earth. Terracotta", family: "classic"),
        Film(id: "GOLD", name: "sona", about: "Bright yellow gold. Sunny", family: "classic"),
        Film(id: "EKTAR", name: "latte", about: "Deep blacks, rich reds, amber leaves", family: "latte"),
        Film(id: "MOCHA", name: "mocha", about: "Latte, darker. Chocolate browns", family: "latte"),
        Film(id: "CHAI", name: "chai", about: "Bold, warm and golden", family: "latte"),
        Film(id: "MATCHA", name: "matcha", about: "Latte with a cool sky and teal shadows", family: "latte"),
        Film(id: "ESPRESSO", name: "espresso", about: "Deep wine red. Hard contrast", family: "latte"),
        Film(id: "CORTADO", name: "cortado", about: "Latte, milky and soft", family: "latte"),
        Film(id: "BW", name: "grafit", about: "Soft black and white", family: "bw"),
        Film(id: "CINDRA", name: "cindra", about: "Faded green. Soft and washed", family: "odd"),
        Film(id: "SOLANE", name: "solane", about: "Seventies sun. Faded and golden", family: "odd"),
        Film(id: "LAGRA", name: "lagra", about: "Cross-processed. Green and yellow", family: "odd"),
        Film(id: "ROSEL", name: "rosel", about: "Pink haze. Soft and expired", family: "odd"),
        Film(id: "NOCTAR", name: "noctar", about: "Blue night. Glowing lights", family: "odd"),
        Film(id: "UMBRIN", name: "umbrin", about: "Brown and white. Old album", family: "bw"),
        Film(id: "RUBRA", name: "rubra", about: "Loud colour. Deep reds and blues", family: "odd"),
        Film(id: "NOIRA", name: "noira", about: "Hard black and white, heavy grain", family: "bw"),
    ]
    static let grain: [String: Float] = ["V50D": 0.32, "50D": 0.32, "100D": 0.37, "200T": 0.48, "250D": 0.52, "500T": 0.56, "K64": 0.4, "VELVIA": 0.38, "400H": 0.58,
        "P400": 0.58, "GOLD": 0.5, "EKTAR": 0.4, "MOCHA": 0.4, "CHAI": 0.4, "MATCHA": 0.4, "ESPRESSO": 0.4, "CORTADO": 0.4, "BW": 0.53,
        "CINDRA": 0.6, "SOLANE": 0.5, "LAGRA": 0.46, "ROSEL": 0.55, "NOCTAR": 0.6, "UMBRIN": 0.55, "RUBRA": 0.4, "NOIRA": 1.05,
        "PEACH": 0.55, "NEON": 0.62, "SAGE": 0.58, "ZEST": 0.62,
        "P160": 0.42, "P800": 0.66, "C200": 0.55, "X400": 0.58, "VERITA": 0.48, "PROVIA": 0.36, "GULAL": 0.6,
        "IWIDE": 0.3, "C400D": 0.55, "ETERNA": 0.56, "LPURPLE": 0.6]
    static let families: [(String, String)] = [("all", "All"), ("classic", "Classic"), ("latte", "Latte"), ("odd", "Odd"), ("bw", "B&W")]
}

/// What the person has set, the same sliders as the web app.
/// "one" sliders go 0...1 (0 = off); "two" sliders go -1...1 (0 = the film's own amount).
/// (4 Dec, Pulkit) what the lens does to the picture before the film sees it. All off to start.
struct Lens: Equatable, Codable {
    var bend: Float = 0         // -1...1 above 0 lines curve outward, up to a fisheye; below 0 they curve inward
    var fringe: Float = 0       // 0...1 red and blue edges toward the corners
    var soft: Float = 0         // 0...1 sharp in the middle, soft toward the corners
    /// (4 Dec, later) a purple edge on bright things. An optional, so lens settings saved before it still load
    var purpleOpt: Float? = nil
    var purple: Float { get { purpleOpt ?? 0 } set { purpleOpt = newValue } }
    /// (8 Dec, Pulkit's reference clips) a star filter on bright points, and rainbow streaks of light through the glass;
    /// optionals, so lens settings saved before them still load
    var starOpt: Float? = nil
    var star: Float { get { starOpt ?? 0 } set { starOpt = newValue } }
    var prismOpt: Float? = nil
    var prism: Float { get { prismOpt ?? 0 } set { prismOpt = newValue } }
    /// (15 Dec, Pulkit's reference of a rainbow-rayed star filter: "can the stars have these effects?") which star filter:
    /// 0 a cross screen (fine lines scratched in glass: white rays), 1 a diffraction grating (each ray split into its colours).
    /// An optional, so saved looks still load
    var starKindOpt: Int? = nil
    var starKind: Int { get { starKindOpt ?? 0 } set { starKindOpt = newValue } }
    /// (15 Dec, Pulkit) the star filter's grid, as real ones are sold (lines about 2, 4 or 6 mm apart): 0 fine, 1 medium
    /// (what the star filter was before), 2 coarse. Finer lines bend light farther, so the rays reach farther and a
    /// rainbow ray's colours spread wider. An optional, so saved looks still load
    var starGridOpt: Int? = nil
    var starGrid: Int { get { starGridOpt ?? 1 } set { starGridOpt = newValue } }
    /// (10 Dec, Pulkit: "old glass - not needed on 8mm, can have it in 35mm") old, dirty, aged glass, 0...1 (web_glass.msl).
    /// Never set: the camera's own amount, which is half on 35mm and none on the others.
    var glassOpt: Float? = nil
    /// (14 Dec, Pulkit: "vintage lenses with a lot of character", "behave exactly like a real lens") the lens itself, ray traced
    /// from its real recipe (tools/lens, Lens.kinds): 0 the camera's own clean lens. An optional, so saved looks still load
    var kindOpt: Int? = nil
    // a choice no longer offered (Edge, Glow, parked 14 Dec) reads as Clean everywhere, in the picker and in the picture
    var kind: Int { get { let k = kindOpt ?? 0; return k < Lens.kinds.count ? k : 0 } set { kindOpt = newValue } }
    // (14 Dec, Pulkit: "we can build the glass ourselves") the house lenses, designed and traced from real glass (tools/lens)
    static let kinds: [(short: String, table: String)] = [("Clean", "")]   // (14 Dec 23:01, Pulkit: "remove Helios") Helios 44 out; its table stays on disk. A saved Helios choice falls back to Clean (the kind getter clamps)
    // (14 Dec, Pulkit: "let's go with your suggestion") the house lenses Edge and Glow are parked: on a phone, whose lens keeps
    // nearly everything in focus, their few-dot differences can't be seen. Their tables (sf_lens_edge*, sf_lens_glow*) and the
    // 1.5x view stay in place; adding ("Edge", "edge"), ("Glow", "glow") back here brings them back
    var glass: Float {
        get { glassOpt ?? (UserDefaults.standard.string(forKey: "cam") == "reel" ? 0.5 : 0) }
        set { glassOpt = newValue }
    }
}

struct Look: Equatable, Codable {
    var ev: Float = 0           // exposure in stops, -3...3 (slide on the right of the picture)
    var contrast: Float = 0     // -1...1 (slide on the left of the picture)
    // Look
    var diffusion: Float = 0    // one
    var bloom: Float = 0        // two
    var halation: Float = 0     // one
    var grain: Float = 0        // two
    var filter: Float = 0       // two: cool ... warm
    // Wear
    var corners: Float = 0      // two
    var flicker: Float = 0      // two
    var wobble: Float = 0       // two
    var dust: Float = 0         // two
    var smudge: Float = 0       // one
    // Extras
    var wear: Float = 0.5       // the pad, left to right: clean ... worn
    var glow: Float = 0         // the pad's slider (halation)
    var cyan: Float = 0         // colour head, -1...1 (minus is red)
    var magenta: Float = 0      // minus is green
    var yellow: Float = 0       // minus is blue
    var leak = true             // light leak as each clip starts
    var autoExposure = true

    var compare = false         // holding the picture: show it without the film
    /// the Lab tab (3 Dec): kept as an optional so looks saved before it still load
    var labOpt: Lab? = nil
    var lab: Lab { get { labOpt ?? Lab() } set { labOpt = newValue } }
    /// the Lens tab (4 Dec): an optional for the same reason
    var lensOpt: Lens? = nil
    var lens: Lens { get { lensOpt ?? Lens() } set { lensOpt = newValue } }
    /// The effects back to where they start (exposure and contrast stay).
    func resetEffects() -> Look { var l = Look(); l.ev = ev; l.contrast = contrast; l.leak = leak; l.autoExposure = autoExposure; return l }
}

/// The Lab tab (3 Dec, Pulkit: "simple point and shoot, but it can do serious stuff too"). Everything here starts off.
struct Lab: Equatable, Codable {
    var print = 0               // 0 the film's own print; 1...4 Lab.prints
    var push: Float = 0         // -1...1 = pull 2 stops ... push 2 stops
    var punch: Float = 0        // -1...1 colour punch (how strongly the film's colour layers act on each other)
    var age: Float = 0          // 0...1 expired film
    var bypass: Float = 0       // 0...1 bleach bypass
    var cross: Float = 0        // 0...1 cross process
    var rolloff: Float = 0      // 0...1 extra highlight roll-off
    var border = false          // the film gate: a rough black edge with round corners (the name stays so saved looks load)
    var edge: Float = 0         // 0...1 VHS edge outline (3 Dec)
    var smear: Float = 0        // 0...1 VHS colour smear (3 Dec)
    var grainSize: Float = 0    // -1...1 fine ... chunky (10 Dec)
    var grainKind = 0           // 0 the film's own, 1 fine, 2 chunky, 3 16mm scan (10 Dec, Lab.grains)
    var mistKind = 1            // (14 Dec) the mist filter's type, Lab.mists; Mist (Look.diffusion) is its strength
    // (14 Dec, Pulkit picked "b") the lab's print timing, -1...1 each: brightness (all three printer lights, 12 points, one
    // stop, either way), warmth (blue light up and red down, 6 points each) and tint (green light, 8 points); real films only
    var prBright: Float = 0, prWarm: Float = 0, prTint: Float = 0
    // (11 Dec, Pulkit: "none of the tubelights give off green colour, what am I missing?") colour for the dark parts and
    // for the bright parts separately, as film and a colourist do: green shade, cream lights. Colour: -1...1 round the
    // colour circle (0 green, left warm, right cool); strength 0...1, 0 is off.
    var shHue: Float = 0
    var shAmt: Float = 0
    var liHue: Float = 0
    var liAmt: Float = 0
    // (11 Dec, Pulkit: "would love to see this") Kodak: 500T is rated "Daylight 320 (with KODAK WRATTEN Gelatin Filter No. 85)".
    // true: the 85 filter is left off, so daylight on lamp-balanced (tungsten) film comes out blue
    var no85 = true             // (14 Dec, Pulkit: "yeah") off to start: a lamp film as made, for lamp light; on for daylight
    // (13 Dec, Pulkit: "make the photo editor as rich as possible") a scan's own tone and colour, set after the film, as a
    // lab's scanner operator would: highlights, shadows, whites, blacks (-1...1), saturation and vibrance (-1...1)
    var hi: Float = 0, sh: Float = 0, wh: Float = 0, bl: Float = 0, sat: Float = 0, vib: Float = 0
    // (13 Dec, Pulkit: "yes") flashing: an even dose of light given to the film before the scene, 0...1 = 0...18% of middle grey
    // (real film tables only). Lifts and muddies the shadows as the film and its print really do.
    var flash: Float = 0
    init() {}
    /// reads older saved looks too: anything missing keeps its starting value
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        print = try c.decodeIfPresent(Int.self, forKey: .print) ?? 0
        push = try c.decodeIfPresent(Float.self, forKey: .push) ?? 0
        punch = try c.decodeIfPresent(Float.self, forKey: .punch) ?? 0
        age = try c.decodeIfPresent(Float.self, forKey: .age) ?? 0
        bypass = try c.decodeIfPresent(Float.self, forKey: .bypass) ?? 0
        cross = try c.decodeIfPresent(Float.self, forKey: .cross) ?? 0
        rolloff = try c.decodeIfPresent(Float.self, forKey: .rolloff) ?? 0
        border = try c.decodeIfPresent(Bool.self, forKey: .border) ?? false
        edge = try c.decodeIfPresent(Float.self, forKey: .edge) ?? 0
        smear = try c.decodeIfPresent(Float.self, forKey: .smear) ?? 0
        grainSize = try c.decodeIfPresent(Float.self, forKey: .grainSize) ?? 0
        grainKind = try c.decodeIfPresent(Int.self, forKey: .grainKind) ?? 0
        mistKind = try c.decodeIfPresent(Int.self, forKey: .mistKind) ?? 1
        prBright = try c.decodeIfPresent(Float.self, forKey: .prBright) ?? 0
        prWarm = try c.decodeIfPresent(Float.self, forKey: .prWarm) ?? 0
        prTint = try c.decodeIfPresent(Float.self, forKey: .prTint) ?? 0
        shHue = try c.decodeIfPresent(Float.self, forKey: .shHue) ?? 0
        shAmt = try c.decodeIfPresent(Float.self, forKey: .shAmt) ?? 0
        liHue = try c.decodeIfPresent(Float.self, forKey: .liHue) ?? 0
        liAmt = try c.decodeIfPresent(Float.self, forKey: .liAmt) ?? 0
        no85 = try c.decodeIfPresent(Bool.self, forKey: .no85) ?? true
        hi = try c.decodeIfPresent(Float.self, forKey: .hi) ?? 0
        sh = try c.decodeIfPresent(Float.self, forKey: .sh) ?? 0
        wh = try c.decodeIfPresent(Float.self, forKey: .wh) ?? 0
        bl = try c.decodeIfPresent(Float.self, forKey: .bl) ?? 0
        sat = try c.decodeIfPresent(Float.self, forKey: .sat) ?? 0
        vib = try c.decodeIfPresent(Float.self, forKey: .vib) ?? 0
        flash = try c.decodeIfPresent(Float.self, forKey: .flash) ?? 0
    }
    /// (10 Dec) the kinds of grain
    static let grains: [(short: String, about: String)] = [
        ("Original", "The grain this film comes with"),
        ("Fine", "Small and grey, like slow film"),
        ("Chunky", "Big and colourful, like fast film"),
        // (10 Dec, Pulkit: "16mm grain looks fake", "remove the 16mm pills") the 16mm scan grain is no longer a choice here;
        // the 16mm camera keeps its own
    ]
    /// (14 Dec, Pulkit: "do it") the four kinds of mist filter spektrafilm models (model/diffusion.py), in its order; the
    /// families' own numbers are in sf_diffusion.json (tools/sf/diffusion/mk_diffusion.py)
    static let mists: [(short: String, about: String, key: String)] = [
        ("Light", "Barely there, keeps detail", "glimmerglass"),
        ("Punchy", "Tight glow round lights, deep blacks", "black_pro_mist"),
        ("Hazy", "Soft pastel haze, broad glow", "pro_mist"),
        ("Dreamy", "Wide warm glow over the frame", "cinebloom"),
    ]
    /// print films and papers from spektrafilm (tables CC BY-SA 4.0, Andrea Volpato)
    static let prints: [(short: String, about: String, tag: String)] = [
        ("Original", "The print this film is made with", ""),     // (10 Dec, Pulkit: "what is own?") was "Own"
        ("Cinema", "Cinema print film, deep and rich", "c"),
        ("Premier", "A richer cinema print", "cp"),
        ("Soft", "Soft paper, kind to skin", "sp"),
        ("Bright", "Bright, clean paper", "bp"),
        ("Deep", "Deep reds, dark and moody", "ue"),       // (10 Dec, Pulkit picked "d" of four new papers)
        // (16 Dec, Pulkit: "yes") not a print: the negative read by a lab scanner, as most Portra is seen today. Its blacks
        // sit where real unedited Portra 400 lab scans sit (tools/scan/mk_scan.py). Only films with their own scan table.
        ("Scan", "Read by a lab scanner: softer, lifted blacks", "sc"),
    ]
    static let scanFilms: Set<String> = ["P400"]     // keyed by the 16mm table's name
    /// (13 Dec, Pulkit: "yeah" to hiding Soft on Portra) prints that would show the very same picture as Original, left out
    /// of the list: Portra is made on Portra Endura (Soft), Vision3 on the 2383 (Cinema). Keyed by the 16mm table's name.
    static let samePrint: [String: Set<Int>] = ["P400": [3], "250D": [1], "500T": [1], "200T": [1], "X400": [4]]   // (13 Dec) Superia is made on Crystal Archive (Bright)
    /// which real negative each film is printed from (films not listed have no print choice)
    static let negative: [String: String] = [
        "50D": "50D", "200T": "200T", "250D": "250D", "500T": "500T", "400H": "400H", "P400": "P400", "GOLD": "GOLD", "EKTAR": "EKTAR",
        "MOCHA": "EKTAR", "CHAI": "EKTAR", "MATCHA": "EKTAR", "ESPRESSO": "EKTAR", "CORTADO": "EKTAR",
        "PEACH": "P400", "SAGE": "400H", "ZEST": "GOLD", "P160": "P160", "P800": "P800", "C200": "C200", "VERITA": "VERITA", "X400": "X400",
    ]
}

/// (10 Dec, Pulkit: "save that as a preset for that sequence... (a) (b) (c)... edited and resaved") three presets for each
/// camera and film pair: the sliders as they stood when saved. Kept by the pair's name ("super8.500T").
enum PresetStore {
    static let letters = ["A", "B", "C"]
    static func load(_ key: String) -> [Look?] {
        guard !key.isEmpty, let d = UserDefaults.standard.data(forKey: "presets." + key),
              let l = try? JSONDecoder().decode([Look?].self, from: d), l.count == letters.count else { return letters.map { _ in nil } }
        return l
    }
    static func save(_ l: [Look?], _ key: String) {
        guard !key.isEmpty, let d = try? JSONEncoder().encode(l) else { return }
        UserDefaults.standard.set(d, forKey: "presets." + key)
    }
    /// a look as a preset keeps it: the sliders only. Light leak and auto exposure are the camera's switches, not the look's;
    /// and a part never touched reads the same as one put back to its start, so "changed" means a slider really moved.
    static func norm(_ l: Look) -> Look {
        var n = l
        n.compare = false; n.leak = true; n.autoExposure = true
        n.labOpt = n.lab
        var le = n.lens; le.purpleOpt = le.purple; le.starOpt = le.star; le.prismOpt = le.prism; n.lensOpt = le
        return n
    }
}

/// A slider row, as on the web: its label, where it lives and what kind it is.
struct Rul: Identifiable {
    enum Kind { case one, two, temp }
    let id: String
    let label: String
    let key: WritableKeyPath<Look, Float>
    let kind: Kind
    static let look: [Rul] = [
        Rul(id: "diff", label: "Diffusion", key: \.diffusion, kind: .one),
        Rul(id: "bloom", label: "Bloom", key: \.bloom, kind: .two),
        Rul(id: "hal", label: "Halation", key: \.halation, kind: .one),
        Rul(id: "grain", label: "Grain", key: \.grain, kind: .two),
        Rul(id: "filter", label: "Colour filter", key: \.filter, kind: .temp),
    ]
    static let wear: [Rul] = [
        Rul(id: "corners", label: "Dark corners", key: \.corners, kind: .two),
        Rul(id: "flicker", label: "Flicker", key: \.flicker, kind: .two),
        Rul(id: "wobble", label: "Wobble", key: \.wobble, kind: .two),
        Rul(id: "dust", label: "Dust and hairs", key: \.dust, kind: .two),
        Rul(id: "smudge", label: "Lens smudge", key: \.smudge, kind: .one),
    ]
}

/// (10 Dec) one Undo step in settings: the sliders as they were, and the film you were on when the step was a film change
struct UndoStep { var look: Look; var film: String? }

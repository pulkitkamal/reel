import Foundation

/// One film. Its colour table is baked from the web app's own film engine (some films there use spektrafilm tables by Andrea Volpato, CC BY-SA 4.0).
struct Film: Identifiable, Hashable {
    let id: String        // the stock, e.g. "200T"
    let name: String      // the name people see, e.g. "islands"
    let about: String     // one line, as on the web
    let family: String    // classic, latte, odd, bw
    /// each film's colour, baked from the web app's own engine
    var lut: String? { "web_" + id }
    /// black-and-white films: grain and dust stay grey
    var bw: Bool { family == "bw" }
    /// the film's own grain, from the web
    var grain: Float { Films.grain[id] ?? 0.45 }
    /// its little icon (Apple's SF Symbols), shown beside the name when the film is chosen (3 Dec, Pulkit's pick 1)
    var icon: String { Films.icons[id] ?? "film" }
}

enum Films {
    static let icons: [String: String] = [
        "200T": "beach.umbrella", "50D": "cloud", "100D": "snowflake", "250D": "sunset", "500T": "tree",
        "K64": "house", "VELVIA": "mountain.2", "400H": "drop", "P400": "building.columns", "GOLD": "sun.max",
        "EKTAR": "cup.and.saucer", "MOCHA": "mug", "CHAI": "cup.and.heat.waves", "MATCHA": "leaf", "ESPRESSO": "bolt",
        "CORTADO": "drop.halffull", "BW": "circle.lefthalf.filled", "CINDRA": "diamond", "SOLANE": "sun.horizon",
        "LAGRA": "flask", "ROSEL": "camera.macro", "NOCTAR": "moon", "UMBRIN": "photo", "RUBRA": "flame", "NOIRA": "moon.stars",
        "PEACH": "sun.haze", "NEON": "lightbulb.max", "SAGE": "laurel.leading", "ZEST": "party.popper", "ASH": "smoke", "INK": "pencil.tip",
    ]
    static let all: [Film] = web + PhoneFilms.films     // the web's films, then the iPhone's own six (3 Dec)
    static let web: [Film] = [
        Film(id: "200T", name: "islands", about: "Teal shadows, warm light", family: "classic"),
        Film(id: "50D", name: "clario50", about: "Airy, pale and soft", family: "classic"),
        Film(id: "100D", name: "silvia200", about: "Cold silver-blue morning", family: "classic"),
        Film(id: "250D", name: "velo", about: "Low sun. Amber and deep", family: "classic"),
        Film(id: "500T", name: "laurel", about: "Dark and moody. Green shadows", family: "classic"),
        Film(id: "K64", name: "crème", about: "Creamy and yellowed. Old home movies", family: "classic"),
        Film(id: "VELVIA", name: "verda", about: "Deep greens and blues. Landscapes", family: "classic"),
        Film(id: "400H", name: "mina", about: "Mint and pale", family: "classic"),
        Film(id: "P400", name: "temple", about: "Dusty earth. Terracotta", family: "classic"),
        Film(id: "GOLD", name: "sona", about: "Bright yellow gold. Sunny", family: "classic"),
        Film(id: "EKTAR", name: "latte", about: "Deep blacks, rich reds, amber leaves", family: "latte"),
        Film(id: "MOCHA", name: "mocha", about: "Latte, darker. Chocolate browns", family: "latte"),
        Film(id: "CHAI", name: "chai", about: "Latte, warm and golden", family: "latte"),
        Film(id: "MATCHA", name: "matcha", about: "Latte with a cool sky and teal shadows", family: "latte"),
        Film(id: "ESPRESSO", name: "espresso", about: "Latte, almost colourless. Deep blacks", family: "latte"),
        Film(id: "CORTADO", name: "cortado", about: "Latte, milky and soft", family: "latte"),
        Film(id: "BW", name: "grafit", about: "Black and white", family: "bw"),
        Film(id: "CINDRA", name: "cindra", about: "Silver and hard. Drained colour", family: "odd"),
        Film(id: "SOLANE", name: "solane", about: "Seventies sun. Faded and golden", family: "odd"),
        Film(id: "LAGRA", name: "lagra", about: "Cross-processed. Teal and yellow", family: "odd"),
        Film(id: "ROSEL", name: "rosel", about: "Pink haze. Soft and expired", family: "odd"),
        Film(id: "NOCTAR", name: "noctar", about: "Blue night. Glowing lights", family: "odd"),
        Film(id: "UMBRIN", name: "umbrin", about: "Brown and white. Old album", family: "bw"),
        Film(id: "RUBRA", name: "rubra", about: "Loud colour. Deep reds and blues", family: "odd"),
        Film(id: "NOIRA", name: "noira", about: "Hard black and white. Heavy grain", family: "bw"),
    ]
    static let grain: [String: Float] = ["50D": 0.32, "100D": 0.37, "200T": 0.48, "250D": 0.52, "500T": 0.56, "K64": 0.4, "VELVIA": 0.38, "400H": 0.58,
        "P400": 0.58, "GOLD": 0.5, "EKTAR": 0.4, "MOCHA": 0.4, "CHAI": 0.4, "MATCHA": 0.4, "ESPRESSO": 0.4, "CORTADO": 0.4, "BW": 0.53,
        "CINDRA": 0.6, "SOLANE": 0.5, "LAGRA": 0.46, "ROSEL": 0.55, "NOCTAR": 0.6, "UMBRIN": 0.55, "RUBRA": 0.4, "NOIRA": 1.05,
        "PEACH": 0.55, "NEON": 0.62, "SAGE": 0.58, "ZEST": 0.62, "ASH": 0.9, "INK": 0.72]
    static let families: [(String, String)] = [("all", "All"), ("classic", "Classic"), ("latte", "Latte"), ("odd", "Odd"), ("bw", "B&W")]
}

/// What the person has set, the same sliders as the web app.
/// "one" sliders go 0...1 (0 = off); "two" sliders go -1...1 (0 = the film's own amount).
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
    static let effectKeys: [WritableKeyPath<Look, Float>] = [\.cyan, \.magenta, \.yellow, \.diffusion, \.bloom, \.halation, \.grain, \.filter, \.corners, \.flicker, \.wobble, \.dust, \.smudge]
    /// The effects back to where they start (exposure and contrast stay).
    func resetEffects() -> Look { var l = Look(); l.ev = ev; l.contrast = contrast; l.leak = leak; l.autoExposure = autoExposure; return l }
    /// The pad moves five wear effects together.
    mutating func setWear(_ w: Float) { wear = w; let v = (w - 0.5) * 2; grain = v; dust = v; flicker = v; wobble = v; corners = v }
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

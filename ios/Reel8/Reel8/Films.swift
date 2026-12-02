import Foundation

/// One film. Colour tables come from spektrafilm (Andrea Volpato, CC BY-SA 4.0).
struct Film: Identifiable, Hashable {
    let id: String        // the stock, e.g. "200T"
    let name: String      // the name people see, e.g. "islands"
    let about: String     // one line, as on the web
    let family: String    // classic, latte, odd, bw
    var lut: String? { id == "BW" ? nil : "lut_" + id }
    var bw: Bool { id == "BW" }
    var still: String { "still_" + id }
}

enum Films {
    static let all: [Film] = [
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
        Film(id: "BW", name: "grafit", about: "Black and white", family: "bw"),
    ]
    static let families: [(String, String)] = [("all", "All"), ("latte", "Latte"), ("classic", "Classic"), ("bw", "B&W")]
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
    var leak = true             // light leak as each clip starts
    var autoExposure = true

    var compare = false         // holding the picture: show it without the film
    static let effectKeys: [WritableKeyPath<Look, Float>] = [\.diffusion, \.bloom, \.halation, \.grain, \.filter, \.corners, \.flicker, \.wobble, \.dust, \.smudge]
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

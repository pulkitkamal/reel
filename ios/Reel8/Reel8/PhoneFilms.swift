import Foundation

/// Four films in the spirit of well-known stocks (3 Dec), on the iPhone only for now (Pulkit: no web app changes yet).
/// Each borrows one of the existing colour tables or base films and adds its own character, the same way the latte
/// family is made. Tuned by rendering the web engine on a test scene and comparing each with the film it starts from.
/// Names are our own; the stocks they recall are named only in the description.
enum PhoneFilms {
    static let films: [Film] = [
        Film(id: "PEACH", name: "peach", about: "Soft and peachy, kind to skin", family: "classic"),
        Film(id: "NEON", name: "neon", about: "Cool night, red glow round every light", family: "classic"),
        Film(id: "SAGE", name: "sage", about: "Everyday snaps, green in the shadows", family: "classic"),
        Film(id: "ZEST", name: "zest", about: "Cheap, punchy and warm", family: "classic"),
        // five more made straight from spektrafilm's measured films (3 Dec, Lab): each its own table, nothing added on top
        Film(id: "P160", name: "linen", about: "Fine and gentle, true skin", family: "classic"),
        Film(id: "P800", name: "ember", about: "Warm low light, at home at night", family: "classic"),
        Film(id: "C200", name: "kiwi", about: "Everyday snaps, fresh greens", family: "classic"),
        // (13 Dec, Pulkit: "yes pls") Fujifilm Superia X-TRA 400 as a real film: Fuji's data on Fuji Crystal Archive paper, its own table
        Film(id: "X400", name: "superia", about: "Everyday Fuji film. Punchy, teal shadows", family: "classic"),
        Film(id: "VERITA", name: "dune", about: "Clean cinema daylight", family: "classic"),
        Film(id: "PROVIA", name: "clara", about: "Clear slide film, true blue skies", family: "classic"),
        // (4 Dec) made from Pulkit's own Lightroom edit of a dusk photo (16 Mar 2019): the recipe was read from the photo's
        // saved settings and fitted to its edited preview. Warm and a little dark, a violet-pink cast in the bright parts
        // (his highlight tone: hue 278), yellow-green in the shadows (hue 94), colour pulled back, grain.
        Film(id: "GULAL", name: "gulal", about: "Pink dusk skies, olive shadows. From your own edit", family: "odd"),
        // (10 Dec, Pulkit: "more colour profiles... via our sources"; "okay with your reco") four films made straight from
        // Fotufilm's measured profiles (CC BY-SA, credited in Settings; not sold as a paid pack): each its own table,
        // nothing added on top. The table is made so the app's half-stop-down start and its lift of the bright end give
        // back Fotufilm's own exposure.
        Film(id: "IWIDE", name: "wide", about: "Instant film, the wide kind: soft, creamy, pale shadows", family: "classic"),
        Film(id: "C400D", name: "halo", about: "Cinema film for daylight, with a red glow round lights", family: "classic"),
        Film(id: "ETERNA", name: "reel", about: "Soft, low-contrast cinema film", family: "classic"),
        Film(id: "LPURPLE", name: "violet", about: "Greens turn purple. A film for play", family: "odd"),
        // (11 Dec) the B films: the real-film version of the film each stands beside (Films.pairB), to compare A against B
        Film(id: "500T_B", name: "laurel b", about: "Vision3 500T as real film. Compare with A", family: "classic"),
        Film(id: "200T_B", name: "islands b", about: "Vision3 200T as real film. Compare with A", family: "classic"),
        Film(id: "50D_B", name: "meadow b", about: "Vision3 250D as real film. Compare with A", family: "classic"),
        Film(id: "EKTAR_B", name: "ektar b", about: "Ektar 100 as real film. Compare with A", family: "classic"),
        Film(id: "K64_B", name: "kodachrome b", about: "Kodachrome 64 as real film. Compare with A", family: "classic"),
        // (11 Dec, Pulkit: "yes") the true Vision3 50D, real film only
        Film(id: "V50D", name: "noon", about: "Vision3 50D. Finest grain, clean daylight", family: "classic"),
        Film(id: "P400_B", name: "portra b", about: "Portra 400 as real film. Compare with A", family: "classic"),
    ]

    private static func like(_ k: String, lut: String?, sf: Bool, grain: Float, hal: Float, bloom: Float,
                             k2: Float? = nil, black: [Float]? = nil, white: [Float]? = nil) -> WebStock {
        let b = WebData.stocks[k]!
        return WebStock(wb: b.wb, gam: b.gam, kc: b.kc, black: black ?? b.black, white: white ?? b.white, tone: b.tone,
                        sat: b.sat, k: k2 ?? b.k, gain: b.gain, off: b.off, sh: b.sh, hd: b.hd, grain: grain, hal: hal, bloom: bloom,
                        bw: b.bw, sf: sf, lut: lut)
    }
    /// the films defined here, plus each B film (Films.pairB) carrying its A's own settings
    static let stocks: [String: WebStock] = {
        var all: [String: WebStock] = stocksOwn
        for (b, a) in Films.pairB { if let st = WebData.stocks[a] { all[b] = st } }
        return all
    }()
    private static let stocksOwn: [String: WebStock] = [
        "V50D": like("50D", lut: "50D", sf: true, grain: 0.32, hal: 3.0, bloom: 0.1),
        "PEACH": like("P400", lut: "P400", sf: true, grain: 0.55, hal: 4.4, bloom: 0.13),
        "NEON": like("500T", lut: nil, sf: false, grain: 0.62, hal: 9.5, bloom: 0.2),
        "SAGE": like("400H", lut: "400H", sf: true, grain: 0.58, hal: 4.6, bloom: 0.13),
        "ZEST": like("GOLD", lut: "GOLD", sf: true, grain: 0.62, hal: 4.8, bloom: 0.13),
        "P160": like("P400", lut: "pr_P160", sf: true, grain: 0.42, hal: 4.4, bloom: 0.12),
        "P800": like("P400", lut: "pr_P800", sf: true, grain: 0.66, hal: 4.8, bloom: 0.14),
        "C200": like("400H", lut: "pr_C200", sf: true, grain: 0.55, hal: 4.2, bloom: 0.12),
        "X400": like("400H", lut: nil, sf: true, grain: 0.58, hal: 4.4, bloom: 0.13),     // (13 Dec) colour comes from its 16mm table; grain as Pro 400H (Fuji: RMS 4 for both)
        "VERITA": like("250D", lut: "pr_VERITA", sf: true, grain: 0.48, hal: 4.6, bloom: 0.12),
        "PROVIA": like("VELVIA", lut: "pr_PROVIA", sf: true, grain: 0.36, hal: 2.6, bloom: 0.07),
        "GULAL": like("250D", lut: nil, sf: false, grain: 0.6, hal: 4.2, bloom: 0.12),
        "IWIDE": like("P400", lut: "fx_IWIDE", sf: true, grain: 0.3, hal: 3.6, bloom: 0.14),
        "C400D": like("P400", lut: "fx_C400D", sf: true, grain: 0.55, hal: 8.5, bloom: 0.16),
        "ETERNA": like("P400", lut: "fx_ETERNA", sf: true, grain: 0.56, hal: 4.6, bloom: 0.12),
        "LPURPLE": like("P400", lut: "fx_LPURPLE", sf: true, grain: 0.6, hal: 4.4, bloom: 0.12),
    ]
    // ch is [contrast, saturation, pivot], as the web's charU
    static let char: [String: WebChar] = {
        var all: [String: WebChar] = charOwn
        for b in Films.pairB.keys { all[b] = plain }
        return all
    }()
    private static let charOwn: [String: WebChar] = [
        "PEACH": WebChar(m0: [1.09, 0.02, -0.01], m1: [0.02, 0.93, 0.04], m2: [0.01, 0.04, 0.88], shT: [0.025, 0.0, 0.035], hiT: [0.085, 0.03, 0.05], ch: [0.76, 0.95, 0.42]),   // pushed from temple (3 Dec): peachy-pink highlights, mauve shadows, soft
        "NEON": WebChar(m0: [1.0, 0.02, 0.0], m1: [0.0, 1.0, 0.02], m2: [0.0, 0.04, 1.04], shT: [-0.03, 0.01, 0.04], hiT: [0.02, 0.01, -0.01], ch: [1.15, 0.9, 0.45]),
        "SAGE": WebChar(m0: [0.95, 0.05, 0.0], m1: [0.0, 1.08, 0.0], m2: [0.0, 0.07, 0.97], shT: [-0.03, 0.06, 0.015], hiT: [0.01, 0.022, 0.004], ch: [1.06, 1.06, 0.46]),
        "ZEST": WebChar(m0: [1.08, 0.04, -0.02], m1: [0.04, 1.0, -0.02], m2: [-0.02, 0.02, 0.84], shT: [0.02, 0.008, -0.02], hiT: [0.05, 0.04, -0.02], ch: [1.14, 1.25, 0.46]),
        "P160": plain, "P800": plain, "C200": plain, "X400": plain, "VERITA": plain, "PROVIA": plain,
        "IWIDE": plain, "C400D": plain, "ETERNA": plain, "LPURPLE": plain,
        "GULAL": WebChar(m0: [0.97, 0.02, -0.01], m1: [0.01, 0.9, 0.0], m2: [0.0, 0.01, 0.78], shT: [0.045, 0.05, 0.0], hiT: [0.15, -0.11, 0.13], ch: [1.2, 0.74, 0.5]),
    ]
    /// no tuning on top of the table: the film's own colour as spektrafilm prints it
    static let plain = WebChar(m0: [1, 0, 0], m1: [0, 1, 0], m2: [0, 0, 1], shT: [0, 0, 0], hiT: [0, 0, 0], ch: [1, 1, 0.5])
    static let halfit: [String: Float] = ["PEACH": 0.85, "NEON": 2.0, "SAGE": 1.11, "ZEST": 0.85]
    /// glow a film has of its own, added to the Glow slider: the red halos round lights are what CineStill is known for
    static let ownGlow: [String: Float] = ["NEON": 1.4]
    /// (8 Dec, Pulkit set mina by hand on Reel 8 and asked for it as mina's default, picked "only its colour") a film's own
    /// colour settings, under the sliders: the sliders start at 0 and move from here. Keys as in RecipeCode, in hundredths.
    /// Only colour: diffusion, halation, dust, flicker and wobble stay with the camera.
    static let ownColour: [String: [String: Int]] = [
        "400H": ["cy": 72, "ma": 52, "ye": 13, "fi": -59, "pc": 62],     // mina
    ]
}

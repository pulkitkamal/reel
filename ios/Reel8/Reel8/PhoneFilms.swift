import Foundation

/// Six films in the spirit of well-known stocks (3 Dec), on the iPhone only for now (Pulkit: no web app changes yet).
/// Each borrows one of the existing colour tables or base films and adds its own character, the same way the latte
/// family is made. Tuned by rendering the web engine on a test scene and comparing each with the film it starts from.
/// Names are our own; the stocks they recall are named only in the description.
enum PhoneFilms {
    static let films: [Film] = [
        Film(id: "PEACH", name: "peach", about: "Soft and warm, kind to skin. In the spirit of Portra 400", family: "classic"),
        Film(id: "NEON", name: "neon", about: "Cool night, red glow round every light. In the spirit of CineStill 800T", family: "classic"),
        Film(id: "SAGE", name: "sage", about: "Everyday snaps, green in the shadows. In the spirit of Superia 400", family: "classic"),
        Film(id: "ZEST", name: "zest", about: "Cheap, punchy and warm. In the spirit of Ultramax 400", family: "classic"),
        Film(id: "ASH", name: "ash", about: "Soft black and white, lots of grain. In the spirit of HP5", family: "bw"),
        Film(id: "INK", name: "ink", about: "Hard black and white, deep blacks. In the spirit of Tri-X", family: "bw"),
    ]

    private static func like(_ k: String, lut: String?, sf: Bool, grain: Float, hal: Float, bloom: Float,
                             k2: Float? = nil, black: [Float]? = nil, white: [Float]? = nil) -> WebStock {
        let b = WebData.stocks[k]!
        return WebStock(wb: b.wb, gam: b.gam, kc: b.kc, black: black ?? b.black, white: white ?? b.white, tone: b.tone,
                        sat: b.sat, k: k2 ?? b.k, gain: b.gain, off: b.off, sh: b.sh, hd: b.hd, grain: grain, hal: hal, bloom: bloom,
                        bw: b.bw, sf: sf, lut: lut)
    }
    static let stocks: [String: WebStock] = [
        "PEACH": like("P400", lut: "P400", sf: true, grain: 0.55, hal: 4.4, bloom: 0.13),
        "NEON": like("500T", lut: nil, sf: false, grain: 0.62, hal: 9.5, bloom: 0.2),
        "SAGE": like("400H", lut: "400H", sf: true, grain: 0.58, hal: 4.6, bloom: 0.13),
        "ZEST": like("GOLD", lut: "GOLD", sf: true, grain: 0.62, hal: 4.8, bloom: 0.13),
        "ASH": like("B&W", lut: nil, sf: false, grain: 0.9, hal: 3.0, bloom: 0.11, k2: 4.6, black: [0.045, 0.045, 0.045], white: [0.94, 0.94, 0.94]),
        "INK": like("B&W", lut: nil, sf: false, grain: 0.72, hal: 2.6, bloom: 0.1, k2: 8.4, black: [0.006, 0.006, 0.006], white: [0.97, 0.97, 0.97]),
    ]
    // ch is [contrast, saturation, pivot], as the web's charU
    static let char: [String: WebChar] = [
        "PEACH": WebChar(m0: [1.04, 0.03, -0.01], m1: [0.03, 0.96, 0.01], m2: [0.01, 0.03, 0.88], shT: [0.025, 0.015, 0.002], hiT: [0.055, 0.032, 0.006], ch: [0.88, 0.92, 0.45]),
        "NEON": WebChar(m0: [1.0, 0.02, 0.0], m1: [0.0, 1.0, 0.02], m2: [0.0, 0.04, 1.04], shT: [-0.03, 0.01, 0.04], hiT: [0.02, 0.01, -0.01], ch: [1.15, 0.9, 0.45]),
        "SAGE": WebChar(m0: [0.95, 0.05, 0.0], m1: [0.0, 1.08, 0.0], m2: [0.0, 0.07, 0.97], shT: [-0.03, 0.06, 0.015], hiT: [0.01, 0.022, 0.004], ch: [1.06, 1.06, 0.46]),
        "ZEST": WebChar(m0: [1.08, 0.04, -0.02], m1: [0.04, 1.0, -0.02], m2: [-0.02, 0.02, 0.84], shT: [0.02, 0.008, -0.02], hiT: [0.05, 0.04, -0.02], ch: [1.14, 1.25, 0.46]),
        "ASH": WebChar(m0: [1, 0, 0], m1: [0, 1, 0], m2: [0, 0, 1], shT: [0, 0, 0], hiT: [0, 0, 0], ch: [1, 1, 0.5]),
        "INK": WebChar(m0: [1, 0, 0], m1: [0, 1, 0], m2: [0, 0, 1], shT: [0, 0, 0], hiT: [0, 0, 0], ch: [1, 1, 0.5]),
    ]
    static let halfit: [String: Float] = ["PEACH": 0.85, "NEON": 2.0, "SAGE": 1.11, "ZEST": 0.85]
    /// glow a film has of its own, added to the Glow slider: the red halos round lights are what CineStill is known for
    static let ownGlow: [String: Float] = ["NEON": 1.4]
}

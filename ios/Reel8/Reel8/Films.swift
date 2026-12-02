import Foundation

/// One film. Colour tables come from spektrafilm (Andrea Volpato, CC BY-SA 4.0).
struct Film: Identifiable, Hashable {
    let id: String        // the stock, e.g. "200T"
    let name: String      // the name people see, e.g. "islands"
    let about: String
    var lut: String? { id == "BW" ? nil : "lut_" + id }
    var bw: Bool { id == "BW" }
}

enum Films {
    static let all: [Film] = [
        Film(id: "200T", name: "islands", about: "Kodak Vision3 200T printed on 2383"),
        Film(id: "500T", name: "laurel", about: "Kodak Vision3 500T printed on 2383"),
        Film(id: "250D", name: "velo", about: "Kodak Vision3 250D printed on 2383"),
        Film(id: "50D", name: "clario50", about: "Kodak Vision3 50D printed on 2383"),
        Film(id: "100D", name: "silvia200", about: "Kodak Ektachrome 100"),
        Film(id: "K64", name: "crème", about: "Kodak Kodachrome 64"),
        Film(id: "VELVIA", name: "verda", about: "Fujifilm Velvia 100"),
        Film(id: "400H", name: "mina", about: "Fujifilm Pro 400H on Crystal Archive"),
        Film(id: "P400", name: "temple", about: "Kodak Portra 400 on Endura"),
        Film(id: "GOLD", name: "sona", about: "Kodak Gold 200 on Ektacolor Edge"),
        Film(id: "EKTAR", name: "latte", about: "Kodak Ektar 100 on Ultra Endura"),
        Film(id: "BW", name: "grafit", about: "Black and white"),
    ]
}

/// What the person has set. Shared between the screen and the picture maker.
struct Look: Equatable {
    var ev: Float = 0           // exposure in stops, -3...3
    var contrast: Float = 0     // -1...1
    var grain: Float = 0.5      // 0...1
    var halation: Float = 0.6   // 0...1
    var vignette: Float = 0.35  // 0...1
    var weave = true            // the gate's small sway
    var flicker = true
    var compare = false         // holding the picture: show it without the film
}

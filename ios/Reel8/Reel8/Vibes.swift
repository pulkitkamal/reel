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
        Vibe(recipe: Recipe(id: UUID(uuidString: "5EE18000-0000-4000-8000-" + String(format: "%012d", n)) ?? UUID(), name: name, film: film, vals: vals, cam: cam),
             about: about, colours: [a, b], icon: icons[n - 1])
    }
    // A vibe's numbers replace the camera's own, so the 16mm ones carry 16mm's steadiness with them (wobble -60,
    // flicker -90, dust -44) and count their grain from 16mm's -44: -34 is a little more grain than plain 16mm.
    private static let icons = ["sparkles", "moon.stars", "sun.haze", "circle", "snowflake", "circle.lefthalf.filled", "moon.haze", "tv",
                                "photo", "lamp.street", "sun.horizon", "film", "cloud.rain", "leaf", "building.2",
                                "camera", "beach.umbrella", "cloud.fog", "sparkle", "video",
                                "film", "film", "film", "sparkle", "sparkle", "sparkle", "cloud.fog", "cloud.fog", "cloud.fog"]
    // (6 Dec, Pulkit: "keep the fair night, blue hour, sun haze", and of the first five, "a lot of them lean into warm")
    // Eight looks, balanced: two warm (Fair night, Sun haze), one plain, four cool (Blue hour, Cool day, Violet city,
    // Tape moon), one black and white. Night cab and Postcard dusk, both warm, are gone.
    // A look's numbers replace its camera's own, so each carries its camera's steadiness: 16mm wobble -60, flicker -90,
    // dust -44; the plastic camera's corners, soft edges and still frame. Grain counts from that camera's own.
    static let all: [Vibe] = [
        // from Pulkit's clips at the fair: night, string lights glowing, soft edges, close faces; kept from going orange
        make(1, "Fair night", film: "400H", cam: "plastic",
             ["gr": -60, "du": -90, "wo": -100, "fl": -100, "co": 30, "ls": 35, "lf": 15, "lb": -10, "ha": 45, "bl": 45, "df": 30],
             "Glowing lights at night", Color(red: 0.11, green: 0.16, blue: 0.27), Color(red: 0.86, green: 0.62, blue: 0.35)),
        make(2, "Blue hour", film: "200T", cam: "16mm",
             ["fi": -30, "pc": 30, "gr": -34, "ha": 30, "bl": 20, "df": 15, "wo": -60, "fl": -90, "du": -44],
             "Deep blue, warm lights", Color(red: 0.12, green: 0.31, blue: 0.60), Color(red: 0.85, green: 0.70, blue: 0.35)),
        // low sun through a soft lens: haze, bloom and a faded, home-movie feel
        make(3, "Sun haze", film: "K64", cam: "super8",
             ["df": 55, "bl": 55, "ha": 40, "ag": 30, "gr": 15, "bd": 1],
             "Hazy low sun", Color(red: 0.37, green: 0.56, blue: 0.59), Color(red: 0.91, green: 0.66, blue: 0.35)),
        make(4, "Clean", film: "EKTAR", cam: "reel",
             ["gr": -60, "du": -100, "wo": -100, "fl": -100, "co": -60],
             "Natural colour, little grain", Color(red: 0.55, green: 0.55, blue: 0.53), Color(red: 0.86, green: 0.80, blue: 0.72)),
        make(5, "Cool day", film: "50D", cam: "16mm",                       // (seen: on 200T it was Blue hour's twin)
             ["fi": -20, "pc": 10, "wo": -60, "fl": -90, "du": -44],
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
        make(9, "Faded print", film: "K64", cam: "reel",
             ["ag": 45, "fi": 10, "df": 15, "gr": -30, "du": -100, "wo": -100, "fl": -100, "co": -40],
             "Soft, faded colour", Color(red: 0.62, green: 0.55, blue: 0.48), Color(red: 0.88, green: 0.80, blue: 0.68)),
        make(10, "Night street", film: "500T", cam: "reel",
             ["fi": -20, "ha": 45, "bl": 30, "gr": -20, "du": -100, "wo": -100, "fl": -100, "co": -40],
             "Cool night, glowing lamps", Color(red: 0.10, green: 0.18, blue: 0.30), Color(red: 0.90, green: 0.66, blue: 0.38)),
        make(11, "Golden hour", film: "GOLD", cam: "reel",
             ["fi": 20, "bl": 30, "ha": 25, "gr": -40, "du": -100, "wo": -100, "fl": -100, "co": -50],
             "Warm, low sun", Color(red: 0.60, green: 0.38, blue: 0.20), Color(red: 0.96, green: 0.78, blue: 0.45)),
        // Super 8: soft, grainy, wobbly home movies, with the frame's edge
        make(12, "Home movie", film: "50D", cam: "super8",                  // (6 Dec, Pulkit picked option A: was Sun haze's twin)
             ["pc": 30, "gr": 15, "ag": 10, "bd": 1],
             "Bright, saturated home movie", Color(red: 0.48, green: 0.40, blue: 0.30), Color(red: 0.86, green: 0.74, blue: 0.56)),
        make(13, "Rainy window", film: "500T", cam: "super8",
             ["fi": -25, "ha": 35, "df": 25, "gr": 20, "bd": 1],
             "Cool, rainy, lamps on", Color(red: 0.20, green: 0.28, blue: 0.36), Color(red: 0.70, green: 0.72, blue: 0.70)),
        make(14, "Garden", film: "50D", cam: "super8",
             ["pc": 20, "ag": 10, "gr": 5, "bd": 1],
             "Fresh greens, bright day", Color(red: 0.24, green: 0.42, blue: 0.24), Color(red: 0.82, green: 0.86, blue: 0.60)),
        // (Pulkit's mood pictures of 1990s New York: we keep the feeling, not the pictures)
        make(15, "Old city", film: "P400", cam: "super8",                  // (seen: 200T turned it blue in daylight)
             ["ag": 40, "pc": 10, "gr": 25, "fi": 10, "ha": 20, "bd": 1],
             "Faded city streets", Color(red: 0.30, green: 0.32, blue: 0.34), Color(red: 0.80, green: 0.66, blue: 0.50)),
        // Plastic cam: one plastic lens, dark corners, soft edges
        make(16, "Toy camera", film: "C200", cam: "plastic",
             ["pc": 35, "co": 20, "gr": -20],
             "Punchy colour, dark corners", Color(red: 0.16, green: 0.30, blue: 0.52), Color(red: 0.92, green: 0.56, blue: 0.30)),
        make(17, "Beach day", film: "GOLD", cam: "plastic",
             ["fi": 15, "bl": 25, "ag": 15],
             "Bright, sunny, a little faded", Color(red: 0.36, green: 0.62, blue: 0.70), Color(red: 0.95, green: 0.84, blue: 0.62)),
        make(18, "Grey morning", film: "50D", cam: "plastic",              // (6 Dec, Pulkit picked option C: properly grey)
             ["fi": -40, "df": 35, "ag": 35],
             "Misty and pale", Color(red: 0.42, green: 0.46, blue: 0.50), Color(red: 0.80, green: 0.82, blue: 0.82)),
        // (Pulkit: "highlights like this, can make a dreamy sequence")
        make(19, "Daydream", film: "P400", cam: "plastic",                 // (6 Dec, Pulkit picked option B: was Fair night's twin)
             ["df": 80, "bl": 70, "ha": 10, "ag": 30],
             "Milky white glow", Color(red: 0.70, green: 0.56, blue: 0.62), Color(red: 0.96, green: 0.88, blue: 0.80)),
        // 16mm: sharper and steadier
        make(20, "Documentary", film: "VERITA", cam: "16mm",
             ["pc": 10, "gr": -30, "wo": -60, "fl": -90, "du": -44],
             "Plain and true, like a film crew", Color(red: 0.36, green: 0.36, blue: 0.32), Color(red: 0.78, green: 0.74, blue: 0.66)),
    ] + (trials ? trialLooks : [])
    // (6 Dec, Pulkit: "give me options") three tries each for the three looks that came out too close to another one. Shown
    // in the row only while this is on; the picked one replaces the look, the rest go.
    static let trials = false                                      // (6 Dec) picked: Home movie A, Daydream B, Grey morning C
    private static let g1 = Color(white: 0.4), g2 = Color(white: 0.7)
    private static let trialLooks: [Vibe] = [
        make(21, "Home movie A", film: "50D", cam: "super8", ["pc": 30, "gr": 15, "ag": 10, "bd": 1], "Bright, saturated", g1, g2),
        make(22, "Home movie B", film: "K64", cam: "super8", ["fi": 25, "pc": 20, "ag": 15, "ha": 15, "bd": 1], "Warm 70s", g1, g2),
        make(23, "Home movie C", film: "100D", cam: "super8", ["pc": 25, "fi": 10, "gr": 20, "bd": 1], "Crisp, more contrast", g1, g2),
        make(24, "Daydream A", film: "400H", cam: "plastic", ["df": 70, "bl": 60, "ma": 25, "fi": 5], "Pink haze", g1, g2),
        make(25, "Daydream B", film: "P400", cam: "plastic", ["df": 80, "bl": 70, "ha": 10, "ag": 30], "Milky white glow", g1, g2),
        make(26, "Daydream C", film: "400H", cam: "plastic", ["df": 65, "bl": 50, "ma": 20, "cy": 10, "fi": -15], "Lavender", g1, g2),
        make(27, "Grey morning A", film: "200T", cam: "plastic", ["ag": 25, "df": 20], "Cold blue", g1, g2),
        make(28, "Grey morning B", film: "P400", cam: "plastic", ["fi": -60, "pc": -25, "ag": 30], "Steel grey, little colour", g1, g2),
        make(29, "Grey morning C", film: "50D", cam: "plastic", ["fi": -40, "df": 35, "ag": 35], "Misty and pale", g1, g2),
    ]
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

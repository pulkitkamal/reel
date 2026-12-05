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
        Vibe(recipe: Recipe(id: UUID(uuidString: "5EE18000-0000-4000-8000-00000000000\(n)") ?? UUID(), name: name, film: film, vals: vals, cam: cam),
             about: about, colours: [a, b], icon: icons[n - 1])
    }
    // A vibe's numbers replace the camera's own, so the 16mm ones carry 16mm's steadiness with them (wobble -60,
    // flicker -90, dust -44) and count their grain from 16mm's -44: -34 is a little more grain than plain 16mm.
    private static let icons = ["sparkles", "moon.stars", "sun.haze", "circle", "snowflake", "circle.lefthalf.filled", "moon.haze", "tv"]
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
        make(5, "Cool day", film: "200T", cam: "16mm",
             ["fi": -15, "pc": 10, "wo": -60, "fl": -90, "du": -44],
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

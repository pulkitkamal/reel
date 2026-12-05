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
    private static let icons = ["moon.stars", "car", "tv", "sunset", "sparkles"]
    static let all: [Vibe] = [
        // deep blue everywhere, the warm things kept warm, a little soft
        make(1, "Blue hour", film: "200T", cam: "16mm",
             ["fi": -30, "pc": 30, "gr": -34, "ha": 30, "bl": 20, "df": 15, "wo": -60, "fl": -90, "du": -44],
             "Deep blue, warm lights", Color(red: 0.12, green: 0.31, blue: 0.60), Color(red: 0.85, green: 0.70, blue: 0.35)),
        // green-black shadows, hard and grainy, as a compact camera's flash at night
        make(2, "Night cab", film: "LAGRA", cam: "16mm",
             ["pu": 40, "gr": 0, "ma": -25, "bl": 10, "co": 20, "pc": 10, "wo": -60, "fl": -90, "du": -44],
             "Green shadows, hard grain", Color(red: 0.09, green: 0.14, blue: 0.11), Color(red: 0.88, green: 0.69, blue: 0.13)),
        // old video tape: outlined edges, smeared and split colour, no film wobble or dust
        make(3, "Tape moon", film: "200T", cam: "reel",
             ["ed": 60, "se": 55, "lf": 45, "gr": 30, "ls": 20, "fi": -20, "pc": -15, "wo": -100, "du": -100, "fl": -60],
             "Old video tape at night", Color(red: 0.20, green: 0.29, blue: 0.35), Color(red: 0.93, green: 0.56, blue: 0.24)),
        // a printed postcard of a city at sunset: rich orange into violet, the blacks pressed down
        make(4, "Postcard dusk", film: "CHAI", cam: "16mm",
             ["pc": 45, "pu": 30, "ma": 15, "gr": -30, "ha": 35, "bl": 25, "wo": -60, "fl": -90, "du": -44],
             "Rich sunset, deep blacks", Color(red: 0.86, green: 0.33, blue: 0.12), Color(red: 0.25, green: 0.14, blue: 0.36)),
        // violet and pink over everything, every light glowing
        make(5, "Violet city", film: "NOCTAR", cam: "16mm",
             ["ma": 55, "cy": -10, "pc": 30, "ha": 60, "bl": 45, "df": 25, "gr": -25, "wo": -60, "fl": -90, "du": -44],
             "Violet night, glowing lights", Color(red: 0.23, green: 0.12, blue: 0.43), Color(red: 0.88, green: 0.35, blue: 0.63)),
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

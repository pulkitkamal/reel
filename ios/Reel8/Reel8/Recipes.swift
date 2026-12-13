import SwiftUI
import CoreImage.CIFilterBuiltins

/// (4 Dec, Pulkit: "save your look / recipe and share it with others", "people can also tweak their recipes")
/// A recipe is a film plus every slider, saved under a name. It can be used, changed and saved again, and sent to
/// someone as a link or a QR code. Exposure, contrast and the camera switches are not part of it: those belong to the shot.
struct Recipe: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var film: String                 // the film's id, e.g. "NEON"
    var vals: [String: Int]          // only the sliders that are not at their start, in hundredths (see RecipeCode)
    var cam: String? = nil           // (5 Dec) the camera it was made on (Cameras ids); nil for recipes saved before cameras
}

/// Turns a look into a short list of numbers and back. Saved this way (not as the whole Look) so recipes keep loading
/// when sliders are added later, and so a link stays short.
enum RecipeCode {
    static let floats: [(key: String, path: WritableKeyPath<Look, Float>)] = [
        ("df", \Look.diffusion), ("bl", \Look.bloom), ("ha", \Look.halation), ("gr", \Look.grain), ("fi", \Look.filter),
        ("co", \Look.corners), ("fl", \Look.flicker), ("wo", \Look.wobble), ("du", \Look.dust), ("sm", \Look.smudge),
        ("we", \Look.wear), ("gl", \Look.glow), ("cy", \Look.cyan), ("ma", \Look.magenta), ("ye", \Look.yellow),
        ("pu", \Look.lab.push), ("pc", \Look.lab.punch), ("ag", \Look.lab.age), ("by", \Look.lab.bypass),
        ("cr", \Look.lab.cross), ("ro", \Look.lab.rolloff), ("ed", \Look.lab.edge), ("se", \Look.lab.smear),
        ("lb", \Look.lens.bend), ("lf", \Look.lens.fringe), ("ls", \Look.lens.soft), ("lp", \Look.lens.purple),
        ("st", \Look.lens.star), ("pm", \Look.lens.prism), ("gz", \Look.lab.grainSize), ("og", \Look.lens.glass),
        ("sh", \Look.lab.shHue), ("sa", \Look.lab.shAmt), ("lh", \Look.lab.liHue), ("la", \Look.lab.liAmt), ("fx", \Look.lab.flash)
    ]

    static func values(_ l: Look) -> [String: Int] {
        let start = Look()
        var out: [String: Int] = [:]
        for f in floats {
            let v = Int((l[keyPath: f.path] * 100).rounded()), s = Int((start[keyPath: f.path] * 100).rounded())
            if v != s { out[f.key] = v }
        }
        if l.lab.print != 0 { out["pr"] = l.lab.print }
        if l.lab.border { out["bd"] = 1 }
        if l.lab.no85 { out["n8"] = 1 }
        if l.lab.grainKind != 0 { out["gk"] = l.lab.grainKind }
        return out
    }

    /// The recipe's sliders on top of a clean look. Exposure, contrast, light leak and auto exposure stay as they are.
    /// Every number is kept inside its slider's range, because a link can come from anywhere.
    static func apply(_ k: [String: Int], to base: Look) -> Look {
        var l = base.resetEffects()
        l.contrast = base.contrast
        for f in floats {
            guard let v = k[f.key] else { continue }
            l[keyPath: f.path] = min(1, max(-1, Float(v) / 100))
        }
        l.wear = min(1, max(0, l.wear))
        if let p = k["pr"] { l.lab.print = min(max(p, 0), Lab.prints.count - 1) }
        if k["bd"] == 1 { l.lab.border = true }
        if k["n8"] == 1 { l.lab.no85 = true }
        if let g = k["gk"], Lab.grains.indices.contains(g) { l.lab.grainKind = g }
        return l
    }

    // MARK: links

    static let page = "https://pulkitkamal.github.io/reel/r/"
    private struct Packed: Codable { var v = 1; var n: String; var f: String; var k: [String: Int]; var c: String? = nil }

    private static func pack(_ r: Recipe) -> String? {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        guard let d = try? enc.encode(Packed(n: r.name, f: r.film, k: r.vals, c: r.cam)) else { return nil }
        return d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// The link to send: a small page on the Reel 8 site that opens the app with this recipe.
    static func link(_ r: Recipe) -> URL? {
        guard let p = pack(r) else { return nil }
        return URL(string: page + "#" + p)
    }

    /// Reads a recipe out of a link (the web page's, or the app's own reel8:// one) or out of pasted text holding one.
    static func read(_ text: String) -> Recipe? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var code = t
        if let r = t.range(of: "d=", options: .backwards), t.hasPrefix("reel8:") { code = String(t[r.upperBound...]) }
        else if let r = t.range(of: "#", options: .backwards) { code = String(t[r.upperBound...]) }
        code = String(code.prefix { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        guard !code.isEmpty, code.count < 4000 else { return nil }
        var b = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b), let p = try? JSONDecoder().decode(Packed.self, from: d) else { return nil }
        let known = Set(floats.map { $0.key } + ["pr", "bd"])
        let name = clean(p.n)
        // (5 Dec, audit 11) the numbers are tidied once here, the same way using the recipe tidies them (kept in range, a value
        // at its starting point dropped), so a recipe from a link no longer shows as "changed" straight after it is used
        let tidy = values(apply(p.k.filter { known.contains($0.key) }, to: Look()))
        let cam = p.c.flatMap { c in Cameras.usable.contains { $0.id == c } ? c : nil }      // only a camera this app has
        return Recipe(name: name.isEmpty ? "Recipe" : name, film: String(p.f.prefix(24)), vals: tidy, cam: cam)
    }

    static func clean(_ s: String) -> String {
        String(s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
    }

    static func qr(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Where recipes are kept on the phone.
enum RecipeBox {
    static let most = 40
    static func load() -> [Recipe] {
        guard let d = UserDefaults.standard.data(forKey: "recipes"), let r = try? JSONDecoder().decode([Recipe].self, from: d) else { return [] }
        return r
    }
    static func save(_ r: [Recipe]) {
        if let d = try? JSONEncoder().encode(r) { UserDefaults.standard.set(d, forKey: "recipes") }
    }
    static func filmName(_ id: String) -> String? { Films.all.first { $0.id == id }?.name.capitalized }
}

/// The bookmark beside the star on the picture, while the settings are open.
struct FinderRecipes: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "bookmark").foregroundStyle(R8.text)
                .modifier(RoundAction(fill: RoundAction.grey, glyph: 15))
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Recipes")
    }
}

struct RecipesSheet: View {
    let look: Look
    let film: Film
    /// puts a recipe on the camera; false if it could not (recording)
    var use: (Recipe) -> Bool
    @Environment(\.dismiss) private var dismiss
    @AppStorage("recipeNow") private var nowID = ""
    @State private var recipes: [Recipe] = RecipeBox.load()
    @State private var naming = false
    @State private var newName = ""
    @State private var renaming: Recipe?
    @State private var qrFor: Recipe?
    @State private var incoming: Recipe?
    @State private var note: String?

    private var nowVals: [String: Int] { RecipeCode.values(look) }
    private var active: Recipe? { recipes.first { $0.id.uuidString == nowID } }
    @AppStorage("cam") private var camID = "reel"
    private func changed(_ r: Recipe) -> Bool { r.film != film.id || r.vals != nowVals || (r.cam != nil && r.cam != camID) }

    var body: some View {
        VStack(spacing: 0) {

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // (5 Dec) vibes: whole looks the app comes with. One tap sets the camera, the film and every slider
                    Text("Vibes").font(.footnote.weight(.semibold)).foregroundStyle(R8.text.opacity(0.55)).padding(.horizontal, 4)
                    VibeGrid(nowID: nowID) { v in if use(v.recipe) { Haptics.tick(); dismiss() } }
                        .padding(.bottom, 14)
                    nowCard
                    if let note { Text(note).font(.footnote).foregroundStyle(R8.accent).padding(.horizontal, 4).transition(.opacity) }
                    if recipes.isEmpty {
                        Text("No recipes yet. Set the film and sliders the way you like, then save them here.")
                            .font(.footnote).foregroundStyle(R8.text.opacity(0.55)).padding(.horizontal, 4).padding(.top, 8)
                    } else {
                        Text("Saved").font(.footnote.weight(.semibold)).foregroundStyle(R8.text.opacity(0.55)).padding(.horizontal, 4).padding(.top, 10)
                        ForEach(recipes) { r in row(r) }
                    }
                    Button { paste() } label: {
                        Label("Paste a recipe link", systemImage: "doc.on.clipboard").font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity).frame(height: R8.round)
                            .containerGlass(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
                    }
                    .buttonStyle(GlassPress())
                    .padding(.top, 10)
                }
                .padding(.horizontal, R8.side).padding(.bottom, 40)
            }
            .softHeader {   // (12 Dec, Pulkit: "the top fade while scrolling is so good in Claude app") the top floats over the list, which fades and blurs under it
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Recipes").font(.title2.weight(.semibold))
                    Text("A film and all its settings, saved under a name").font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                        .modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Done")
            }
            .padding(.horizontal, R8.side).padding(.top, 26).padding(.bottom, 14)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .alert("Name this recipe", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Save") { saveNew() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") { rename() }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .alert("Add this recipe?", isPresented: Binding(get: { incoming != nil }, set: { if !$0 { incoming = nil } })) {
            Button("Add and use") { if let r = incoming { add(r) }; incoming = nil }
            Button("Cancel", role: .cancel) { incoming = nil }
        } message: {
            Text(incoming.map { RecipesSheet.about($0) } ?? "")
        }
        .sheet(item: $qrFor) { r in RecipeQR(recipe: r) }
    }

    /// What the alert says before a received recipe is added.
    static func about(_ r: Recipe) -> String {
        if let f = RecipeBox.filmName(r.film) { return "\u{201C}\(r.name)\u{201D} on \(f), with \(r.vals.count) settings changed." }
        return "\u{201C}\(r.name)\u{201D} uses a film this app does not have (\(r.film)). Its settings will be added and your film stays as it is."
    }

    // MARK: the card for what is on the camera now

    private var nowCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: film.icon).font(.system(size: 17)).foregroundStyle(R8.accent).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(active.map { changed($0) ? "\($0.name), changed" : $0.name } ?? "On the camera now").font(.subheadline.weight(.semibold))
                    Text("\(film.name.capitalized) · \(nowVals.count) \(nowVals.count == 1 ? "setting" : "settings") changed")
                        .font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                }
                Spacer(minLength: 0)
            }
            if let a = active, changed(a) {
                HStack(spacing: 8) {
                    big("Save changes", filled: true) { update(a) }
                    big("Save as new", filled: false) { askName() }
                }
            } else if active == nil {
                big("Save as a recipe", filled: true) { askName() }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerGlass(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
    }

    private func big(_ title: String, filled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold))
                .foregroundStyle(filled ? Color(red: 0.1, green: 0.06, blue: 0.02) : R8.text)
                .frame(maxWidth: .infinity).frame(height: 44)
                .background(filled ? R8.accent : Color(white: 0.22), in: Capsule())
        }
        .buttonStyle(GlassPress())
    }

    // MARK: one saved recipe

    private func row(_ r: Recipe) -> some View {
        let on = r.id.uuidString == nowID
        let filmName = RecipeBox.filmName(r.film)
        return HStack(spacing: 4) {
            Button {
                if use(r) { Haptics.tick(); flash("Using \(r.name)") } else { Haptics.edge(); flash("Stop recording to use a recipe.") }
            } label: {
                HStack(spacing: 10) {
                    Circle().fill(on ? R8.accent : Color.clear).frame(width: 7, height: 7)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text("\(filmName ?? "Film not in this app") · \(r.vals.count) \(r.vals.count == 1 ? "setting" : "settings")")
                            .font(.footnote).foregroundStyle(R8.text.opacity(0.55)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 12).frame(height: 60).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Use \(r.name)")
            Menu {
                if let u = RecipeCode.link(r) {
                    ShareLink(item: u, subject: Text(r.name), message: Text("My Reel 8 recipe: \(r.name)")) { Label("Share link", systemImage: "link") }
                }
                Button { qrFor = r } label: { Label("QR code", systemImage: "qrcode") }
                Button { newName = r.name; renaming = r } label: { Label("Rename", systemImage: "pencil") }
                Button(role: .destructive) { delete(r) } label: { Label("Delete", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 48, height: 60).contentShape(Rectangle())
            }
            .accessibilityLabel("More for \(r.name)")
        }
        .containerGlass(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
    }

    // MARK: actions

    private func flash(_ s: String) {
        withAnimation { note = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { withAnimation { if note == s { note = nil } } }
    }

    private func askName() {
        guard recipes.count < RecipeBox.most else { Haptics.edge(); flash("That is \(RecipeBox.most) recipes. Delete one first."); return }
        newName = ""
        naming = true
    }

    private func saveNew() {
        let n = RecipeCode.clean(newName)
        let r = Recipe(name: n.isEmpty ? "\(film.name.capitalized) recipe" : n, film: film.id, vals: nowVals, cam: camID)
        recipes.insert(r, at: 0); RecipeBox.save(recipes)
        nowID = r.id.uuidString
        Haptics.tick(); flash("Saved \(r.name)")
    }

    private func update(_ r: Recipe) {
        guard let i = recipes.firstIndex(where: { $0.id == r.id }) else { return }
        recipes[i].film = film.id; recipes[i].vals = nowVals; recipes[i].cam = camID
        RecipeBox.save(recipes)
        Haptics.tick(); flash("Saved changes to \(r.name)")
    }

    private func rename() {
        defer { renaming = nil }
        let n = RecipeCode.clean(newName)
        guard let r = renaming, !n.isEmpty, let i = recipes.firstIndex(where: { $0.id == r.id }) else { return }
        recipes[i].name = n; RecipeBox.save(recipes)
    }

    private func delete(_ r: Recipe) {
        withAnimation(.snappy) { recipes.removeAll { $0.id == r.id } }
        RecipeBox.save(recipes)
        if nowID == r.id.uuidString { nowID = "" }
        Haptics.tick()
    }

    private func paste() {
        guard let s = UIPasteboard.general.string, let r = RecipeCode.read(s) else { Haptics.edge(); flash("No recipe link found. Copy the link first, then tap here."); return }
        incoming = r
    }

    private func add(_ r: Recipe) {
        guard recipes.count < RecipeBox.most else { Haptics.edge(); flash("That is \(RecipeBox.most) recipes. Delete one first."); return }
        var mine = r; mine.id = UUID()
        if RecipeBox.filmName(mine.film) == nil { mine.film = film.id }
        recipes.insert(mine, at: 0); RecipeBox.save(recipes)
        if use(mine) { flash("Added \(mine.name)") } else { flash("Added \(mine.name). Stop recording to use it.") }
        Haptics.tick()
    }
}

/// The QR card: someone points their phone's camera at it and gets the recipe.
struct RecipeQR: View {
    let recipe: Recipe
    @Environment(\.dismiss) private var dismiss
    @State private var picture: UIImage?

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            RecipeCard(recipe: recipe)
            if let picture {
                ShareLink(item: Image(uiImage: picture), preview: SharePreview(recipe.name, image: Image(uiImage: picture))) {
                    Label("Share this card", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                        .frame(width: 220, height: 48).background(R8.accent, in: Capsule())
                }
            }
            Text("Point a phone camera at the code to open this recipe.").font(.footnote).foregroundStyle(R8.text.opacity(0.55))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            let r = ImageRenderer(content: RecipeCard(recipe: recipe).padding(28).background(Color.black))
            r.scale = 3
            picture = r.uiImage
        }
    }
}

struct RecipeCard: View {
    let recipe: Recipe
    var body: some View {
        VStack(spacing: 16) {
            if let u = RecipeCode.link(recipe), let q = RecipeCode.qr(u.absoluteString) {
                Image(uiImage: q).interpolation(.none).resizable().scaledToFit()
                    .frame(width: 220, height: 220).padding(14)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            VStack(spacing: 4) {
                Text(recipe.name).font(.title3.weight(.semibold)).foregroundStyle(R8.text).lineLimit(1)
                Text("\(RecipeBox.filmName(recipe.film) ?? recipe.film) · Reel 8 recipe").font(.footnote).foregroundStyle(R8.text.opacity(0.6))
            }
        }
        .frame(width: 280)
    }
}

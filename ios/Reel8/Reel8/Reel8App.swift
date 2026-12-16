import SwiftUI

@main
struct Reel8App: App {
    @UIApplicationDelegateAdaptor(R8AppDelegate.self) private var appDelegate     // (8 Dec) the icon's quick actions
    init() {
        // (16 Dec, A/B on 16mm: B much darker and flatter than A) the screen starts on 16mm (@AppStorage "cam" = "16mm") but that
        // default is never written until the camera is changed, and the film engine reads the stored value: on a fresh install
        // it read no camera at all and drew 16mm without its real-film path. The default is now registered for both.
        UserDefaults.standard.register(defaults: ["cam": "16mm"])
        // (10 Dec, Pulkit's blind grain test) which letter is which kind of grain is drawn once and kept
        let ud = UserDefaults.standard
        if ud.object(forKey: "grainABmap") == nil { ud.set(Int.random(in: 0...1), forKey: "grainABmap") }
        // (10 Dec, Pulkit, after the blind test: "i have come to like b grain") the test is over: B's kind of grain is kept
        // for good. B was the second letter (1), so the grain is "inside the film" where the drawn letter was 1.
        if ud.object(forKey: "grainInside") == nil { ud.set(true, forKey: "grainInside") }     // B turned out to be "inside the film" (read from his phone's log), so that is how every phone starts
        // (10 Dec) Reel 8 became the clean camera: the sliders kept for each film while it was Super 8's twin are let go, once,
        // so every film on it starts clean (the camera's own kept look is renewed by CameraStore, as for any changed camera)
        if !ud.bool(forKey: "reelClean1") {
            for k in ud.dictionaryRepresentation().keys where k.hasPrefix("filmLook.reel.") { ud.removeObject(forKey: k) }
            ud.set(true, forKey: "reelClean1")
        }
        // (10 Dec) 35mm's and 16mm's grain changed (finer, grey, 35mm at the film's full amount): sliders kept per film on
        // those two start from the new grain, once
        if !ud.bool(forKey: "reelClean2") {
            for k in ud.dictionaryRepresentation().keys where k.hasPrefix("filmLook.reel.") || k.hasPrefix("filmLook.16mm.") { ud.removeObject(forKey: k) }
            ud.set(true, forKey: "reelClean2")
        }
        // (10 Dec) 16mm became a looser, hand-wound camera: its kept look, and the look in use if 16mm is the camera in use,
        // take the new wobble and flicker once; every other slider stays as it was
        if !ud.bool(forKey: "wind16c") {
            var keys = ["camLook.16mm"]
            if ud.string(forKey: "cam") == "16mm" { keys.append("look2") }
            for k in keys {
                if let data = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: data) {
                    l.wobble = 0.6; l.flicker = 0.6
                    if let out = try? JSONEncoder().encode(l) { ud.set(out, forKey: k) }
                }
            }
            ud.set(true, forKey: "wind16c")
        }
        // (10 Dec) six more films on 16mm's strip: added once to the strip as it is kept, nothing taken off
        if !ud.bool(forKey: "more16a") {
            var keys = ["camFilms.16mm"]
            if ud.string(forKey: "cam") == "16mm" { keys.append("favs") }
            for k in keys {
                guard let have = ud.string(forKey: k), !have.isEmpty else { continue }
                var ids = have.split(separator: ",").map(String.init)
                for id in ["K64", "100D", "P400", "GOLD", "VELVIA", "400H"] where !ids.contains(id) { ids.append(id) }
                ud.set(ids.joined(separator: ","), forKey: k)
            }
            ud.set(true, forKey: "more16a")
        }
        // (11 Dec, Pulkit: "reset all the colour sliders on my behalf" for 16mm) Warmth, Tint, Red or cyan, Blue or yellow
        // and Colour punch go back to 0 on 16mm: its kept look, every film's kept look on it, and the look in use if 16mm
        // is the camera in use; every other slider stays; done once
        if !ud.bool(forKey: "colour16a") {
            var keys = ud.dictionaryRepresentation().keys.filter { $0 == "camLook.16mm" || $0.hasPrefix("filmLook.16mm.") }
            if ud.string(forKey: "cam") == "16mm" { keys.append("look2") }
            for k in keys {
                if let data = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: data) {
                    l.filter = 0; l.magenta = 0; l.cyan = 0; l.yellow = 0; l.lab.punch = 0
                    if let out = try? JSONEncoder().encode(l) { ud.set(out, forKey: k) }
                }
            }
            print("Reel8 colour reset on 16mm: \(keys.count) kept looks")
            ud.set(true, forKey: "colour16a")
        }
        // (11 Dec, Pulkit: "let's go with Arri") 16mm is an Arri again: its kept look, and the look in use if 16mm is the
        // camera in use, take the steady camera's wobble and flicker once; every other slider stays
        if !ud.bool(forKey: "arri16a") {
            var keys = ud.dictionaryRepresentation().keys.filter { $0 == "camLook.16mm" || $0.hasPrefix("filmLook.16mm.") }
            if ud.string(forKey: "cam") == "16mm" { keys.append("look2") }
            for k in keys {
                if let data = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: data) {
                    l.wobble = -0.6; l.flicker = 0.6
                    if let out = try? JSONEncoder().encode(l) { ud.set(out, forKey: k) }
                }
            }
            ud.set(true, forKey: "arri16a")
        }
        // (11 Dec, Pulkit liked the flicker from before) the flicker set to -90 by arri16a goes back to +60 once
        if !ud.bool(forKey: "arri16b") {
            var keys = ud.dictionaryRepresentation().keys.filter { $0 == "camLook.16mm" || $0.hasPrefix("filmLook.16mm.") }
            if ud.string(forKey: "cam") == "16mm" { keys.append("look2") }
            for k in keys {
                if let data = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: data), l.flicker < -0.8 {
                    l.flicker = 0.6
                    if let out = try? JSONEncoder().encode(l) { ud.set(out, forKey: k) }
                }
            }
            ud.set(true, forKey: "arri16b")
        }
        // (11 Dec, Pulkit: "more stocks") Portra 160, Portra 800, C200 and Provia 100F now have their own 16mm tables (made by
        // the same spektrafilm steps, checked by remaking four existing tables: within 0.6 of 255): added once to the kept strip
        if !ud.bool(forKey: "more16b") {
            var keys = ["camFilms.16mm"]
            if ud.string(forKey: "cam") == "16mm" { keys.append("favs") }
            for k in keys {
                guard let have = ud.string(forKey: k), !have.isEmpty else { continue }
                var ids = have.split(separator: ",").map(String.init)
                for id in ["P160", "P800", "C200", "PROVIA", "ZEST", "SAGE"] where !ids.contains(id) { ids.append(id) }
                ud.set(ids.joined(separator: ","), forKey: k)
            }
            ud.set(true, forKey: "more16b")
        }
        // (11 Dec, Pulkit: "for 16mm only keep stocks that you have worked on") the kept 16mm strip keeps only the eleven
        // measured films, in the order they were in; done once
        if !ud.bool(forKey: "only16a") {
            let measured: Set<String> = ["V50D", "50D", "VERITA", "500T", "200T", "EKTAR", "K64", "100D", "P400", "GOLD", "VELVIA", "400H", "P160", "P800", "C200", "PROVIA", "ZEST", "SAGE"]
            var keys = ["camFilms.16mm"]
            if ud.string(forKey: "cam") == "16mm" { keys.append("favs") }
            for k in keys {
                guard let have = ud.string(forKey: k), !have.isEmpty else { continue }
                let ids = have.split(separator: ",").map(String.init).filter { measured.contains($0) }
                if !ids.isEmpty { ud.set(ids.joined(separator: ","), forKey: k) }
            }
            ud.set(true, forKey: "only16a")
        }
        // (11 Dec) the B films: each is put right after its A on the kept 8mm strip, once (Portra 400 joins with its B)
        // (11 Dec, Pulkit: "yes") Vision3 50D joins the kept 16mm strip, first; done once
        if !ud.bool(forKey: "v50d16a") {
            if let have = ud.string(forKey: "camFilms.16mm"), !have.isEmpty, !have.split(separator: ",").contains("V50D") {
                ud.set("V50D," + have, forKey: "camFilms.16mm")
            }
            if ud.string(forKey: "cam") == "16mm", let have = ud.string(forKey: "favs"), !have.isEmpty, !have.split(separator: ",").contains("V50D") {
                ud.set("V50D," + have, forKey: "favs")
            }
            ud.set(true, forKey: "v50d16a")
        }
        if !ud.bool(forKey: "pairB8a") {
            var keys = ["camFilms.super8"]
            if ud.string(forKey: "cam") == "super8" { keys.append("favs") }
            for k in keys {
                guard let have = ud.string(forKey: k), !have.isEmpty else { continue }
                var ids = have.split(separator: ",").map(String.init)
                if !ids.contains("P400") { ids.append("P400") }
                for (b, a) in Films.pairB where !ids.contains(b) { if let i = ids.firstIndex(of: a) { ids.insert(b, at: i + 1) } }
                ud.set(ids.joined(separator: ","), forKey: k)
            }
            ud.set(true, forKey: "pairB8a")
        }
        // (11 Dec, Pulkit: "keep chai in the main board of all the three camera"; "for 8 mm ... let's just keep b ones", Mocha
        // kept) 8mm drops the six A films that have a B twin; Chai goes first on 8mm, 16mm and 35mm. Done once.
        if !ud.bool(forKey: "chaiB8a") {
            let twinOf = Dictionary(uniqueKeysWithValues: Films.pairB.filter { $0.key != $0.value }.map { ($0.value, $0.key) })
            let cur = ud.string(forKey: "cam")
            func fix(_ k: String, dropA: Bool) {
                guard let have = ud.string(forKey: k), !have.isEmpty else { return }
                var ids = have.split(separator: ",").map(String.init)
                if dropA { ids = ids.compactMap { twinOf[$0].map { b in ids.contains(b) ? nil : b } ?? $0 } }
                ids.removeAll { $0 == "CHAI" }; ids.insert("CHAI", at: 0)
                var seen = Set<String>(); ids = ids.filter { seen.insert($0).inserted }
                ud.set(ids.joined(separator: ","), forKey: k)
            }
            fix("camFilms.super8", dropA: true); fix("camFilms.16mm", dropA: false); fix("camFilms.reel", dropA: false)
            if let c = cur, ["super8", "16mm", "reel"].contains(c) { fix("favs", dropA: c == "super8") }
            if let f = ud.string(forKey: "camFilm.super8"), let b = twinOf[f] { ud.set(b, forKey: "camFilm.super8") }
            if cur == "super8", let f = ud.string(forKey: "filmID"), let b = twinOf[f] { ud.set(b, forKey: "filmID") }
            print("Reel8 board: 8mm \(ud.string(forKey: "camFilms.super8") ?? "-") | 16mm first \(ud.string(forKey: "camFilms.16mm")?.split(separator: ",").first ?? "-")")
            ud.set(true, forKey: "chaiB8a")
        }
        // (11 Dec, Pulkit picked "B") the real-film lamp stocks start without the 85 filter (their own light, as loaded indoors)
        if !ud.bool(forKey: "filmLightB1") {
            let lamp = Films.pairB.filter { FilmRenderer.tungsten.contains($0.value) }.map(\.key)
            var keys = ud.dictionaryRepresentation().keys.filter { k in k.hasPrefix("filmLook.") && lamp.contains { k.hasSuffix("." + $0) } }
            if let f = ud.string(forKey: "filmID"), lamp.contains(f) { keys.append("look2") }
            for k in keys {
                guard let d = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: d) else { continue }
                l.lab.no85 = true
                if let e = try? JSONEncoder().encode(l) { ud.set(e, forKey: k) }
            }
            print("Reel8 film light: \(keys.count) lamp-film looks set to no 85 filter")
            ud.set(true, forKey: "filmLightB1")
        }
        // (11 Dec 19:10, Pulkit: "not fixed" — fall back) the lamp B films go back to the 85 filter On, as this morning
        if !ud.bool(forKey: "filmLightB2") {
            let lamp = Films.pairB.filter { FilmRenderer.tungsten.contains($0.value) }.map(\.key)
            var keys = ud.dictionaryRepresentation().keys.filter { k in k.hasPrefix("filmLook.") && lamp.contains { k.hasSuffix("." + $0) } }
            if let f = ud.string(forKey: "filmID"), lamp.contains(f) { keys.append("look2") }
            for k in keys {
                guard let d = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: d) else { continue }
                l.lab.no85 = false
                if let e = try? JSONEncoder().encode(l) { ud.set(e, forKey: k) }
            }
            print("Reel8 fall back: \(keys.count) lamp-film looks back to the 85 filter on")
            ud.set(true, forKey: "filmLightB2")
        }
        // (11 Dec 19:40, Pulkit: "build this fix in today's colour") the lamp B films start without the 85 filter again
        if !ud.bool(forKey: "filmLightB3") {
            let lamp = Films.pairB.filter { FilmRenderer.tungsten.contains($0.value) }.map(\.key)
            var keys = ud.dictionaryRepresentation().keys.filter { k in k.hasPrefix("filmLook.") && lamp.contains { k.hasSuffix("." + $0) } }
            if let f = ud.string(forKey: "filmID"), lamp.contains(f) { keys.append("look2") }
            for k in keys {
                guard let d = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: d) else { continue }
                l.lab.no85 = true
                if let e = try? JSONEncoder().encode(l) { ud.set(e, forKey: k) }
            }
            ud.set(true, forKey: "filmLightB3")
        }
        // (14 Dec, Pulkit: "yeah", his 500T had the 85 filter on, the cause of an orange layer indoors) once more: every saved
        // look of a lamp film starts without the 85 filter (he turns it on for daylight in the Lab)
        if !ud.bool(forKey: "filmLightB5") {
            let lamp = Array(FilmRenderer.tungsten) + Films.pairB.filter { FilmRenderer.tungsten.contains($0.value) }.map(\.key)
            var keys = ud.dictionaryRepresentation().keys.filter { k in k.hasPrefix("filmLook.") && lamp.contains { k.hasSuffix("." + $0) } }
            if let f = ud.string(forKey: "filmID"), lamp.contains(f) { keys.append("look2") }
            for k in keys {
                guard let d = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: d) else { continue }
                l.lab.no85 = true
                if let e = try? JSONEncoder().encode(l) { ud.set(e, forKey: k) }
            }
            // and the A/B/C presets of those films
            for k in ud.dictionaryRepresentation().keys where k.hasPrefix("presets.") && lamp.contains(where: { k.hasSuffix("." + $0) }) {
                guard let d = ud.data(forKey: k), var ls = try? JSONDecoder().decode([Look?].self, from: d) else { continue }
                for i in ls.indices { ls[i]?.lab.no85 = true }
                if let e = try? JSONEncoder().encode(ls) { ud.set(e, forKey: k) }
            }
            print("Reel8 film light: \(keys.count) lamp-film looks set to no 85 filter (14 Dec)")
            ud.set(true, forKey: "filmLightB5")
        }
        // (13 Dec night) the lamp films as shown since the 12 Dec rebuild (500T, 200T by their own name) start without the 85
        // filter, as Pulkit picked on 11 Dec; their saved looks had it on (see ContentView.swapFilmLook)
        if !ud.bool(forKey: "filmLightB4") {
            let lamp = Array(FilmRenderer.tungsten) + Films.pairB.filter { FilmRenderer.tungsten.contains($0.value) }.map(\.key)
            var keys = ud.dictionaryRepresentation().keys.filter { k in k.hasPrefix("filmLook.") && lamp.contains { k.hasSuffix("." + $0) } }
            if let f = ud.string(forKey: "filmID"), lamp.contains(f) { keys.append("look2") }
            for k in keys {
                guard let d = ud.data(forKey: k), var l = try? JSONDecoder().decode(Look.self, from: d) else { continue }
                l.lab.no85 = true
                if let e = try? JSONEncoder().encode(l) { ud.set(e, forKey: k) }
            }
            print("Reel8 film light: \(keys.count) lamp-film looks set to no 85 filter (13 Dec)")
            ud.set(true, forKey: "filmLightB4")
        }
        if ud.object(forKey: "grainDarkMap") == nil { ud.set(Int.random(in: 0...1), forKey: "grainDarkMap") }   // the second blind test's letters
        print("Reel8 grain kept: \(ud.bool(forKey: "grainInside") ? "inside the film" : "on top")")
    }
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

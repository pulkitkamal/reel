import SwiftUI
import UIKit

/// (5 Dec, Pulkit: "let's do 1...") The test sheet: every film on the very same picture, side by side with its name, saved
/// as one image. It exists so the films can be judged and tuned from what the phone really makes, not from guesses.
/// Press and hold the film's name at the top left of the picture to make one. The picture on screen holds still for
/// the few seconds it takes; nothing else about the app changes.
enum TestSheet {
    /// (7 Dec, colour sign-off) The same sheet made from a known picture instead of the camera: the 24-patch colour chart
    /// (test_chart.png, 4 across, 6 down) goes through every film with the sliders at rest and no recipe grade, so what each
    /// film does to known colours can be measured exactly. The first cell is the chart with no film at all.
    static func makeChart(cam: CameraModel, current: Film, look: Look, title: String) async -> UIImage? {
        guard let r = cam.renderer, let url = Bundle.main.url(forResource: "test_chart", withExtension: "png"),
              let chart = UIImage(contentsOfFile: url.path) else { return nil }
        let ud = UserDefaults.standard, recipeWas = ud.string(forKey: "recipeNow"), lutWas = ud.string(forKey: "lutNow"), stampWas = ud.object(forKey: "dateStamp")
        ud.set("", forKey: "recipeNow"); ud.set("", forKey: "lutNow"); ud.set(false, forKey: "dateStamp")
        var rest = Look(); rest.leak = false; rest.autoExposure = false
        r.look = rest
        guard await MainActor.run(body: { cam.beginDevelop(chart) }) != nil else { r.look = look; return nil }
        try? await Task.sleep(nanoseconds: 400_000_000)
        var cells: [(Film, UIImage)] = []
        var none = rest; none.compare = true
        r.look = none
        try? await Task.sleep(nanoseconds: 250_000_000)
        if let im = await r.grab(), let small = await im.byPreparingThumbnail(ofSize: CGSize(width: 330, height: 440)) {
            cells.append((Film(id: "NONE", name: "no film", about: "", family: "classic"), small))
        }
        r.look = rest
        for f in Films.all {
            r.film = f
            try? await Task.sleep(nanoseconds: 250_000_000)
            if let im = await r.grab(), let small = await im.byPreparingThumbnail(ofSize: CGSize(width: 330, height: 440)) { cells.append((f, small)) }
        }
        await MainActor.run { cam.endDevelop() }
        r.film = current; r.look = look
        if let recipeWas { ud.set(recipeWas, forKey: "recipeNow") }
        if let lutWas { ud.set(lutWas, forKey: "lutNow") }
        if let stampWas { ud.set(stampWas, forKey: "dateStamp") } else { ud.removeObject(forKey: "dateStamp") }
        guard !cells.isEmpty else { return nil }
        return draw(cells, title: title + "  ·  colour chart")
    }

    /// (8 Dec, Pulkit: "build the color check button") Every film on every camera, on one known picture (colour_check.png:
    /// greys, six skin tones in light and in cool shade, sky, leaves, yellow, red, and four night lights on dark), one sheet
    /// per camera. Each camera's own effects are on, the sliders otherwise at rest, no look. The first cell of each sheet
    /// is the picture with no film, so every tile can be measured against it. Everything is put back after.
    static func makeColourCheck(cam: CameraModel, current: Film, look: Look, progress: @escaping (String) -> Void) async -> [UIImage] {
        guard let r = cam.renderer, let url = Bundle.main.url(forResource: "colour_check", withExtension: "png"),
              let pic = UIImage(contentsOfFile: url.path) else { return [] }
        let ud = UserDefaults.standard
        let camWas = ud.string(forKey: "cam"), recipeWas = ud.string(forKey: "recipeNow"), lutWas = ud.string(forKey: "lutNow"), stampWas = ud.object(forKey: "dateStamp")
        ud.set("", forKey: "recipeNow"); ud.set("", forKey: "lutNow"); ud.set(false, forKey: "dateStamp")
        guard await MainActor.run(body: { cam.beginDevelop(pic) }) != nil else { r.look = look; return [] }
        try? await Task.sleep(nanoseconds: 400_000_000)
        var sheets: [UIImage] = []
        for c in Cameras.usable {
            await MainActor.run { progress("Colour check: \(c.name)") }
            ud.set(c.id, forKey: "cam")
            var rest = Look(); rest.leak = false; rest.autoExposure = false
            rest = RecipeCode.apply(c.vals ?? [:], to: rest)
            var cells: [(Film, UIImage)] = []
            var none = rest; none.compare = true
            r.look = none
            try? await Task.sleep(nanoseconds: 300_000_000)
            if let im = await r.grab(), let small = await im.byPreparingThumbnail(ofSize: CGSize(width: 330, height: 440)) {
                cells.append((Film(id: "NONE", name: "no film", about: "", family: "classic"), small))
            }
            r.look = rest
            for f in Films.all {
                r.film = f
                try? await Task.sleep(nanoseconds: 250_000_000)
                if let im = await r.grab(), let small = await im.byPreparingThumbnail(ofSize: CGSize(width: 330, height: 440)) { cells.append((f, small)) }
            }
            if !cells.isEmpty { sheets.append(draw(cells, title: "Colour check  ·  \(c.name)")) }
        }
        await MainActor.run { cam.endDevelop() }
        if let camWas { ud.set(camWas, forKey: "cam") } else { ud.removeObject(forKey: "cam") }
        r.film = current; r.look = look
        if let recipeWas { ud.set(recipeWas, forKey: "recipeNow") }
        if let lutWas { ud.set(lutWas, forKey: "lutNow") }
        if let stampWas { ud.set(stampWas, forKey: "dateStamp") } else { ud.removeObject(forKey: "dateStamp") }
        return sheets
    }

    static func make(cam: CameraModel, current: Film, title: String) async -> UIImage? {
        guard let r = cam.renderer else { return nil }
        cam.pause(true)
        var cells: [(Film, UIImage)] = []
        for f in Films.all {
            r.film = f
            try? await Task.sleep(nanoseconds: 170_000_000)                 // a few frames, so the film has settled
            let im = await r.grab()
            if let small = await im?.byPreparingThumbnail(ofSize: CGSize(width: 330, height: 440)) { cells.append((f, small)) }
        }
        r.film = current
        try? await Task.sleep(nanoseconds: 120_000_000)
        cam.pause(false)
        guard !cells.isEmpty else { return nil }
        return draw(cells, title: title)
    }

    static func draw(_ cells: [(Film, UIImage)], title: String) -> UIImage {
        let cols = 5, cw: CGFloat = 330, ch: CGFloat = 440, label: CGFloat = 46, gap: CGFloat = 10, head: CGFloat = 70
        let rows = (cells.count + cols - 1) / cols
        let size = CGSize(width: CGFloat(cols) * cw + CGFloat(cols + 1) * gap, height: head + CGFloat(rows) * (ch + label + gap) + gap)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            UIColor.black.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            let white: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 26, weight: .semibold), .foregroundColor: UIColor.white]
            let grey: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 22, weight: .regular), .foregroundColor: UIColor(white: 0.6, alpha: 1)]
            let f = DateFormatter(); f.dateFormat = "d MMM yyyy, HH:mm"
            NSAttributedString(string: "Reel 8 test sheet", attributes: white).draw(at: CGPoint(x: gap, y: 12))
            NSAttributedString(string: title + "  ·  " + f.string(from: Date()), attributes: grey).draw(at: CGPoint(x: gap + 250, y: 15))
            for (k, cell) in cells.enumerated() {
                let x = gap + CGFloat(k % cols) * (cw + gap), y = head + CGFloat(k / cols) * (ch + label + gap)
                let box = CGRect(x: x, y: y, width: cw, height: ch)
                // the picture fills its box, cut evenly at the edges if its shape differs
                let s = max(cw / max(cell.1.size.width, 1), ch / max(cell.1.size.height, 1))
                let w = cell.1.size.width * s, h = cell.1.size.height * s
                ctx.cgContext.saveGState(); ctx.cgContext.clip(to: box)
                cell.1.draw(in: CGRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h))
                ctx.cgContext.restoreGState()
                NSAttributedString(string: cell.0.name, attributes: white).draw(at: CGPoint(x: x + 2, y: y + ch + 6))
                let idW = (cell.0.id as NSString).size(withAttributes: grey).width
                NSAttributedString(string: cell.0.id, attributes: grey).draw(at: CGPoint(x: x + cw - idW - 2, y: y + ch + 9))
            }
        }
    }
}

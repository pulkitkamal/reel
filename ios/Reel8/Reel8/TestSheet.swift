import SwiftUI
import UIKit

/// (5 Dec, Pulkit: "let's do 1...") The test sheet: every film on the very same picture, side by side with its name, saved
/// as one image. It exists so the films can be judged and tuned from what the phone really makes, not from guesses.
/// Press and hold the film's name at the top left of the picture to make one. The picture on screen holds still for
/// the few seconds it takes; nothing else about the app changes.
enum TestSheet {
    static func make(cam: CameraModel, current: Film, title: String) async -> UIImage? {
        guard let r = cam.renderer else { return nil }
        r.quiet = true; cam.holdPicture(true)
        var cells: [(Film, UIImage)] = []
        for f in Films.all {
            r.film = f
            try? await Task.sleep(nanoseconds: 170_000_000)                 // a few frames, so the film has settled
            let im: UIImage? = await withCheckedContinuation { c in r.takePhoto { c.resume(returning: $0) } }
            if let small = await im?.byPreparingThumbnail(ofSize: CGSize(width: 330, height: 440)) { cells.append((f, small)) }
        }
        r.film = current
        cam.holdPicture(false)
        try? await Task.sleep(nanoseconds: 120_000_000)
        r.quiet = false
        guard !cells.isEmpty else { return nil }
        return draw(cells, title: title)
    }

    private static func draw(_ cells: [(Film, UIImage)], title: String) -> UIImage {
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

import UIKit

/// Optional finish for saved photos (3 Dec), chosen in Settings › More › Photo frame:
/// 0 none; 1 film — the picture on a strip of Super 8, black edges with a sprocket hole at the side;
/// 2 date — an orange date in the corner, as an old camera's data back printed it.
enum PhotoFrame {
    static func apply(_ img: UIImage, style: Int, date: Date = Date()) -> UIImage {
        switch style {
        case 1: return film(img)
        case 2: return dated(img, date)
        default: return img
        }
    }

    private static func film(_ img: UIImage) -> UIImage {
        let w = img.size.width, h = img.size.height
        let side = w * 0.16, edge = w * 0.04                 // the sprocket side is wider, as on real Super 8
        let size = CGSize(width: w + side + edge, height: h + edge * 2)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = img.scale; fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            UIColor(white: 0.04, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            // the picture, its corners slightly rounded as a film gate leaves them
            let pr = CGRect(x: side, y: edge, width: w, height: h)
            UIBezierPath(roundedRect: pr, cornerRadius: w * 0.02).addClip()
            img.draw(in: pr)
            ctx.cgContext.resetClip()
            // one sprocket hole beside each frame line (top and bottom), and one level with the middle of the frame
            let hw = side * 0.42, hh = h * 0.07, hx = (side - hw) / 2
            UIColor(white: 0.93, alpha: 1).setFill()
            for cy in [edge, edge + h / 2, edge + h] {
                UIBezierPath(roundedRect: CGRect(x: hx, y: cy - hh / 2, width: hw, height: hh), cornerRadius: hw * 0.25).fill()
            }
        }
    }

    private static func dated(_ img: UIImage, _ date: Date) -> UIImage {
        let w = img.size.width, h = img.size.height
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = img.scale; fmt.opaque = true
        let f = DateFormatter(); f.dateFormat = "d  M  ''yy"
        let text = f.string(from: date) as NSString
        let fs = w * 0.045
        let font = UIFont.monospacedDigitSystemFont(ofSize: fs, weight: .bold)
        let orange = UIColor(red: 1, green: 0.56, blue: 0.1, alpha: 0.92)
        return UIGraphicsImageRenderer(size: img.size, format: fmt).image { ctx in
            img.draw(in: CGRect(origin: .zero, size: img.size))
            let shadow = NSShadow(); shadow.shadowColor = UIColor(red: 1, green: 0.35, blue: 0, alpha: 0.8); shadow.shadowBlurRadius = fs * 0.35
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: orange, .shadow: shadow, .kern: fs * 0.08]
            let ts = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: w - ts.width - w * 0.06, y: h - ts.height - h * 0.045), withAttributes: attrs)
        }
    }
}

import UIKit
import CoreImage
import CoreVideo

/// (4 Dec) Bring in your own photo: it is turned into the same kind of picture the camera hands over, shown to the
/// film in place of the camera's picture, and photographed through the film. So an imported photo gets exactly
/// the look the camera would have given it.
enum PhotoImport {
    /// The photo, upright, as a camera-style picture (8-bit, full range), its long side at most maxSide.
    static func pixelBuffer(from image: UIImage, maxSide: CGFloat = 1920) -> CVPixelBuffer? {
        let s = image.size
        guard s.width > 0, s.height > 0 else { return nil }
        let k = min(1, maxSide / max(s.width, s.height))
        var w = Int((s.width * k).rounded()), h = Int((s.height * k).rounded())
        w -= w % 2; h -= h % 2
        guard w > 1, h > 1 else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let upright = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: w, height: h))            // draw() turns the photo the right way up
        }
        guard let cg = upright.cgImage else { return nil }
        var out: CVPixelBuffer?
        let attrs: [CFString: Any] = [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attrs as CFDictionary, &out)
        guard let pb = out else { return nil }
        // the film reads colour the way video stores it (BT.709), so the picture is written that way
        CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
        // (10 Dec, found with the test chart) the picture was written with video's own brightness curve, and the film then read
        // it back with a plain 2.2 curve: mid grey came in a third of a stop too dark and the shadows half a stop, on the
        // chart and on every photo brought in to develop. It is written with the screen's curve (sRGB) now, which 2.2 matches.
        CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
        CIContext().render(CIImage(cgImage: cg), to: pb)
        return pb
    }

    /// The film frame's size for a photo of this shape: 1152 on its short side where it can be, never over 2048.
    static func frameSize(width w: Int, height h: Int) -> (Int, Int) {
        let even = { (v: Double) in max(2, Int((v / 2).rounded()) * 2) }
        if h >= w { return (1152, min(2048, even(1152 * Double(h) / Double(w)))) }
        return (min(2048, even(1152 * Double(w) / Double(h))), 1152)
    }
}


/// (10 Dec, Pulkit: "every step has a clear metric"; and "yes" to a hidden test chart) A drawn chart that takes the camera's
/// place, so the phone's own picture can be measured against the film reference, step by step. 1152 x 1536, top to bottom:
/// eleven grey bands (grain and tone, dark to bright), the 24 colours of a colour checker (colour), a slanted black and
/// white edge and bars of 16, 8, 6, 4, 3 and 2 dots (sharpness), and white dots and a bar on black (glow round lights).
enum TestChart {
    static let greys: [CGFloat] = [0, 0.05, 0.10, 0.18, 0.25, 0.35, 0.46, 0.60, 0.75, 0.90, 1]
    static let patches: [(CGFloat, CGFloat, CGFloat)] = [
        (115, 82, 68), (194, 150, 130), (98, 122, 157), (87, 108, 67), (133, 128, 177), (103, 189, 170),
        (214, 126, 44), (80, 91, 166), (193, 90, 99), (94, 60, 108), (157, 188, 64), (224, 163, 46),
        (56, 61, 150), (70, 148, 73), (175, 54, 60), (231, 199, 31), (187, 86, 149), (8, 133, 161),
        (243, 243, 242), (200, 200, 200), (160, 160, 160), (122, 122, 121), (85, 85, 85), (52, 52, 52)]
    static func image() -> UIImage {
        let W: CGFloat = 1152, H: CGFloat = 1536
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: f).image { r in
            let c = r.cgContext
            c.setShouldAntialias(false)
            // grey bands, 70 high
            for (i, g) in greys.enumerated() {
                c.setFillColor(UIColor(red: g, green: g, blue: g, alpha: 1).cgColor)
                c.fill(CGRect(x: 0, y: CGFloat(i) * 70, width: W, height: 70))
            }
            // colours, six across, four down, each 192 x 96
            for (i, p) in patches.enumerated() {
                c.setFillColor(UIColor(red: p.0 / 255, green: p.1 / 255, blue: p.2 / 255, alpha: 1).cgColor)
                c.fill(CGRect(x: CGFloat(i % 6) * 192, y: 770 + CGFloat(i / 6) * 96, width: 192, height: 96))
            }
            // sharpness: white ground, a black block turned 5 degrees (its edges are the slanted edges), then bars
            c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 0, y: 1154, width: W, height: 192))
            c.saveGState()
            c.clip(to: CGRect(x: 0, y: 1154, width: 576, height: 192))
            c.setShouldAntialias(true)
            c.translateBy(x: 288, y: 1250); c.rotate(by: 5 * .pi / 180)
            c.setFillColor(UIColor.black.cgColor); c.fill(CGRect(x: -150, y: -60, width: 300, height: 120))
            c.restoreGState()
            c.setShouldAntialias(false)
            c.setFillColor(UIColor.black.cgColor)
            var x: CGFloat = 600
            for period in [16, 8, 6, 4, 3, 2] as [CGFloat] {
                var k: CGFloat = 0
                while k * period < 80 { c.fill(CGRect(x: x + k * period, y: 1174, width: (period / 2).rounded(.down) < 1 ? 1 : (period / 2).rounded(.down), height: 152)); k += 1 }
                x += 90
            }
            // lights on black: dots 2, 4, 8 and 16 across, and a bar
            c.setFillColor(UIColor.black.cgColor); c.fill(CGRect(x: 0, y: 1346, width: W, height: 190))
            c.setFillColor(UIColor.white.cgColor)
            c.setShouldAntialias(true)
            var lx: CGFloat = 140
            for d in [2, 4, 8, 16] as [CGFloat] { c.fillEllipse(in: CGRect(x: lx - d / 2, y: 1441 - d / 2, width: d, height: d)); lx += 190 }
            c.setShouldAntialias(false)
            c.fill(CGRect(x: 900, y: 1386, width: 120, height: 110))
        }
    }
}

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
        CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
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

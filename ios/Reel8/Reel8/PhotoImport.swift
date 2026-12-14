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

/// (10 Dec, Pulkit: "would you be able to run this by yourself?" - yes) Measures a developed test chart on the phone, the
/// same way the chart pictures were measured by hand: tones, colours, grain, bars and edges. One film gives two short
/// lines of whole numbers, printed in Xcode, so a run needs nobody at the phone. Only ever started from Xcode.
enum ChartMeter {
    /// (10 Dec) the self-test runs by itself only in a build where this is true. It is false in every build left on the
    /// phone for use: a test that starts while Pulkit is filming would change films under him.
    static let runOnLaunch = true      // (14 Dec) TEST build: the button check (buttonMode) runs once at launch; false again after
    static let stocks = ["500T", "50D", "V50D", "200T", "VERITA", "EKTAR", "P400", "GOLD", "400H", "K64", "100D", "VELVIA", "P160", "P800", "C200", "PROVIA", "ZEST", "SAGE"]
    /// (11 Dec, Pulkit: the same measuring for Super 8) which camera a test build reads, and that camera's films
    static let testCam = "16mm"
    static let showList: [(String, String)] = [("16mm", "500T@live"), ("16mm", "500T@offs@live"), ("16mm", "500T@offb@live"), ("16mm", "500T@offg@live"), ("16mm", "500T@offsbg@live"), ("16mm", "CHAI@live"), ("super8", "500T_B@live")]
    static let liveAfter = false        // (11 Dec) after the quick lines, hold the camera's own view (plain, then HDR) on the screen
    static let quick = true             // (11 Dec) only the films' chart lines: no camera card, speed or test clips (keeps the phone cool)
    /// (11 Dec, Pulkit: clips choppy since last night) a test build that only films short clips on 8mm, 8mm B and 16mm
    /// and prints how many pictures a second each really got
    static let speedMode = false
    static let speedBlur = true         // (11 Dec) the speed test runs with motion blur on
    static let speedList: [(String, String)] = [("super8", "500T"), ("16mm", "500T")]
    /// (11 Dec, Pulkit agreed: "a quick button check") a test build that switches every camera control and measures it
    static let buttonMode = true
    static let showMode = false         // (11 Dec) a test build that only holds the charts on the screen to be looked at
    static func stocksFor(_ cam: String) -> [String] { cam == "16mm" ? stocks : ["500T_B", "200T_B", "50D_B", "V50D", "EKTAR_B", "K64_B", "P400_B", "500T_B"] }      // "50D" is the film shown as Vision3 250D
    /// what each of the 24 colours should come out as (red, green, blue in thousandths): 500T from the reference's own
    /// render of the chart, the rest from that film's reference table
    static let colours: [String: [Int]] = [
        "500T": [455, 195, 99, 761, 521, 437, 171, 471, 578, 289, 348, 95, 447, 511, 670, 211, 654, 630, 718, 347, 82, 61, 339, 498, 614, 147, 350, 255, 114, 417, 659, 570, 107, 777, 483, 104, 24, 229, 400, 113, 437, 137, 531, 83, 189, 812, 580, 123, 585, 158, 560, 46, 446, 510, 807, 791, 748, 742, 726, 695, 630, 618, 602, 465, 467, 459, 240, 272, 270, 60, 88, 76],
        "50D": [504, 215, 127, 790, 540, 464, 105, 456, 546, 241, 366, 119, 445, 518, 676, 114, 597, 590, 744, 365, 87, 40, 319, 462, 647, 163, 374, 315, 127, 396, 643, 591, 116, 802, 510, 108, 21, 200, 373, 55, 410, 198, 554, 87, 239, 829, 599, 120, 633, 172, 517, 34, 398, 465, 809, 795, 753, 744, 730, 702, 635, 625, 610, 480, 482, 477, 247, 287, 288, 57, 89, 78],
        "V50D": [507, 227, 142, 799, 545, 464, 116, 467, 569, 253, 383, 132, 451, 515, 694, 107, 601, 597, 746, 371, 86, 39, 314, 464, 646, 159, 362, 311, 125, 395, 652, 600, 112, 807, 517, 108, 21, 197, 380, 45, 411, 209, 543, 82, 218, 837, 611, 120, 628, 162, 516, 34, 405, 479, 818, 806, 768, 757, 745, 717, 646, 637, 620, 484, 487, 481, 254, 298, 304, 57, 97, 93],
        "200T": [472, 213, 126, 771, 534, 460, 179, 483, 591, 319, 375, 95, 460, 512, 684, 182, 647, 606, 732, 365, 86, 62, 332, 498, 606, 138, 352, 268, 112, 417, 676, 587, 107, 792, 506, 107, 23, 206, 386, 91, 415, 116, 515, 76, 200, 829, 606, 126, 574, 137, 538, 33, 411, 466, 811, 799, 754, 745, 733, 702, 636, 626, 609, 481, 483, 477, 257, 297, 300, 61, 100, 89],
        "250D": [504, 215, 127, 790, 540, 464, 105, 456, 546, 241, 366, 119, 445, 518, 676, 114, 597, 590, 744, 365, 87, 40, 319, 462, 647, 163, 374, 315, 127, 396, 643, 591, 116, 802, 510, 108, 21, 200, 373, 55, 410, 198, 554, 87, 239, 829, 599, 120, 633, 172, 517, 34, 398, 465, 809, 795, 753, 744, 730, 702, 635, 625, 610, 480, 482, 477, 247, 287, 288, 57, 89, 78],
        "VERITA": [493, 206, 128, 782, 532, 461, 112, 463, 557, 256, 368, 110, 450, 521, 684, 117, 595, 587, 734, 360, 81, 38, 334, 467, 629, 144, 366, 322, 120, 402, 623, 569, 104, 788, 495, 99, 22, 238, 394, 45, 393, 187, 549, 85, 231, 813, 584, 112, 627, 165, 520, 34, 408, 472, 803, 789, 757, 734, 721, 705, 626, 617, 608, 479, 482, 477, 260, 299, 303, 46, 82, 82],
        "EKTAR": [503, 161, 85, 821, 500, 429, 73, 462, 546, 194, 340, 85, 418, 541, 718, 85, 581, 586, 715, 284, 68, 38, 356, 483, 628, 124, 315, 302, 106, 394, 671, 567, 99, 799, 456, 92, 26, 242, 414, 39, 376, 152, 580, 87, 164, 837, 563, 106, 634, 148, 512, 44, 457, 509, 836, 807, 781, 776, 750, 736, 664, 643, 637, 484, 486, 477, 201, 258, 261, 26, 50, 42],
        "P400": [500, 185, 111, 821, 510, 461, 98, 469, 558, 247, 345, 86, 426, 530, 707, 134, 634, 604, 736, 313, 76, 38, 346, 473, 638, 133, 361, 302, 121, 397, 671, 581, 104, 806, 464, 97, 22, 258, 402, 66, 406, 140, 575, 85, 238, 848, 576, 112, 645, 159, 527, 37, 436, 471, 840, 807, 776, 776, 746, 728, 654, 635, 624, 477, 478, 473, 230, 279, 278, 31, 66, 54],
        "GOLD": [516, 185, 88, 825, 511, 446, 104, 461, 552, 178, 331, 90, 465, 530, 692, 154, 642, 624, 735, 311, 74, 47, 337, 480, 657, 141, 313, 352, 125, 379, 617, 572, 103, 808, 475, 98, 22, 219, 384, 77, 415, 137, 588, 87, 152, 840, 586, 114, 677, 181, 510, 37, 403, 472, 837, 805, 769, 775, 742, 721, 653, 632, 621, 475, 474, 470, 217, 267, 258, 31, 62, 43],
        "400H": [495, 202, 100, 806, 538, 466, 104, 467, 567, 286, 375, 94, 434, 517, 702, 102, 595, 596, 738, 344, 77, 36, 318, 467, 620, 132, 333, 260, 98, 386, 697, 583, 104, 805, 490, 99, 22, 188, 381, 44, 394, 176, 538, 76, 151, 842, 582, 111, 594, 134, 503, 34, 412, 486, 830, 805, 777, 770, 745, 729, 659, 641, 634, 489, 491, 485, 242, 288, 283, 49, 77, 58],
        "K64": [514, 214, 182, 753, 554, 514, 203, 513, 568, 308, 444, 191, 492, 530, 628, 221, 674, 626, 736, 400, 154, 92, 373, 491, 587, 143, 327, 351, 118, 315, 634, 672, 207, 795, 579, 193, 44, 227, 380, 148, 557, 282, 474, 55, 183, 814, 678, 204, 589, 162, 435, 81, 469, 506, 781, 774, 746, 733, 725, 701, 638, 631, 614, 502, 494, 471, 324, 318, 299, 128, 113, 105],
        "100D": [538, 254, 187, 786, 603, 517, 158, 461, 566, 319, 415, 162, 479, 526, 675, 127, 564, 582, 782, 472, 149, 47, 304, 460, 647, 201, 380, 353, 132, 364, 675, 667, 172, 844, 634, 179, 19, 174, 349, 57, 410, 224, 484, 51, 196, 867, 715, 184, 635, 217, 537, 31, 347, 432, 814, 806, 800, 759, 756, 738, 651, 649, 631, 507, 495, 475, 322, 314, 299, 122, 112, 105],
        "VELVIA": [592, 218, 143, 823, 626, 523, 130, 467, 601, 263, 431, 142, 495, 526, 737, 168, 651, 666, 803, 484, 130, 52, 294, 509, 651, 146, 355, 357, 73, 364, 697, 729, 176, 860, 684, 167, 54, 124, 450, 68, 490, 264, 512, 43, 154, 875, 759, 179, 642, 159, 566, 44, 358, 503, 820, 824, 816, 790, 790, 776, 692, 689, 676, 516, 503, 490, 298, 293, 277, 66, 62, 70],
    ]
    static var debugged: Bool {
        var info = kinfo_proc(); var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return false }
        return (info.kp_proc.p_flag & P_TRACED) != 0
    }
    /// (10 Dec, lens and camera steps) a flat grey picture with a black square in the middle and a white bar near the right
    /// edge, to read what the camera body and lens do: dark corners, wobble, flicker, colour fringe
    static func cameraCard() -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 1152, height: 1536), format: f).image { r in
            let c = r.cgContext
            c.setShouldAntialias(false)
            c.setFillColor(UIColor(white: 0.46, alpha: 1).cgColor); c.fill(CGRect(x: 0, y: 0, width: 1152, height: 1536))
            c.setFillColor(UIColor.black.cgColor); c.fill(CGRect(x: 528, y: 720, width: 96, height: 96))
            c.setFillColor(UIColor(white: 0.9, alpha: 1).cgColor); c.fill(CGRect(x: 1000, y: 600, width: 40, height: 300))
        }
    }
    static func pixels(_ image: UIImage) -> [UInt8]? {
        let W = 1152, H = 1536
        guard let cg = image.cgImage else { return nil }
        var px = [UInt8](repeating: 0, count: W * H * 4)
        let ok: Bool = px.withUnsafeMutableBytes { p in
            guard let c = CGContext(data: p.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H)); return true
        }
        return ok ? px : nil
    }
    /// one frame of the camera card: centre brightness, four corners, where the black square sits, and how far apart the
    /// red and blue edges of the white bar are
    static func cameraFrame(_ px: [UInt8]) -> [Float] {
        let W = 1152
        func ch(_ x: Int, _ y: Int, _ k: Int) -> Float { Float(px[(y * W + x) * 4 + k]) / 255 }
        func lum(_ x: Int, _ y: Int) -> Float { 0.2126 * ch(x, y, 0) + 0.7152 * ch(x, y, 1) + 0.0722 * ch(x, y, 2) }
        func box(_ x0: Int, _ y0: Int, _ w: Int, _ h: Int) -> Float {
            var s: Float = 0
            for y in y0..<(y0 + h) { for x in x0..<(x0 + w) { s += lum(x, y) } }
            return s / Float(w * h)
        }
        let centre: Float = box(250, 690, 200, 160)
        let corners: [Float] = [box(70, 90, 60, 60), box(1022, 90, 60, 60), box(70, 1386, 60, 60), box(1022, 1386, 60, 60)]
        let mids: [Float] = [box(546, 60, 60, 60), box(60, 738, 60, 60)]          // middle of the top edge, middle of the left edge
        var sw: Float = 0, sx: Float = 0, sy: Float = 0
        for y in 670..<866 { for x in 478..<674 {
            let d: Float = max(0, centre * 0.5 - lum(x, y))
            sw += d; sx += d * Float(x); sy += d * Float(y)
        } }
        let cx: Float = sw > 0 ? sx / sw : 0, cy: Float = sw > 0 ? sy / sw : 0
        func crossing(_ k: Int) -> Float {                       // where this colour crosses half way up the bar's left edge
            var row = [Float](repeating: 0, count: 120)
            for x in 0..<120 { var s: Float = 0; for y in 650..<850 { s += ch(940 + x, y, k) }; row[x] = s / 200 }
            var lo: Float = 0, hi: Float = 0
            for i in 0..<15 { lo += row[i] / 15 }
            var top: Float = 0
            for v in row { top = max(top, v) }
            hi = top
            let half: Float = (lo + hi) / 2
            for x in 1..<120 where row[x] >= half && row[x - 1] < half { return Float(x - 1) + (half - row[x - 1]) / (row[x] - row[x - 1]) }
            return 0
        }
        // dust and specks: dots far from their own 8 by 8 block's average (six times the grain), away from the square and bar
        var specks: Float = 0
        for by in stride(from: 152, to: 1376, by: 8) { for bx in stride(from: 152, to: 944, by: 8) {
            if bx > 460 && bx < 690 && by > 650 && by < 880 { continue }
            var m: Float = 0
            for y in 0..<8 { for x in 0..<8 { m += lum(bx + x, by + y) } }
            m /= 64
            for y in 0..<8 { for x in 0..<8 { if abs(lum(bx + x, by + y) - m) > 0.18 { specks += 1 } } }
        } }
        return [centre] + corners + mids + [cx, cy, crossing(0), crossing(1), crossing(2), specks]
    }
    static func cameraLines(_ frames: [[Float]]) -> [String] {
        guard let f0 = frames.first, f0.count == 13 else { return ["R8C nothing read"] }
        let n = Float(frames.count)
        func mean(_ i: Int) -> Float { var s: Float = 0; for f in frames { s += f[i] }; return s / n }
        func sd(_ i: Int) -> Float { let m = mean(i); var s: Float = 0; for f in frames { s += (f[i] - m) * (f[i] - m) }; return (s / n).squareRoot() }
        func k(_ v: Float, _ by: Float) -> String { String(Int((v * by).rounded())) }
        let tones: String = (0..<7).map { k(mean($0), 1000) }.joined(separator: " ")
        let rb: Float = mean(9) - mean(11), rg: Float = mean(9) - mean(10)
        return ["R8C n\(frames.count) centre,corners4,top,left \(tones) flicker \(k(sd(0), 10000)) wobble x \(k(sd(7), 100)) y \(k(sd(8), 100)) square \(k(mean(7), 10)) \(k(mean(8), 10)) fringe r-b \(k(rb, 100)) r-g \(k(rg, 100)) specks \(k(mean(12), 1)) most \(Int(frames.map { $0[12] }.max() ?? 0))"]
    }
    static func lines(_ image: UIImage, stock: String, ref: Bool) -> [String] {
        let W = 1152, H = 1536
        guard let cg = image.cgImage, let px = pixels(image) else { return ["R8T \(stock) no picture"] }
        func rgb(_ x: Int, _ y: Int) -> (Float, Float, Float) {
            let i = (y * W + x) * 4
            return (Float(px[i]) / 255, Float(px[i + 1]) / 255, Float(px[i + 2]) / 255)
        }
        func lum(_ x: Int, _ y: Int) -> Float { let c = rgb(x, y); return 0.2126 * c.0 + 0.7152 * c.1 + 0.0722 * c.2 }
        func colMeans(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int) -> [Float] {
            var o = [Float](repeating: 0, count: x1 - x0)
            for x in x0..<x1 { var s: Float = 0; for y in y0..<y1 { s += lum(x, y) }; o[x - x0] = s / Float(y1 - y0) }
            return o
        }
        func pct(_ v: [Float], _ q: Float) -> Float {
            let s = v.sorted(); let p: Float = q / 100 * Float(s.count - 1); let i = Int(p); let f: Float = p - Float(i)
            return i + 1 < s.count ? s[i] * (1 - f) + s[i + 1] * f : s[i]
        }
        // the eleven grey bands: brightness, grain (what is left once each 8 by 8 block's average is taken away), and how
        // alike neighbouring dots of that grain are
        var tone: [Int] = [], grain: [Int] = [], alike: [Int] = []
        for b in 0..<11 {
            let y0 = b * 70 + 14, x0 = 120, bw = 904, bh = 40
            var hp = [Float](repeating: 0, count: bw * bh), sum: Float = 0
            for by in stride(from: 0, to: bh, by: 8) { for bx in stride(from: 0, to: bw, by: 8) {
                var m: Float = 0
                for y in 0..<8 { for x in 0..<8 { m += lum(x0 + bx + x, y0 + by + y) } }
                m /= 64; sum += m
                for y in 0..<8 { for x in 0..<8 { hp[(by + y) * bw + bx + x] = lum(x0 + bx + x, y0 + by + y) - m } }
            } }
            var v: Float = 0; for h in hp { v += h * h }; v /= Float(hp.count)
            var ch: Float = 0, cv: Float = 0
            for y in 0..<bh { for x in 0..<(bw - 1) { ch += hp[y * bw + x] * hp[y * bw + x + 1] } }
            for y in 0..<(bh - 1) { for x in 0..<bw { cv += hp[y * bw + x] * hp[(y + 1) * bw + x] } }
            ch /= Float(bh * (bw - 1)); cv /= Float((bh - 1) * bw)
            let tn: Float = sum / Float((bw / 8) * (bh / 8)) * 1000, gn: Float = v.squareRoot() * 10000
            tone.append(Int(tn.rounded())); grain.append(Int(gn.rounded()))
            let al: Float = v > 0 ? (ch + cv) / 2 / v * 100 : 0
            alike.append(Int(al.rounded()))
        }
        // the 24 colours against what they should be
        var miss: Float = 0, worst: Float = 0, worstAt = 0
        var greyRow: [Int] = []
        var skinGrey: [String] = []
        let want = colours[FilmRenderer.r16Name(stock)] ?? []
        for i in 0..<24 {
            let x0 = (i % 6) * 192 + 40, y0 = 770 + (i / 6) * 96 + 20
            var r: Float = 0, g: Float = 0, b: Float = 0
            for y in y0..<(y0 + 56) { for x in x0..<(x0 + 112) { let c = rgb(x, y); r += c.0; g += c.1; b += c.2 } }
            let n = Float(56 * 112); r /= n; g /= n; b /= n
            if want.count == 72 {
                let dr: Float = abs(r - Float(want[i * 3]) / 1000), dg: Float = abs(g - Float(want[i * 3 + 1]) / 1000), db: Float = abs(b - Float(want[i * 3 + 2]) / 1000)
                let d: Float = max(dr, max(dg, db))
                miss += d / 24; if d > worst { worst = d; worstAt = i }
            }
            if i == 21 { greyRow = [Int((r * 1000).rounded()), Int((g * 1000).rounded()), Int((b * 1000).rounded())] }
            // (11 Dec, Pulkit: "skin colours lean towards magenta", pink in shadows) the two skin patches and the three
            // darkest greys, as they came out and as the reference has them
            if [0, 1, 21, 22, 23].contains(i) {
                let w3 = want.count == 72 ? "\(want[i * 3]),\(want[i * 3 + 1]),\(want[i * 3 + 2])" : "-"
                skinGrey.append("\(Int((r * 1000).rounded())),\(Int((g * 1000).rounded())),\(Int((b * 1000).rounded()))/\(w3)")
            }
        }
        // bars 16, 8, 6, 4, 3 dots wide: how far they swing between dark and bright
        var bars: [Int] = []
        for k in 0..<5 { let m = colMeans(600 + k * 90, 678 + k * 90, 1190, 1310); let sw: Float = (pct(m, 92) - pct(m, 8)) * 100; bars.append(Int(sw.rounded())) }
        // the edges between colour patches: how much of a 16, 8, 6, 4, 3 dot wave gets across, and the edge's width
        var mtf = [Float](repeating: 0, count: 5), wid: Float = 0, edges = 0
        let pers: [Float] = [16, 8, 6, 4, 3]
        for row0 in [770, 866, 962, 1058] { for xe in [192, 384, 576, 768, 960] {
            let p = colMeans(xe - 40, xe + 40, row0 + 12, row0 + 84)
            var lo: Float = 0, hi: Float = 0
            for i in 0..<12 { lo += p[i] / 12; hi += p[68 + i] / 12 }
            let step: Float = hi - lo
            if abs(step) < 0.12 { continue }
            var d = [Float](repeating: 0, count: 79)
            for i in 0..<79 { d[i] = (p[i + 1] - p[i]) / step }
            var c = 0, best: Float = -1
            for i in 0..<79 {
                let before: Float = i > 0 ? d[i - 1] : 0, after: Float = i < 78 ? d[i + 1] : 0
                let a: Float = abs((before + d[i] + after) / 3)
                if a > best { best = a; c = i }
            }
            if c < 20 || c > 58 { continue }
            var l = [Float](repeating: 0, count: 41), s: Float = 0
            for n in 0..<41 { let win: Float = 0.5 - 0.5 * cos(2 * Float.pi * Float(n) / 40); l[n] = d[c - 20 + n] * win; s += l[n] }
            if s == 0 { continue }
            for n in 0..<41 { l[n] /= s }
            for (j, per) in pers.enumerated() {
                let k: Float = (240 / per).rounded(); var re: Float = 0, im: Float = 0
                for n in 0..<41 { let a: Float = 2 * Float.pi * k * Float(n) / 240; re += l[n] * cos(a); im -= l[n] * sin(a) }
                mtf[j] += (re * re + im * im).squareRoot()
            }
            var i10 = 0, i90 = 0, got10 = false, got90 = false
            for i in 0..<80 { let v: Float = (p[i] - lo) / step; if !got10 && v > 0.1 { i10 = i; got10 = true }; if !got90 && v > 0.9 { i90 = i; got90 = true } }
            wid += Float(i90 - i10); edges += 1
        } }
        if edges > 0 { mtf = mtf.map { $0 / Float(edges) }; wid /= Float(edges) }
        // (10 Dec, glow round lights) the white block on black: its own colour, then the colour 2, 4, 8, 16, 32 and 64 dots
        // outside its left edge (found by where the brightness crosses half), in thousandths
        var halo: [Int] = []
        do {
            var r = [Float](repeating: 0, count: 300), g = r, b = r
            for x in 0..<300 { for y in 1400..<1480 { let c = rgb(700 + x, y); r[x] += c.0 / 80; g[x] += c.1 / 80; b[x] += c.2 / 80 } }
            var br: Float = 0, bg: Float = 0, bb: Float = 0
            for x in 240..<270 { br += r[x] / 30; bg += g[x] / 30; bb += b[x] / 30 }
            var e = 200
            for x in 100..<260 where g[x] > bg * 0.5 { e = x; break }
            halo = [Int((br * 1000).rounded()), Int((bg * 1000).rounded()), Int((bb * 1000).rounded())]
            for d in [2, 4, 8, 16, 32, 64] {
                let x = max(1, e - d)
                halo.append(Int(((r[x] + r[x - 1]) * 500).rounded())); halo.append(Int(((g[x] + g[x - 1]) * 500).rounded())); halo.append(Int(((b[x] + b[x - 1]) * 500).rounded()))
            }
        }
        func j(_ a: [Int]) -> String { a.map(String.init).joined(separator: " ") }
        let size = "\(cg.width)x\(cg.height)"
        return ["R8T \(stock) ref\(ref ? 1 : 0) \(size) t \(j(tone)) c \(Int((miss * 1000).rounded())) \(Int((worst * 1000).rounded())) p\(worstAt) k \(j(greyRow))",
                "R8T \(stock) g \(j(grain)) a \(j(Array(alike[3...8]))) b \(j(bars)) e \(j(mtf.map { Int(($0 * 100).rounded()) })) w \(Int((wid * 10).rounded())) n\(edges)",
                "R8T \(stock) h \(j(halo))",
                // one short line with what is compared most, so four films fit on the console at once
                // (11 Dec, clean-up) one line per film to compare before and after a change: tones, colour miss, the three dark greys
                "CK \(stock) t \(j(Array(tone[3...10]))) c \(Int((miss * 1000).rounded())) g \(skinGrey[2]) \(skinGrey[3])",
                "S \(stock) skin \(skinGrey[0]) \(skinGrey[1]) | greys \(skinGrey[2]) \(skinGrey[3]) \(skinGrey[4])",
                "S \(stock) r\(ref ? 1 : 0) t \(j(Array(tone[3...10]))) c \(Int((miss * 1000).rounded())) g \(j(Array(grain[3...10]))) a \(alike[6]) b \(j(Array(bars[0...3]))) e \(j(Array(mtf[0...3].map { Int(($0 * 100).rounded()) }))) h \(j(Array(halo[3...8])))"]
    }
}

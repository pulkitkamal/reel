import UIKit
import CoreVideo
import CoreMedia

#if targetEnvironment(simulator)
/// (6 Dec, Pulkit: "can't you use the app in xcode?") The Simulator has no camera. So that the looks, the frames and every
/// screen can be checked there, a drawn room (a window, a lamp, a plant, a cup, a skin-coloured shape, no real person) is
/// fed to the film as if the camera saw it, 30 times a second, with a soft light on the wall.
/// Only in the Simulator: on a phone this file is empty.
enum StandIn {
    private static var timer: DispatchSourceTimer?
    private static let W = 1440, H = 1920

    static func start(_ r: FilmRenderer) {
        guard timer == nil else { return }
        let q = DispatchQueue(label: "reel8.standin", qos: .userInitiated)
        let t = DispatchSource.makeTimerSource(queue: q)
        var frame: Int64 = 0
        t.schedule(deadline: .now() + 0.3, repeating: 1.0 / 30)
        t.setEventHandler {
            frame += 1
            guard let pb = still else { return }
            r.process(pb, time: CMTime(value: frame, timescale: 30), hlg: false)
        }
        t.resume(); timer = t
    }

    private static let still: CVPixelBuffer? = buffer(phase: 0)    // made once: redrawing it every frame was far too slow
    /// the room, drawn once; the drifting light is added per frame by brightening a soft spot
    private static let room: UIImage = {
        let size = CGSize(width: W, height: H)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: size, format: f).image { c in
            let g = c.cgContext
            let wall = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 0.74, green: 0.74, blue: 0.72, alpha: 1).cgColor,      // (6 Dec) a neutral grey wall in daylight:
                                  UIColor(red: 0.40, green: 0.40, blue: 0.39, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
            g.drawLinearGradient(wall, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            UIColor(red: 0.95, green: 0.96, blue: 1.0, alpha: 1).setFill()                       // a bright window
            g.fill(CGRect(x: 120, y: 180, width: 560, height: 760))
            UIColor(red: 0.55, green: 0.72, blue: 0.95, alpha: 1).setFill()
            g.fill(CGRect(x: 150, y: 210, width: 500, height: 330))                                // sky in it
            UIColor(red: 0.25, green: 0.18, blue: 0.14, alpha: 1).setFill()
            g.fill(CGRect(x: 390, y: 180, width: 20, height: 760)); g.fill(CGRect(x: 120, y: 540, width: 560, height: 20))
            UIColor(red: 1.0, green: 0.86, blue: 0.55, alpha: 1).setFill()                         // a lamp
            g.fillEllipse(in: CGRect(x: 1020, y: 420, width: 220, height: 220))
            UIColor(red: 0.30, green: 0.22, blue: 0.16, alpha: 1).setFill()
            g.fill(CGRect(x: 0, y: 1300, width: size.width, height: 620))                          // a table
            UIColor(red: 0.75, green: 0.14, blue: 0.10, alpha: 1).setFill()                         // a red cup
            g.fill(CGRect(x: 300, y: 1080, width: 260, height: 300))
            UIColor(red: 0.12, green: 0.25, blue: 0.55, alpha: 1).setFill()                         // a blue book
            g.fill(CGRect(x: 640, y: 1230, width: 420, height: 90))
            UIColor(red: 0.86, green: 0.62, blue: 0.50, alpha: 1).setFill()                         // a skin-coloured shape
            g.fillEllipse(in: CGRect(x: 1080, y: 980, width: 260, height: 320))
            // (6 Dec) white, mid grey and black patches, so a look's own colour can be told from the room's
            for (i, v) in [0.92, 0.46, 0.06].enumerated() {
                UIColor(white: CGFloat(v), alpha: 1).setFill()
                g.fill(CGRect(x: 120 + i * 190, y: 1560, width: 170, height: 170))
            }
            UIColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 1).setFill()                         // a yellow ball
            g.fillEllipse(in: CGRect(x: 760, y: 1500, width: 220, height: 220))
            UIColor(red: 0.16, green: 0.36, blue: 0.18, alpha: 1).setFill()                         // a plant
            for i in 0..<7 { g.fillEllipse(in: CGRect(x: 760 + i * 40, y: 760 + (i % 3) * 70, width: 120, height: 220)) }
        }
    }()
    private static let rgba: [UInt8] = {
        guard let cg = room.cgImage else { return [] }
        var px = [UInt8](repeating: 0, count: W * H * 4)
        let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
        return px
    }()

    /// the room as the camera hands it over: 8-bit, full range, Y then interleaved CbCr
    private static func buffer(phase: Double) -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        let attrs = [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        guard CVPixelBufferCreate(nil, W, H, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attrs, &pb) == kCVReturnSuccess, let pb,
              rgba.count == W * H * 4 else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        let lx = Double(W) * (0.5 + 0.3 * sin(phase * 0.6)), ly = Double(H) * 0.35        // the drifting light
        let yB = CVPixelBufferGetBaseAddressOfPlane(pb, 0)!.assumingMemoryBound(to: UInt8.self), yS = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let cB = CVPixelBufferGetBaseAddressOfPlane(pb, 1)!.assumingMemoryBound(to: UInt8.self), cS = CVPixelBufferGetBytesPerRowOfPlane(pb, 1)
        rgba.withUnsafeBufferPointer { p in
            for y in 0..<H {
                for x in 0..<W {
                    let i = (y * W + x) * 4
                    let dx = Double(x) - lx, dy = Double(y) - ly
                    let glow = 70 * exp(-(dx * dx + dy * dy) / 60000)
                    let r = min(255, Double(p[i]) + glow), g = min(255, Double(p[i + 1]) + glow * 0.97), b = min(255, Double(p[i + 2]) + glow * 0.92)
                    yB[y * yS + x] = UInt8(max(0, min(255, 0.299 * r + 0.587 * g + 0.114 * b)))
                    if x % 2 == 0 && y % 2 == 0 {
                        let o = (y / 2) * cS + x
                        cB[o] = UInt8(max(0, min(255, 128 - 0.168736 * r - 0.331264 * g + 0.5 * b)))
                        cB[o + 1] = UInt8(max(0, min(255, 128 + 0.5 * r - 0.418688 * g - 0.081312 * b)))
                    }
                }
            }
        }
        return pb
    }
}
#endif

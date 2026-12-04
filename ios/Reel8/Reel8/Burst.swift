import UIKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// (4 Dec, Pulkit's idea) Night burst: hold the shutter in photo and the camera fires a run of photos, the light
/// pulsing on each one. The photos become a loop that plays forwards then back: a clip in Shots, and a GIF beside it for sharing.
enum Burst {
    static let frames = 8             // photos in one burst
    static let gap = 0.22             // seconds from one photo to the next
    static let hold = 0.12            // how long each photo shows in the loop

    /// the GIF that belongs to a burst clip (same name, .gif)
    static func gifURL(for clip: URL) -> URL { clip.deletingPathExtension().appendingPathExtension("gif") }

    /// forwards then back, so the loop has no jump
    private static func loop(_ ims: [UIImage]) -> [UIImage] { ims.count > 2 ? ims + ims.dropFirst().dropLast().reversed() : ims }

    /// Makes the clip and the GIF off the screen's thread. done(the clip) on the main thread, nil if it failed.
    static func make(_ ims: [UIImage], done: @escaping (URL?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let mov = Shots.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 10)).mov")
            let seq = loop(ims)
            writeGIF(seq, to: gifURL(for: mov))
            let ok = writeMovie(seq + seq + seq, to: mov)             // three rounds, so the clip is long enough to watch
            DispatchQueue.main.async { done(ok ? mov : nil) }
        }
    }

    private static func scaled(_ im: UIImage, width: CGFloat) -> CGImage? {
        var h = (width * im.size.height / max(im.size.width, 1)).rounded()
        if Int(h) % 2 == 1 { h += 1 }                                  // movies need even sizes
        let size = CGSize(width: width, height: h)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in im.draw(in: CGRect(origin: .zero, size: size)) }.cgImage
    }

    private static func writeGIF(_ ims: [UIImage], to url: URL) {
        try? FileManager.default.removeItem(at: url)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, ims.count, nil) else { return }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let frame = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: hold, kCGImagePropertyGIFUnclampedDelayTime: hold]] as CFDictionary
        for im in ims { if let cg = scaled(im, width: 600) { CGImageDestinationAddImage(dest, cg, frame) } }
        CGImageDestinationFinalize(dest)
    }

    private static func writeMovie(_ ims: [UIImage], to url: URL) -> Bool {
        let cgs = ims.compactMap { scaled($0, width: 1080) }
        guard let first = cgs.first else { return false }
        let w = first.width, h = first.height
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return false }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        guard writer.canAdd(input) else { return false }
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        for (i, cg) in cgs.enumerated() {
            var tries = 0
            while !input.isReadyForMoreMediaData && tries < 200 { Thread.sleep(forTimeInterval: 0.01); tries += 1 }
            guard let pool = adaptor.pixelBufferPool else { continue }
            var pbOut: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOut)
            guard let pb = pbOut else { continue }
            CVPixelBufferLockBaseAddress(pb, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: w, height: h, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            adaptor.append(pb, withPresentationTime: CMTime(seconds: Double(i) * hold, preferredTimescale: 600))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: Double(cgs.count) * hold, preferredTimescale: 600))
        let wait = DispatchSemaphore(value: 0)
        writer.finishWriting { wait.signal() }
        wait.wait()
        return writer.status == .completed
    }
}

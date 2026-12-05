import AVFoundation
import CoreImage
import UIKit

/// (6 Dec) Easy's Loop: the clip played forward, then backward, twice over, as one short silent movie.
enum Boomerang {
    static func make(from url: URL, done: @escaping (URL?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { done(build(url)) }
    }

    private static func build(_ url: URL) -> URL? {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else { return nil }
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        out.alwaysCopiesSampleData = false
        guard reader.canAdd(out) else { return nil }
        reader.add(out)
        let size = track.naturalSize
        let w = Int(size.width), h = Int(size.height)
        // (6 Dec, audit) kept beside the other clips: the phone empties its temporary folder by itself
        let dest = Shots.folder.appendingPathComponent("reel8-loop-\(Int(Date().timeIntervalSince1970 * 100)).mov")
        guard w > 0, h > 0, let writer = try? AVAssetWriter(outputURL: dest, fileType: .mov) else { return nil }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        input.expectsMediaDataInRealTime = false
        input.transform = track.preferredTransform
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        guard reader.startReading(), writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)

        let ctx = CIContext()
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        var kept: [Data] = []                                   // every frame, small, for playing it back the other way
        var times: [CMTime] = []
        var n: Int64 = 0
        var step = CMTime(value: 1, timescale: 24)
        func put(_ pb: CVPixelBuffer) -> Bool {
            while !input.isReadyForMoreMediaData { if writer.status != .writing { return false }; usleep(2000) }
            let ok = ad.append(pb, withPresentationTime: CMTimeMultiply(step, multiplier: Int32(n)))
            n += 1
            return ok
        }
        // first read: the frames as they are, kept as pictures to play back the other way
        while let sb = out.copyNextSampleBuffer() {
            autoreleasepool {
                guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
                times.append(CMSampleBufferGetPresentationTimeStamp(sb))
                if let d = ctx.jpegRepresentation(of: CIImage(cvPixelBuffer: pb), colorSpace: cs,
                                                  options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.92]) { kept.append(d) }
            }
        }
        guard kept.count > 2, times.count == kept.count else { writer.cancelWriting(); try? FileManager.default.removeItem(at: dest); return nil }
        let span = CMTimeSubtract(times.last!, times.first!)
        step = CMTimeMultiplyByRatio(span, multiplier: 1, divisor: Int32(kept.count - 1))
        if !step.isValid || step.seconds <= 0 { step = CMTime(value: 1, timescale: 24) }
        // forward, back, forward, back: each turn without repeating the frame it turns on
        let fwd = Array(0..<(kept.count - 1)), back = Array((1..<kept.count).reversed())
        let order = fwd + back + fwd + back
        guard let pool = ad.pixelBufferPool else { writer.cancelWriting(); try? FileManager.default.removeItem(at: dest); return nil }
        for i in order {
            let ok: Bool = autoreleasepool {
                guard let img = CIImage(data: kept[i]) else { return true }
                var pb: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
                guard let pb else { return false }
                ctx.render(img, to: pb, bounds: CGRect(x: 0, y: 0, width: w, height: h), colorSpace: cs)
                return put(pb)
            }
            if !ok { writer.cancelWriting(); try? FileManager.default.removeItem(at: dest); return nil }
        }
        input.markAsFinished()
        let sem = DispatchSemaphore(value: 0)
        writer.finishWriting { sem.signal() }
        sem.wait()
        guard writer.status == .completed else { try? FileManager.default.removeItem(at: dest); return nil }
        try? FileManager.default.removeItem(at: url)            // the plain clip is not kept twice: the loop takes its place
        return dest
    }
}

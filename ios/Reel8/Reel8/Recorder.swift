import AVFoundation
import CoreVideo
import Metal
import Photos
import UIKit

/// Writes the film frames and the sound into a movie, then puts it in Photos.
final class Recorder {
    private let lock = NSLock()
    private var writer: AVAssetWriter?
    private var vIn: AVAssetWriterInput?
    private var aIn: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var started = false
    private var url: URL?
    private var _rec = false
    var isRecording: Bool { lock.lock(); defer { lock.unlock() }; return _rec }

    func start(width: Int, height: Int, fps: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970)).mov")
        try? FileManager.default.removeItem(at: u)
        guard let w = try? AVAssetWriter(outputURL: u, fileType: .mov) else { return false }
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 24_000_000,
                                              AVVideoExpectedSourceFrameRateKey: fps],
        ])
        v.expectsMediaDataInRealTime = true
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: v, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 44_100, AVEncoderBitRateKey: 128_000,
        ])
        a.expectsMediaDataInRealTime = true
        guard w.canAdd(v) else { return false }
        w.add(v); if w.canAdd(a) { w.add(a) }
        guard w.startWriting() else { return false }
        writer = w; vIn = v; aIn = a; adaptor = ad; url = u; started = false; _rec = true
        return true
    }

    /// A fresh frame to draw into, from the writer's own pool.
    func makeTarget(cache: CVMetalTextureCache?) -> (CVPixelBuffer, CVMetalTexture)? {
        lock.lock(); let pool = adaptor?.pixelBufferPool; lock.unlock()
        guard let pool, let cache else { return nil }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { return nil }
        var ref: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, .bgra8Unorm,
                                                  CVPixelBufferGetWidth(pb), CVPixelBufferGetHeight(pb), 0, &ref)
        guard let ref else { return nil }
        return (pb, ref)
    }

    func appendVideo(_ pb: CVPixelBuffer, time: CMTime) {
        lock.lock(); defer { lock.unlock() }
        guard _rec, let w = writer, let v = vIn, let ad = adaptor, w.status == .writing else { return }
        if !started { w.startSession(atSourceTime: time); started = true }
        if v.isReadyForMoreMediaData { ad.append(pb, withPresentationTime: time) }
    }

    func appendAudio(_ sb: CMSampleBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard _rec, started, let w = writer, let a = aIn, w.status == .writing, a.isReadyForMoreMediaData else { return }
        a.append(sb)
    }

    /// Stops and saves to Photos. done(true) when it is in Photos.
    func stop(_ done: @escaping (Bool) -> Void) {
        lock.lock()
        guard _rec, let w = writer, let u = url else { lock.unlock(); done(false); return }
        _rec = false
        let hadFrames = started
        vIn?.markAsFinished(); aIn?.markAsFinished()
        writer = nil; vIn = nil; aIn = nil; adaptor = nil
        lock.unlock()
        guard hadFrames else { w.cancelWriting(); done(false); return }
        w.finishWriting {
            guard w.status == .completed else { done(false); return }
            Recorder.saveToPhotos(video: u, done: done)
        }
    }

    static func saveToPhotos(video: URL, done: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
            guard st == .authorized || st == .limited else { done(false); return }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: video, options: nil)
            }) { ok, _ in
                try? FileManager.default.removeItem(at: video)
                done(ok)
            }
        }
    }

    static func saveToPhotos(image: UIImage, done: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
            guard st == .authorized || st == .limited else { done(false); return }
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetCreationRequest.creationRequestForAsset(from: image)
            }) { ok, _ in done(ok) }
        }
    }
}

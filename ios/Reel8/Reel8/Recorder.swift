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
    private var firstT = CMTime.invalid, lastT = CMTime.invalid     // (4 Dec) how long the clip really is
    /// true when the last stop threw the clip away because it was shorter than a third of a second (those showed as blank 0:00 tiles)
    private(set) var tooShort = false
    private var url: URL?
    private var _rec = false
    private var soundCfg = (whirr: false, fps: 18)
    private var stripe: SoundStripe?            // the camera whirr on the clip's sound (made from the first buffer's rate)
    var isRecording: Bool { lock.lock(); defer { lock.unlock() }; return _rec }
    // (5 Dec, audit 2) a full phone used to lose the whole clip without a word. Now the recorder says when space is nearly
    // gone, while the clip can still be finished and kept, and says so if the movie file fails anyway.
    var onLowSpace: (() -> Void)?
    var onFail: (() -> Void)?
    private var frames = 0, told = false
    static func freeMB() -> Int {
        let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return Int((v?.volumeAvailableCapacityForImportantUsage ?? Int64.max / 2) / 1_048_576)
    }

    /// (4 Dec) Setting up the movie writer takes a moment. It used to run on the screen's own thread while holding the
    /// lock the picture needs for every frame, so the whole screen froze for a second when a clip began. Now it is set up
    /// on a side queue, and the lock is held only for the instant the finished writer is handed over.
    private let setup = DispatchQueue(label: "reel8.recorder.setup", qos: .userInitiated)
    func start(width: Int, height: Int, fps: Int, done: @escaping (Bool) -> Void) {
        setup.async { let ok = self.build(width: width, height: height, fps: fps); DispatchQueue.main.async { done(ok) } }
    }
    private func build(width: Int, height: Int, fps: Int) -> Bool {
        let u = Shots.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 10)).mov")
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
        let d = UserDefaults.standard
        let cfg = (whirr: d.bool(forKey: "whirr"), fps: fps)
        lock.lock()
        writer = w; vIn = v; aIn = a; adaptor = ad; url = u; started = false; _rec = true
        firstT = .invalid; lastT = .invalid; frames = 0; told = false
        soundCfg = cfg; stripe = nil
        lock.unlock()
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
        if _rec, let w = writer, w.status == .failed, !told { told = true; let f = onFail; DispatchQueue.main.async { f?() } }
        guard _rec, let w = writer, let v = vIn, let ad = adaptor, w.status == .writing else { return }
        frames += 1
        if frames % 48 == 0, !told, Self.freeMB() < 80 { told = true; let f = onLowSpace; DispatchQueue.main.async { f?() } }
        if !started { w.startSession(atSourceTime: time); started = true; firstT = time }
        if v.isReadyForMoreMediaData, ad.append(pb, withPresentationTime: time) { lastT = time }
    }

    func appendAudio(_ sb: CMSampleBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard _rec, started, let w = writer, let a = aIn, w.status == .writing, a.isReadyForMoreMediaData else { return }
        if stripe == nil, let fd = CMSampleBufferGetFormatDescription(sb), let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fd)?.pointee {
            stripe = SoundStripe(rate: asbd.mSampleRate, whirr: soundCfg.whirr, fps: soundCfg.fps)
        }
        stripe?.process(sb)
        a.append(sb)
    }

    /// Stops. done(the clip's file) when it is written, nil if nothing was recorded.
    func stop(_ done: @escaping (URL?) -> Void) { setup.async { self.finish(done) } }     // after any start still setting up
    private func finish(_ done: @escaping (URL?) -> Void) {
        lock.lock()
        guard _rec, let w = writer, let u = url else { lock.unlock(); done(nil); return }
        _rec = false
        let long = firstT.isValid && lastT.isValid ? CMTimeGetSeconds(lastT - firstT) : 0
        let hadFrames = started && long >= 0.3
        tooShort = !hadFrames
        vIn?.markAsFinished(); aIn?.markAsFinished()
        writer = nil; vIn = nil; aIn = nil; adaptor = nil
        lock.unlock()
        guard hadFrames else { w.cancelWriting(); try? FileManager.default.removeItem(at: u); done(nil); return }
        w.finishWriting { done(w.status == .completed ? u : nil) }
    }

    static func saveToPhotos(video: URL, done: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
            guard st == .authorized || st == .limited else { done(false); return }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: video, options: nil)
            }) { ok, _ in done(ok) }
        }
    }

    static func saveToPhotos(photo: URL, done: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
            guard st == .authorized || st == .limited else { done(false); return }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: photo, options: nil)
            }) { ok, _ in done(ok) }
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

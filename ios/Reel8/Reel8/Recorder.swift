import AVFoundation
import CoreVideo
import Metal
import Photos
import UIKit

/// Writes the film frames and the sound into a movie, then puts it in Photos.
final class Recorder {
    /// (11 Dec) crash-safe pieces on (the self-test turns them off once to see if they cost speed)
    static var fragments = true
    /// (11 Dec, Pulkit: clips choppy) what the last clip really got: pictures handed in, written, dropped because the writer
    /// was busy, dropped as out of order, and the longest gap between two written pictures
    static var lastStats = ""
    private var nIn = 0, nOK = 0, nBusy = 0, nOrder = 0
    private var maxGap: Double = 0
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
    /// (12 Dec, freeze hunt) read without waiting: the film drawing asks this several times a frame, and it used to wait
    /// behind a picture being handed to the encoder (slow on the first clip), which stopped the picture
    var isRecording: Bool { _rec }
    private let appendGate = NSLock()
    /// (12 Dec, freeze hunt: the first clip's startWriting took 6.4 s with HEVC, the camera and the screen stalling meanwhile) a test: H.264
    static let fragTest = false      // (12 Dec freeze hunt) true: crash-safe pieces off (ruled out: 5.6 s without them too)
    static let codecTest = false     // H.264 tried 12 Dec: startWriting still 6.3 s, so not the codec
    // (5 Dec, audit 2) a full phone used to lose the whole clip without a word. Now the recorder says when space is nearly
    // gone, while the clip can still be finished and kept, and says so if the movie file fails anyway.
    var onLowSpace: (() -> Void)?
    var onFail: (() -> Void)?
    private var frames = 0, told = false
    // (5 Dec, Pulkit: "while shooting videos, i'd like to be able to shift front and back cam, have a pause button")
    // A pause leaves nothing in the clip: no pictures and no sound are written, and when filming goes on, the time that
    // passed is taken out of every later picture and sound, so the clip runs straight on. Turning to the other camera
    // uses the same thing for the moment the camera needs (held).
    private var userPaused = false, held = false, waitVideo = false
    private var offset = CMTime.zero, lastRaw = CMTime.invalid, audioEnd = CMTime.invalid
    func pause(_ on: Bool) { lock.lock(); let was = userPaused || held; userPaused = on; if was && !(userPaused || held) { waitVideo = true }; lock.unlock() }
    func hold(_ on: Bool) { lock.lock(); let was = userPaused || held; held = on; if was && !(userPaused || held) { waitVideo = true }; lock.unlock() }
    /// (5 Dec, Pulkit: "the app stutters / freezes when you press video shutter after app restart") Asking the phone how
    /// much room is left can take a good part of a second, most of all the first time after the app opens. It was asked
    /// on the screen's own thread at the press of the shutter, and again every few seconds on the picture's thread while
    /// filming. Now it is asked off to the side and the last answer is kept: reading it costs nothing.
    private static var roomMB = Int.max / 2
    private static let roomLock = NSLock()
    private static let roomQueue = DispatchQueue(label: "reel8.room", qos: .utility)
    static func freeMB() -> Int { roomLock.lock(); defer { roomLock.unlock() }; return roomMB }
    static func checkRoom() {
        roomQueue.async {
            let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            let mb = Int((v?.volumeAvailableCapacityForImportantUsage ?? Int64.max / 2) / 1_048_576)
            roomLock.lock(); roomMB = mb; roomLock.unlock()
        }
    }

    /// (4 Dec) Setting up the movie writer takes a moment. It used to run on the screen's own thread while holding the
    /// lock the picture needs for every frame, so the whole screen froze for a second when a clip began. Now it is set up
    /// on a side queue, and the lock is held only for the instant the finished writer is handed over.
    private let setup = DispatchQueue(label: "reel8.recorder.setup", qos: .userInitiated)
    func start(width: Int, height: Int, fps: Int, done: @escaping (Bool) -> Void) {
        setup.async { let ok = self.build(width: width, height: height, fps: fps); DispatchQueue.main.async { done(ok) } }
    }
    /// (13 Dec night, the record-button hang; the first clip after opening took about a second to start) a spare movie writer,
    /// made ahead at a quiet moment and waiting, so pressing record only has to hand it over. It is written in Shots/Spare and
    /// moved into Shots when the clip is finished, so Gallery never sees an empty one. A new spare is made after every clip.
    private struct Made { let w: AVAssetWriter; let v: AVAssetWriterInput; let a: AVAssetWriterInput; let ad: AVAssetWriterInputPixelBufferAdaptor; let u: URL; let key: String }
    private var spare: Made?                              // only touched on the setup queue
    static let spareFolder: URL = {
        let u = Shots.folder.appendingPathComponent("Spare", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    private static func key(_ width: Int, _ height: Int, _ fps: Int) -> String {
        "\(width)x\(height)@\(fps) turn \(UserDefaults.standard.integer(forKey: "shootTurn"))"
    }
    /// get a spare ready (at a quiet moment: after the camera starts, after each clip)
    func prepareSpare(width: Int, height: Int, fps: Int) {
        setup.async(qos: .utility) {
            let k = Self.key(width, height, fps)
            if let sp = self.spare, sp.key == k { return }
            self.dropSpare()
            self.spare = self.make(width: width, height: height, fps: fps)
            if HitchWatch.on { print("Reel8 spare recorder ready: \(k)") }
        }
    }
    private func dropSpare() {
        guard let sp = spare else { return }
        spare = nil
        sp.w.cancelWriting(); try? FileManager.default.removeItem(at: sp.u)
    }
    /// (launch) a clip left in Spare by a crash mid-clip goes into Shots; an unused spare is thrown away
    static func tidySpares() {
        let fm = FileManager.default
        for f in (try? fm.contentsOfDirectory(at: spareFolder, includingPropertiesForKeys: [.fileSizeKey])) ?? [] {
            let n = (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if n > 200_000 { try? fm.moveItem(at: f, to: Shots.folder.appendingPathComponent(f.lastPathComponent)) }
            else { try? fm.removeItem(at: f) }
        }
    }
    private func make(width: Int, height: Int, fps: Int) -> Made? {
        let u = Self.spareFolder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 10)).mov")
        try? FileManager.default.removeItem(at: u)
        guard let w = try? AVAssetWriter(outputURL: u, fileType: .mov) else { return nil }
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: Self.codecTest ? AVVideoCodecType.h264 : AVVideoCodecType.hevc,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            // (16 Dec, agreed 14 Dec "yes") clips say what colour they are: Rec.709, so editors and players show them as made
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 40_000_000,    // (8 Dec) 24 Mb/s smoothed the film grain away
                                              AVVideoExpectedSourceFrameRateKey: fps],
        ])
        v.expectsMediaDataInRealTime = true
        // (7 Dec, sideways shooting) a clip started with the phone on its side plays the right way up
        switch UserDefaults.standard.integer(forKey: "shootTurn") {
        case 90: v.transform = CGAffineTransform(rotationAngle: -.pi / 2)
        case -90: v.transform = CGAffineTransform(rotationAngle: .pi / 2)
        default: break
        }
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
        // (11 Dec, audit; Pulkit: "turn on crash safe recording") the movie is written in pieces of a second each, so a clip cut
        // off by a crash or a dead battery still plays up to its last second. Before, such a clip could not be opened at all.
        if Recorder.fragments && !Self.fragTest { w.movieFragmentInterval = CMTime(value: 1, timescale: 1) }
        guard w.canAdd(v) else { return nil }
        w.add(v); if w.canAdd(a) { w.add(a) }
        guard w.startWriting() else { return nil }
        return Made(w: w, v: v, a: a, ad: ad, u: u, key: Self.key(width, height, fps))
    }
    private func build(width: Int, height: Int, fps: Int) -> Bool {
        let k = Self.key(width, height, fps)
        let m: Made
        if let sp = spare, sp.key == k, sp.w.status == .writing { m = sp; spare = nil; if HitchWatch.on { print("Reel8 clip: spare recorder used") } }
        else {
            dropSpare()
            guard let made = make(width: width, height: height, fps: fps) else { return false }
            m = made
        }
        if HitchWatch.on { print(String(format: "REC %.3f setup: writing started", CACurrentMediaTime())) }
        let d = UserDefaults.standard
        let cfg = (whirr: d.bool(forKey: "whirr"), fps: fps)
        lock.lock()
        writer = m.w; vIn = m.v; aIn = m.a; adaptor = m.ad; url = m.u; started = false; _rec = true
        firstT = .invalid; lastT = .invalid; frames = 0; told = false; nIn = 0; nOK = 0; nBusy = 0; nOrder = 0; maxGap = 0
        userPaused = false; held = false; waitVideo = false; offset = .zero; lastRaw = .invalid; audioEnd = .invalid
        soundCfg = cfg; stripe = nil
        spareSize = (width, height, fps)
        lock.unlock()
        return true
    }
    private var spareSize: (Int, Int, Int)?
    /// the finished clip moves from Spare into Shots, dated now (the spare was made earlier)
    private static func settle(_ u: URL) -> URL {
        let to = Shots.folder.appendingPathComponent(u.lastPathComponent)
        let fm = FileManager.default
        guard (try? fm.moveItem(at: u, to: to)) != nil else { return u }
        try? fm.setAttributes([.creationDate: Date(), .modificationDate: Date()], ofItemAtPath: to.path)
        return to
    }

    /// A fresh frame to draw into, from the writer's own pool.
    func makeTarget(cache: CVMetalTextureCache?) -> (CVPixelBuffer, CVMetalTexture)? {
        lock.lock(); let pool = adaptor?.pixelBufferPool; lock.unlock()
        guard let pool, let cache else { return nil }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { return nil }
        var ref: CVMetalTexture?
        // (11 Dec) the frame can now be drawn into, not only copied into (a picture made smaller is enlarged into it)
        let use = [kCVMetalTextureUsage as String: NSNumber(value: MTLTextureUsage([.shaderRead, .renderTarget]).rawValue)] as CFDictionary
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, use, .bgra8Unorm,
                                                  CVPixelBufferGetWidth(pb), CVPixelBufferGetHeight(pb), 0, &ref)
        guard let ref else { return nil }
        return (pb, ref)
    }

    func appendVideo(_ pb: CVPixelBuffer, time: CMTime) {
        lock.lock(); defer { lock.unlock() }
        if _rec, let w = writer, w.status == .failed, !told { told = true; let f = onFail; DispatchQueue.main.async { f?() } }
        guard _rec, let w = writer, let v = vIn, let ad = adaptor, w.status == .writing else { return }
        if userPaused || held { return }
        frames += 1
        if frames % 48 == 0 { Self.checkRoom() }
        if frames % 48 == 0, !told, Self.freeMB() < 80 { told = true; let f = onLowSpace; DispatchQueue.main.async { f?() } }
        if waitVideo, lastRaw.isValid {                 // filming goes on: the time away, less one film frame, comes out of the clip
            let gap = time - lastRaw - CMTime(value: 1, timescale: CMTimeScale(max(1, soundCfg.fps)))
            if gap > .zero { offset = offset + gap }
        }
        waitVideo = false
        lastRaw = time
        let t = time - offset
        if !started { w.startSession(atSourceTime: t); started = true; firstT = t }
        nIn += 1
        if lastT.isValid, t <= lastT { nOrder += 1; return }         // never a picture at or before the one already written
        // (12 Dec, freeze hunt) the hand-over to the encoder happens with the lock let go, so the sound and the film drawing
        // are not kept waiting while the encoder starts up on the first clip
        lock.unlock()
        appendGate.lock()                                   // finish() waits for a hand-over in progress before closing the input
        let a0 = CACurrentMediaTime()
        let ok = _rec && v.isReadyForMoreMediaData && ad.append(pb, withPresentationTime: t)   // _rec again: a stop may have come meanwhile
        if nIn <= 3 || CACurrentMediaTime() - a0 > 0.05 { if HitchWatch.on { print(String(format: "REC %.3f frame %d handed over in %.0f ms", CACurrentMediaTime(), nIn, (CACurrentMediaTime() - a0) * 1000)) } }
        appendGate.unlock()
        lock.lock()
        if ok {
            if lastT.isValid { maxGap = max(maxGap, CMTimeGetSeconds(t - lastT)) }
            if !lastT.isValid || t > lastT { lastT = t }
            nOK += 1
        } else { nBusy += 1 }
    }

    func appendAudio(_ sb: CMSampleBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard _rec, started, !userPaused, !held, !waitVideo, let w = writer, let a = aIn, w.status == .writing, a.isReadyForMoreMediaData else { return }
        if stripe == nil, let fd = CMSampleBufferGetFormatDescription(sb), let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fd)?.pointee {
            stripe = SoundStripe(rate: asbd.mSampleRate, whirr: soundCfg.whirr, fps: soundCfg.fps)
        }
        // (7 Dec, quality of life) Settings > Lab > "Record sound" off: the microphone is silenced, the camera whirr still plays
        if !(UserDefaults.standard.object(forKey: "recordSound") as? Bool ?? true), let bb = CMSampleBufferGetDataBuffer(sb) {
            let n = CMBlockBufferGetDataLength(bb)
            if n > 0 { CMBlockBufferFillDataBytes(with: 0, blockBuffer: bb, offsetIntoDestination: 0, dataLength: n) }
        }
        stripe?.process(sb)
        var out = sb
        if offset != .zero {                            // after a pause: the sound is moved back by the same time as the pictures
            var n: CMItemCount = 0
            CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: 0, arrayToFill: nil, entriesNeededOut: &n)
            guard n > 0 else { return }
            var info = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: n)
            CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: n, arrayToFill: &info, entriesNeededOut: &n)
            for i in 0..<n {
                info[i].presentationTimeStamp = info[i].presentationTimeStamp - offset
                if info[i].decodeTimeStamp.isValid { info[i].decodeTimeStamp = info[i].decodeTimeStamp - offset }
            }
            var copy: CMSampleBuffer?
            CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: sb, sampleTimingEntryCount: n, sampleTimingArray: &info, sampleBufferOut: &copy)
            guard let copy else { return }
            out = copy
        }
        let at = CMSampleBufferGetPresentationTimeStamp(out)
        if audioEnd.isValid, at < audioEnd { return }   // never sound that overlaps what is already written
        let d = CMSampleBufferGetDuration(out)
        audioEnd = d.isValid ? at + d : at
        a.append(out)
    }

    /// Stops. done(the clip's file) when it is written, nil if nothing was recorded.
    func stop(_ done: @escaping (URL?) -> Void) { setup.async { self.finish(done) } }     // after any start still setting up
    private func finish(_ done: @escaping (URL?) -> Void) {
        lock.lock()
        guard _rec, let w = writer, let u = url else { lock.unlock(); done(nil); return }
        _rec = false
        let long = firstT.isValid && lastT.isValid ? CMTimeGetSeconds(lastT - firstT) : 0
        let hadFrames = started && long >= 0.3
        Self.lastStats = String(format: "in %d written %d busy-dropped %d order-dropped %d over %.1f s = %.1f/s, longest gap %.0f ms", nIn, nOK, nBusy, nOrder, long, long > 0 ? Double(max(0, nOK - 1)) / long : 0, maxGap * 1000)
        print("Reel8 clip: \(Self.lastStats) | heat \(ProcessInfo.processInfo.thermalState.rawValue)")   // (13 Dec, Pulkit: clips stutter up to 5 s) every clip's own numbers in the log
        tooShort = !hadFrames
        appendGate.lock(); vIn?.markAsFinished(); aIn?.markAsFinished(); appendGate.unlock()
        writer = nil; vIn = nil; aIn = nil; adaptor = nil
        lock.unlock()
        let next = spareSize
        guard hadFrames else { w.cancelWriting(); try? FileManager.default.removeItem(at: u); done(nil); if let n = next { prepareSpare(width: n.0, height: n.1, fps: n.2) }; return }
        w.finishWriting { [weak self] in
            done(w.status == .completed ? Self.settle(u) : nil)
            if let n = next { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.prepareSpare(width: n.0, height: n.1, fps: n.2) } }
        }
    }

    static func saveToPhotos(video: URL, done: @escaping (Bool) -> Void) {
        save({ let r = PHAssetCreationRequest.forAsset(); r.addResource(with: .video, fileURL: video, options: nil); return r }, done)
    }

    static func saveToPhotos(photo: URL, done: @escaping (Bool) -> Void) {
        save({ let r = PHAssetCreationRequest.forAsset(); r.addResource(with: .photo, fileURL: photo, options: nil); return r }, done)
    }

    static func saveToPhotos(image: UIImage, done: @escaping (Bool) -> Void) {
        save({ PHAssetCreationRequest.creationRequestForAsset(from: image) }, done)
    }

    /// (8 Dec, QoL) shots go into a "Reel 8" album in Photos, as most camera apps do. Putting them in an album needs Photos
    /// access, which iOS asks for once; if it is not given (or only some photos are shared), the shot is still saved, just
    /// not in the album.
    static let albumName = "Reel 8"
    private static func save(_ make: @escaping () -> PHAssetChangeRequest, _ done: @escaping (Bool) -> Void) {
        let useAlbum = UserDefaults.standard.object(forKey: "albumOn") as? Bool ?? true
        PHPhotoLibrary.requestAuthorization(for: useAlbum ? .readWrite : .addOnly) { st in
            guard useAlbum, st == .authorized else {
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { add in
                    guard add == .authorized || add == .limited else { done(false); return }
                    PHPhotoLibrary.shared().performChanges({ _ = make() }) { ok, _ in done(ok) }
                }
                return
            }
            album { col in
                PHPhotoLibrary.shared().performChanges({
                    let r = make()
                    if let col, let ph = r.placeholderForCreatedAsset, let add = PHAssetCollectionChangeRequest(for: col) {
                        add.addAssets([ph] as NSArray)
                    }
                }) { ok, _ in done(ok) }
            }
        }
    }
    /// the "Reel 8" album, made the first time it is needed
    private static func album(_ got: @escaping (PHAssetCollection?) -> Void) {
        let o = PHFetchOptions(); o.predicate = NSPredicate(format: "title = %@", albumName)
        if let c = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: o).firstObject { got(c); return }
        var id: String?
        PHPhotoLibrary.shared().performChanges({
            id = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: albumName).placeholderForCreatedAssetCollection.localIdentifier
        }) { ok, _ in
            guard ok, let id else { got(nil); return }
            got(PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject)
        }
    }
}

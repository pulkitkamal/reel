import AVFoundation
import UIKit

/// The phone's camera and microphone. Picks a 3:4 picture with HDR (HLG, 10 bit) when the phone has it,
/// so bright lights keep their brightness and halation can find them.
final class CameraModel: NSObject, ObservableObject,
                         AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    let renderer = FilmRenderer()
    let recorder = Recorder()
    @Published var hdr = false
    @Published var ready = false
    @Published var denied = false

    private let videoOut = AVCaptureVideoDataOutput()
    private let audioOut = AVCaptureAudioDataOutput()
    private let videoQueue = DispatchQueue(label: "reel8.video", qos: .userInteractive)
    private let audioQueue = DispatchQueue(label: "reel8.audio", qos: .userInitiated)
    private var device: AVCaptureDevice?
    private var hlg = false
    private var configured = false

    override init() {
        super.init()
        renderer?.recorder = recorder
    }

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { ok in
            guard ok else { DispatchQueue.main.async { self.denied = true }; return }
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                self.videoQueue.async {
                    if !self.configured { self.configure() }
                    if !self.session.isRunning { self.session.startRunning() }
                    DispatchQueue.main.async { self.ready = true }
                }
            }
        }
    }

    func stop() { videoQueue.async { if self.session.isRunning { self.session.stopRunning() } } }

    private struct Pick { let format: AVCaptureDevice.Format; let hlg: Bool }

    private func pickFormat(_ dev: AVCaptureDevice) -> Pick? {
        var best: (Pick, Int)?
        for f in dev.formats {
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let w = Int(max(d.width, d.height)), h = Int(min(d.width, d.height))
            guard h > 0, abs(w * 3 - h * 4) < 8 else { continue }                 // 4:3 only
            guard f.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= 18 && $0.maxFrameRate >= 24 }) else { continue }
            let tenBit = CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            let isHlg = tenBit && f.supportedColorSpaces.contains(.HLG_BT2020)
            let eightBit = CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            guard isHlg || eightBit else { continue }
            var score = -abs(w - 1920)
            if isHlg { score += 10_000 }
            if w > 2200 { score -= 3_000 }                                       // big pictures cost battery for nothing
            if best == nil || score > best!.1 { best = (Pick(format: f, hlg: isHlg), score) }
        }
        return best?.0
    }

    private func configure() {
        configured = true
        session.beginConfiguration()
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        session.sessionPreset = .inputPriority
        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) else {
            session.commitConfiguration(); return
        }
        session.addInput(input); device = dev
        if let mic = AVCaptureDevice.default(for: .audio), let ai = try? AVCaptureDeviceInput(device: mic), session.canAddInput(ai) {
            session.addInput(ai)
        }
        // outputs first, then the camera's mode, then ask for the picture kind the output can really give
        videoOut.alwaysDiscardsLateVideoFrames = true
        videoOut.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOut) { session.addOutput(videoOut) }
        audioOut.setSampleBufferDelegate(self, queue: audioQueue)
        if session.canAddOutput(audioOut) { session.addOutput(audioOut) }

        let pick = pickFormat(dev)
        if let pick, (try? dev.lockForConfiguration()) != nil {
            dev.activeFormat = pick.format
            if pick.hlg { dev.activeColorSpace = .HLG_BT2020 }
            dev.unlockForConfiguration()
        }
        let ten = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, eight = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let canTen = videoOut.availableVideoPixelFormatTypes.contains(ten)
        hlg = (pick?.hlg ?? false) && canTen
        let fmt: OSType = hlg ? ten : (videoOut.availableVideoPixelFormatTypes.contains(eight) ? eight : videoOut.availableVideoPixelFormatTypes.first ?? eight)
        videoOut.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: fmt]
        if let c = videoOut.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }   // upright pictures
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .standard }
        }
        session.commitConfiguration()
        setFPS(18)
        let isHdr = hlg
        DispatchQueue.main.async { self.hdr = isHdr }
    }

    /// The camera itself runs at the film's speed, so each frame is a real frame (with the blur of a slow shutter).
    func setFPS(_ fps: Int) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        let ok = dev.activeFormat.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= Double(fps) && $0.maxFrameRate >= Double(fps) }
        if ok {
            let t = CMTime(value: 1, timescale: CMTimeScale(fps))
            dev.activeVideoMinFrameDuration = t
            dev.activeVideoMaxFrameDuration = t
        }
        dev.unlockForConfiguration()
    }

    func setZoom(_ z: CGFloat) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        dev.videoZoomFactor = min(max(1, z), min(dev.activeFormat.videoMaxZoomFactor, 6))
        dev.unlockForConfiguration()
    }

    func startRecording(fps: Int) -> Bool {
        guard let r = renderer else { return false }
        return recorder.start(width: r.W, height: r.H, fps: fps)
    }

    func stopRecording(_ done: @escaping (Bool) -> Void) { recorder.stop(done) }

    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === videoOut {
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
            renderer?.process(pb, time: CMSampleBufferGetPresentationTimeStamp(sb), hlg: hlg)
        } else {
            recorder.appendAudio(sb)
        }
    }
}

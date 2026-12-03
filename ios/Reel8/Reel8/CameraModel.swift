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
    @Published var front = false
    @Published var torch = false

    private let videoOut = AVCaptureVideoDataOutput()
    private let audioOut = AVCaptureAudioDataOutput()
    private let videoQueue = DispatchQueue(label: "reel8.video", qos: .userInteractive)
    private let audioQueue = DispatchQueue(label: "reel8.audio", qos: .userInitiated)
    private var device: AVCaptureDevice?
    private var hlg = false
    private var configured = false
    private var facingFront = false
    private var fps = 18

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
    /// The film looks were made on the phone's normal (SDR) camera picture, the same one the web app gets.
    /// The HDR (HLG) feed is flatter and rawer, so the same film looked different on it. Off until the looks are re-made for it.
    static let useHDR = false

    private func pickFormat(_ dev: AVCaptureDevice) -> Pick? {
        var best: (Pick, Int)?
        for f in dev.formats {
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let w = Int(max(d.width, d.height)), h = Int(min(d.width, d.height))
            guard h > 0, abs(w * 3 - h * 4) < 8 else { continue }                 // 4:3 only
            guard f.videoSupportedFrameRateRanges.contains(where: { $0.maxFrameRate >= 30 }) else { continue }
            let tenBit = CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            let isHlg = Self.useHDR && tenBit && f.supportedColorSpaces.contains(.HLG_BT2020)
            let eightBit = CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            guard isHlg || eightBit else { continue }
            var score = -abs(w - 1920)
            if f.videoSupportedFrameRateRanges.contains(where: { $0.maxFrameRate >= 60 }) { score += 5_000 }   // 60 a second, for the shutter's smear
            if isHlg { score += 10_000 }
            if w > 2200 { score -= 3_000 }                                       // big pictures cost battery for nothing
            if best == nil || score > best!.1 { best = (Pick(format: f, hlg: isHlg), score) }
        }
        return best?.0
    }

    private func configure() {
        configured = true
        session.beginConfiguration()
        for i in session.inputs { session.removeInput(i) }
        for o in session.outputs { session.removeOutput(o) }
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        session.sessionPreset = .inputPriority
        let isFront = facingFront
        renderer?.mirror = isFront
        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: isFront ? .front : .back),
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
            else if pick.format.supportedColorSpaces.contains(.sRGB) { dev.activeColorSpace = .sRGB }   // same colours as the web app
            dev.unlockForConfiguration()
        }
        let ten = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, eight = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let canTen = videoOut.availableVideoPixelFormatTypes.contains(ten)
        hlg = (pick?.hlg ?? false) && canTen
        let fmt: OSType = hlg ? ten : (videoOut.availableVideoPixelFormatTypes.contains(eight) ? eight : videoOut.availableVideoPixelFormatTypes.first ?? eight)
        videoOut.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: fmt]
        if let c = videoOut.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }   // upright pictures
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }   // a browser's camera is not steadied either
        }
        session.commitConfiguration()
        setFPS(fps)
        let isHdr = hlg
        DispatchQueue.main.async { self.hdr = isHdr; self.front = isFront; self.torch = false }
    }

    /// As the web app: the camera runs at 60 a second when it can, and the film (18 or 24 a second) is made from groups of
    /// two or three camera pictures, mixed while the shutter is open (FilmRenderer, the web's camFrame). If 60 is not on offer,
    /// the camera runs at 30 and the film takes the newest picture each time.
    func setFPS(_ fps: Int) {
        self.fps = fps
        renderer?.fps = fps
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        let ranges = dev.activeFormat.videoSupportedFrameRateRanges
        let rate = ranges.contains { $0.maxFrameRate >= 60 } ? 60 : ranges.contains { $0.maxFrameRate >= 30 } ? 30 : fps
        let t = CMTime(value: 1, timescale: CMTimeScale(rate))
        dev.activeVideoMinFrameDuration = t
        dev.activeVideoMaxFrameDuration = t
        dev.unlockForConfiguration()
    }

    func setZoom(_ z: CGFloat) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        dev.videoZoomFactor = min(max(1, z), min(dev.activeFormat.videoMaxZoomFactor, 6))
        dev.unlockForConfiguration()
    }

    /// Front or back camera: the camera is set up again from the start.
    func flip() {
        videoQueue.async {
            self.facingFront.toggle()
            self.configure()
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func setTorch(_ on: Bool) {
        guard let dev = device, dev.hasTorch, (try? dev.lockForConfiguration()) != nil else { DispatchQueue.main.async { self.torch = false }; return }
        dev.torchMode = on ? .on : .off
        dev.unlockForConfiguration()
        DispatchQueue.main.async { self.torch = on }
    }

    /// Auto exposure on: the phone keeps adjusting. Off: the exposure stays where it is now.
    func setAutoExposure(_ on: Bool) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        if on, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        else if !on, dev.isExposureModeSupported(.locked) { dev.exposureMode = .locked }
        dev.unlockForConfiguration()
    }

    /// Zoom smoothly to a step (1×, 2×, 3×), like the iPhone camera.
    func rampZoom(_ z: CGFloat) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        dev.ramp(toVideoZoomFactor: min(max(1, z), min(dev.activeFormat.videoMaxZoomFactor, 6)), withRate: 6)
        dev.unlockForConfiguration()
    }

    func startRecording(fps: Int) -> Bool {
        guard let r = renderer else { return false }
        return recorder.start(width: r.W, height: r.H, fps: fps)
    }

    func stopRecording(_ done: @escaping (URL?) -> Void) { recorder.stop(done) }

    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === videoOut {
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
            renderer?.process(pb, time: CMSampleBufferGetPresentationTimeStamp(sb), hlg: hlg)
        } else {
            recorder.appendAudio(sb)
        }
    }
}

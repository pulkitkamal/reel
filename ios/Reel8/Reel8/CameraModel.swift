import AVFoundation
import ImageIO
import CoreImage
import UIKit

/// The phone's camera and microphone. Picks a 3:4 picture with HDR (HLG, 10 bit) when the phone has it,
/// so bright lights keep their brightness and halation can find them.
final class CameraModel: NSObject, ObservableObject,
                         AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    /// (11 Dec) how many stops under the HDR picture aims; the self-test tries -1.5 against -2
    static var hdrBias: Float = -2.0
    static var lastSpace = ""
    /// (11 Dec, Pulkit: "your reco - ... we have to think long term") the Film meter: the app sets the exposure itself
    /// (Settings > Film meter, off by default). Step one: smooth, no white flash when a light comes into view.
    /// (11 Dec, Pulkit: "this isn't fun to use" - "remove it") off for good: the single lens made 0.5x a jump. The code stays
    /// for a day Apple allows hand-set exposure on the joined camera.
    static var filmMeter: Bool { false }
    /// the meter aims the picture's centre-weighted average at this (8-bit screen value, about a middle grey)
    static var meterTarget: Double = 126     // (11 Dec, same window view) 112 read 69 and 138 read 111 against the phone's 92-100
    static var lastMeter = ""
    private var meterN = 0, meterLogE: Double = 0, meterOn = false, meterHold = false
    /// where the meter looks hardest (share of the upright picture); a tap moves it there for six seconds
    private var meterPoint = CGPoint(x: 0.5, y: 0.5)
    let session = AVCaptureSession()
    let renderer = FilmRenderer()
    let recorder = Recorder()
    /// Camera Control (iPhone 16 and later, 3 Dec): sliding along the button picks a film; the app sets what happens
    var onFilmPicked: ((Int) -> Void)?
    /// (8 Dec, QoL "never lose a clip") a phone call, FaceTime or another app taking the camera or the mic: the clip so far
    /// is finished and kept, instead of hanging on with no pictures coming in
    var onInterrupted: (() -> Void)?
    private var watchingInterruptions = false
    private var filmPicker: AnyObject?
    private let controlsQueue = DispatchQueue(label: "reel8.controls")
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
        if !watchingInterruptions {
            watchingInterruptions = true
            for n in [AVCaptureSession.wasInterruptedNotification, AVCaptureSession.runtimeErrorNotification] {
                NotificationCenter.default.addObserver(forName: n, object: session, queue: .main) { [weak self] _ in self?.onInterrupted?() }
            }
            // (11 Dec, audit) after a camera error iOS stops the camera and does not start it again by itself: the picture
            // stayed frozen until the app was left and opened again. Now it is started again a moment later.
            NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
                guard let self else { return }
                guard UIApplication.shared.applicationState != .background else { return }
                self.videoQueue.asyncAfter(deadline: .now() + 0.5) {
                    if self.configured, !self.session.isRunning { self.session.startRunning() }
                }
            }
        }
        #if targetEnvironment(simulator)
        if let r = renderer { StandIn.start(r) }                // (6 Dec) the Simulator has no camera: a drawn room instead
        DispatchQueue.main.async { self.ready = true; self.zoomStops = [0.5, 1, 2, 4] }
        return
        #endif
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
    /// (8 Dec, Pulkit: "is going to hdr advisable?" — "yes do it") a test switch in Lab, off unless turned on: the HDR
    /// picture keeps 2 to 3 stops more in lamps, windows and skies, which the normal picture cuts off flat
    static var useHDR: Bool { UserDefaults.standard.bool(forKey: "hdrPicture") }
    /// the same size as the chosen mode, but one that gives the HDR (HLG) picture, at least 30 a second
    private func hdrTwin(_ f: AVCaptureDevice.Format, _ dev: AVCaptureDevice) -> AVCaptureDevice.Format? {
        let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let all = dev.formats.filter {
            let e = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            return e.width == d.width && e.height == d.height && $0.supportedColorSpaces.contains(.HLG_BT2020)
                && $0.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 }
        }
        return all.first { $0.isVideoBinned == f.isVideoBinned } ?? all.first
    }
    private func withHDR(_ p: Pick, _ dev: AVCaptureDevice) -> Pick {
        guard Self.useHDR, let t = hdrTwin(p.format, dev) else { return p }
        return Pick(format: t, hlg: true)
    }
    /// set the camera up again (the HDR switch)
    func reconfigure() {
        videoQueue.async {
            self.configure()
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    /// The camera mode, chosen the way Safari chooses it for the web app (WebKit: AVVideoCaptureSource::generatePresets and
    /// RealtimeVideoCaptureSource::bestSupportedSizeFrameRateAndZoom), for what the web app asks: 1920 x 1440, 60 a second.
    /// Safari keeps only the first mode the camera lists for each size. It takes that size exactly if it can run at 60; if not, a
    /// larger 4:3 mode that can (the phone's power-saving "binned" mode first) and scales its pictures down to 1920 x 1440.
    private(set) var scaleTo: (Int, Int)? = nil
    private func pickFormat(_ dev: AVCaptureDevice) -> Pick? {
        var presets: [(w: Int, h: Int, f: AVCaptureDevice.Format)] = []
        for f in dev.formats {
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let w = Int(d.width), h = Int(d.height)
            if presets.contains(where: { $0.w == w && $0.h == h }) { continue }       // the first mode of each size only
            presets.append((w, h, f))
        }
        let rw = 1920, rh = wantH, rate = 60.0
        func fits(_ f: AVCaptureDevice.Format) -> Bool { f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= rate && $0.maxFrameRate >= rate } }
        var exact: AVCaptureDevice.Format?, aspect: (Int, Int, AVCaptureDevice.Format)?
        for p in presets where fits(p.f) {
            if p.w < rw || p.h < rh { continue }                                       // never a smaller one
            if p.w == rw && p.h == rh { if exact == nil || p.f.isVideoBinned { exact = p.f }; continue }
            if abs(Double(p.w) / Double(p.h) - Double(rw) / Double(rh)) < 1e-6 {
                if aspect == nil || (p.f.isVideoBinned && !aspect!.2.isVideoBinned) || (p.w <= aspect!.0 && p.h <= aspect!.1 && p.f.isVideoBinned) { aspect = (p.w, p.h, p.f) }
            }
        }
        if let exact { scaleTo = nil; return Pick(format: exact, hlg: false) }
        if let aspect { scaleTo = (rh, rw); return Pick(format: aspect.2, hlg: false) }      // upright: 1440 (or 1080) wide, 1920 high
        // nothing runs at 60: the first 1920 x 1440 mode at whatever speed it has (the film then takes the newest picture)
        if let p = presets.first(where: { $0.w == rw && $0.h == rh }) { scaleTo = nil; return Pick(format: p.f, hlg: false) }
        return nil
    }

    private func configure() {
        configured = true
        session.beginConfiguration()
        for i in session.inputs { session.removeInput(i) }
        for o in session.outputs { session.removeOutput(o) }
        session.automaticallyConfiguresCaptureDeviceForWideColor = true    // left as it is, as Safari leaves it
        // Haptics (3 Dec): while the microphone is open iOS turns every haptic off unless the app asks to keep them.
        // So the app sets up its own sound session, the same kind the camera would set up, with haptics allowed.
        session.automaticallyConfiguresApplicationAudioSession = false
        let audio = AVAudioSession.sharedInstance()
        // (5 Dec, audit 6) .mixWithOthers: opening the app no longer stops the music that is playing
        try? audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers])
        try? audio.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try? audio.setActive(true)
        session.sessionPreset = .inputPriority
        let isFront = facingFront
        // (7 Dec, quality of life) Settings > Lab > "Mirror selfies": off, the front camera's pictures come out as others see you
        renderer?.mirror = isFront && (UserDefaults.standard.object(forKey: "mirrorFront") as? Bool ?? true)
        guard let dev = isFront ? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) : backCamera(),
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

        let pick = pickFormat(dev).map { withHDR($0, dev) }
        if let pick, (try? dev.lockForConfiguration()) != nil {
            dev.activeFormat = pick.format
            let d = CMVideoFormatDescriptionGetDimensions(pick.format.formatDescription)
            print("Reel8 camera mode: \(d.width)x\(d.height) binned=\(pick.format.isVideoBinned) fps=\(pick.format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }) scaled to \(String(describing: scaleTo))")
            if pick.hlg { dev.activeColorSpace = .HLG_BT2020 }
            dev.unlockForConfiguration()
        }
        applyWhiteBalance()
        let ten = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, eight = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange   // as Safari on iPhone
        let canTen = videoOut.availableVideoPixelFormatTypes.contains(ten)
        hlg = (pick?.hlg ?? false) && canTen
        // (8 Dec) the HDR picture: the camera aims darker, so bright windows keep more; the conversion lifts the rest.
        // (developer sessions) at half a stop under, a bright screen's top greys hit the top of the HDR picture: now 2 under
        if (try? dev.lockForConfiguration()) != nil {
            let bias: Float = hlg ? CameraModel.hdrBias : 0
            dev.setExposureTargetBias(min(max(bias, dev.minExposureTargetBias), dev.maxExposureTargetBias), completionHandler: nil)
            dev.unlockForConfiguration()
        }
        let fmt: OSType = hlg ? ten : (videoOut.availableVideoPixelFormatTypes.contains(eight) ? eight : videoOut.availableVideoPixelFormatTypes.first ?? eight)
        videoOut.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: fmt]
        if let c = videoOut.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }   // upright pictures
            // a browser's camera is not steadied either; (8 Dec, QoL) "Steady" on the left buttons smooths walking shots
            let steady = (UserDefaults.standard.object(forKey: "qolOn") as? Bool ?? true) && UserDefaults.standard.bool(forKey: "steady")
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = steady ? .standard : .off }
        }
        // (5 Dec, Pulkit: "utilising the whole camera module, .5 to telephoto") which screen zooms this camera has a lens for
        var base: CGFloat = 1, stops: [CGFloat] = [1, 2, 3, 4]
        if dev.isVirtualDevice {
            let sw = dev.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
            let ultra = dev.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
            if ultra, let b = sw.first, b > 1 { base = b }
            var lens: [CGFloat] = (ultra ? [1 / base] : [1]) + sw.map { $0 / base }       // e.g. 0.5, 1, 3
            lens = lens.map { ($0 * 10).rounded() / 10 }
            if !lens.contains(1) { lens.append(1) }
            if !lens.contains(2) { lens.append(2) }                                        // 2x is always offered: the main lens, cropped
            lens.sort()
            if lens.count < 4 { lens.append((lens.last ?? 2) * 2) }                        // a last stop past the longest lens
            stops = Array(lens.prefix(5))
        }
        // (11 Dec) Film meter, single lens: the same zoom stops as the joined camera; 0.5x is the ultra-wide's own 1x
        if Self.filmMeter, !dev.isVirtualDevice, dev.position == .back {
            let hasUltra = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil
            base = dev.deviceType == .builtInUltraWideCamera ? 2 : 1
            stops = hasUltra ? [0.5, 1, 2, 4] : [1, 2, 3, 4]
        }
        print("Reel8 lenses: \(dev.deviceType.rawValue) parts=\(dev.constituentDevices.map { $0.deviceType.rawValue }) switch=\(dev.virtualDeviceSwitchOverVideoZoomFactors) stops=\(stops)")
        // (audit 4) left to itself the phone also changes lens when something comes close or the light drops, so the
        // picture could jump with nobody touching the zoom. Here the lens changes only when the zoom does.
        if dev.isVirtualDevice, dev.primaryConstituentDeviceSwitchingBehavior != .unsupported, (try? dev.lockForConfiguration()) != nil {
            dev.setPrimaryConstituentDeviceSwitchingBehavior(.restricted, restrictedSwitchingBehaviorConditions: [.videoZoomChanged])
            dev.unlockForConfiguration()
        }
        zoomBase = base; zoomTop = stops.last ?? 4
        let stopsNow = stops
        addCameraControl()
        // (5 Dec, audit 8) flipping the camera or changing the shape sets the camera up again from nothing: the zoom and
        // the exposure lock are put back, where they used to fall to 1x and auto while the screen still showed the old ones
        if (try? dev.lockForConfiguration()) != nil {
            dev.videoZoomFactor = factor(lastZoom, dev)
            if autoExp, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            else if !autoExp, dev.isExposureModeSupported(.locked) { dev.exposureMode = .locked }
            dev.unlockForConfiguration()
        }
        session.commitConfiguration()
        // (11 Dec) which colour space the camera really ended up in (the session may set its own): for the self-test
        CameraModel.lastSpace = "\(dev.activeColorSpace.rawValue)"; print("Reel8 colour space \(dev.activeColorSpace.rawValue) hlg \(hlg)")
        renderer?.scaleTo = scaleTo
        setFPS(fps)
        let isHdr = hlg
        DispatchQueue.main.async { self.hdr = isHdr; self.front = isFront; self.torch = false; if self.zoomStops != stopsNow { self.zoomStops = stopsNow } }
    }

    /// As the web app: the camera runs at 60 a second when it can, and the film (18 or 24 a second) is made from groups of
    /// two or three camera pictures, mixed while the shutter is open (FilmRenderer, the web's camFrame). If 60 is not on offer,
    /// the camera runs at 30 and the film takes the newest picture each time.
    static let rateFromFilm = true          // false: back to 60 a second
    func setFPS(_ fps: Int) {
        self.fps = fps
        renderer?.fps = fps
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        let ranges = dev.activeFormat.videoSupportedFrameRateRanges
        // (6 Dec, lag and heat) The camera ran at 60 pictures a second whatever the film's speed, and every picture costs the
        // chip and the battery. The film needs twice its own speed to mix two pictures into each frame (FilmRenderer's
        // rateFits: 1.9 times or more), so the camera now runs at exactly that: 36 for 18, 48 for 24. 40% fewer pictures at 18.
        let twice = Double(fps * 2)
        let fits = Self.rateFromFilm && ranges.contains { $0.minFrameRate <= twice && twice <= $0.maxFrameRate }
        let rate = fits ? fps * 2 : ranges.contains { $0.maxFrameRate >= 60 } ? 60 : ranges.contains { $0.maxFrameRate >= 30 } ? 30 : fps
        let t = CMTime(value: 1, timescale: CMTimeScale(rate))
        dev.activeVideoMinFrameDuration = t
        dev.activeVideoMaxFrameDuration = t
        // (10 Dec, Pulkit: bands across the picture at 24 frames a second, "when i go from 24 -> 18 fps, it gets sorted")
        // Lamps on mains power pulse 100 times a second (120 where the mains is 60 Hz). The phone reads its picture line by
        // line, so an exposure that is not a whole number of pulses catches a different part of the pulse on each line:
        // bands. At 24 the camera takes 48 pictures a second and in dim light held each open for 1/48 s (2.08 pulses).
        // The longest exposure is now the largest whole number of pulses that fits: 1/50 s here (1/60 on 60 Hz mains).
        let half = 1.0 / (Self.mains60 ? 120.0 : 100.0), frame = 1.0 / Double(rate)
        let pulses = max(1, (frame / half + 0.001).rounded(.down))
        let longest = CMTime(seconds: pulses * half, preferredTimescale: 1_000_000)
        let f = dev.activeFormat
        if CMTimeCompare(longest, f.minExposureDuration) >= 0, CMTimeCompare(longest, f.maxExposureDuration) <= 0 { dev.activeMaxExposureDuration = longest }
        print(String(format: "Reel8 lamps: %d pictures a second, longest exposure 1/%.0f s", rate, 1 / (pulses * half)))
        dev.unlockForConfiguration()
    }
    /// mains power at 60 Hz (the Americas, Korea, Taiwan, the Philippines, Saudi Arabia, half of Japan); 50 Hz elsewhere
    private static let mains60: Bool = {
        let r = Locale.current.region?.identifier ?? ""
        return ["US", "CA", "MX", "BR", "CO", "VE", "PE", "EC", "CU", "DO", "GT", "HN", "NI", "CR", "PA", "SV", "PR", "KR", "TW", "PH", "SA", "JP"].contains(r)
    }()

    /// (5 Dec) Tap the picture: the camera focuses there and judges its exposure there. p is a share of the picture
    /// (0...1 from its top left). The camera's own grid lies on its side, hence the turn; the front camera is mirrored.
    func focus(at p: CGPoint) {
        meterPoint = facingFront ? CGPoint(x: 1 - p.x, y: p.y) : p     // (11 Dec) the Film meter looks there too
        meterHold = false
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        let q = facingFront ? CGPoint(x: p.y, y: p.x) : CGPoint(x: p.y, y: 1 - p.x)
        if dev.isFocusPointOfInterestSupported {
            dev.focusPointOfInterest = q
            if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
        }
        if dev.isExposurePointOfInterestSupported {
            dev.exposurePointOfInterest = q
            if autoExp, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        }
        dev.unlockForConfiguration()
        // (5 Dec, Pulkit: "day time exposure is crazy") A tap used to move the brightness reading to that spot and leave it
        // there for good. Tap something in shade, even by accident, and every later shot in daylight was judged from that
        // dark spot and came out far too bright. Now the reading goes back to the middle of the picture six seconds after
        // the last tap, as the iPhone's own camera lets go after a while.
        focusToken += 1
        let mine = focusToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, self.focusToken == mine else { return }
            self.centreMetering()
        }
    }
    private var focusToken = 0
    /// (8 Dec, QoL) tap the focus square again: focus and brightness are found at that spot once, then held there until
    /// the next tap elsewhere (the iPhone camera's AE/AF lock)
    func lockFocus(at p: CGPoint) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        focusToken += 1                                       // no going back to the middle after six seconds
        meterHold = Self.filmMeter && meterOn      // (11 Dec) AE/AF lock: the Film meter holds where it is
        let q = facingFront ? CGPoint(x: p.y, y: p.x) : CGPoint(x: p.y, y: 1 - p.x)
        if dev.isFocusPointOfInterestSupported {
            dev.focusPointOfInterest = q
            if dev.isFocusModeSupported(.autoFocus) { dev.focusMode = .autoFocus }        // focuses once, then holds
        }
        if dev.isExposurePointOfInterestSupported {
            dev.exposurePointOfInterest = q
            if autoExp, dev.isExposureModeSupported(.autoExpose) { dev.exposureMode = .autoExpose }   // judges once, then holds
        }
        dev.unlockForConfiguration()
    }
    /// focus and brightness are judged from the middle of the picture again
    func centreMetering() {
        meterPoint = CGPoint(x: 0.5, y: 0.5); meterHold = false
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        let mid = CGPoint(x: 0.5, y: 0.5)
        if dev.isFocusPointOfInterestSupported { dev.focusPointOfInterest = mid; if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus } }
        if dev.isExposurePointOfInterestSupported {
            dev.exposurePointOfInterest = mid
            if autoExp, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        }
        dev.unlockForConfiguration()
    }

    private var lensSwitch: DispatchWorkItem?
    private var lastZoom: CGFloat = 1, autoExp = true        // what the screen shows, kept to be put back after a set-up
    func setZoom(_ z: CGFloat) {
        lastZoom = z
        // (11 Dec) Film meter, single lens: crossing 1x changes lens (a short cut, as on a film camera's lens turret);
        // never in the middle of a clip, where the zoom stays inside the lens in use
        if Self.filmMeter, !facingFront, !recorder.isRecording, let dev = device, !dev.isVirtualDevice,
           AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil,
           (z < 0.99) != (dev.deviceType == .builtInUltraWideCamera) {
            lensSwitch?.cancel()
            let job = DispatchWorkItem { [weak self] in self?.reconfigure() }
            lensSwitch = job
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: job)
            return
        }
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        dev.videoZoomFactor = factor(z, dev)
        dev.unlockForConfiguration()
    }
    /// The zooms the screen offers, in order: where each lens begins (0.5 for the wide one, 1 for the main one, 3 or 5
    /// for the long one where the phone has it), 2, and one last stop. A phone or side with one lens has 1, 2, 3, 4.
    @Published var zoomStops: [CGFloat] = [1, 2, 3, 4]
    /// the camera's own zoom number that is 1x on the screen: 2 on a phone whose widest lens is the 0.5x one
    private var zoomBase: CGFloat = 1, zoomTop: CGFloat = 4
    /// the screen's zoom as the camera's own number, kept inside what the camera can do
    private func factor(_ z: CGFloat, _ dev: AVCaptureDevice) -> CGFloat {
        min(max(dev.minAvailableVideoZoomFactor, z * zoomBase), min(dev.activeFormat.videoMaxZoomFactor, dev.maxAvailableVideoZoomFactor, zoomTop * zoomBase))
    }
    /// The back camera: all the lenses as one where the phone has them (the phone changes lens by itself as the zoom
    /// passes each one), and the main lens alone where it has not, or where the joined one lacks the picture size the film needs.
    private func backCamera() -> AVCaptureDevice? {
        // (11 Dec, Pulkit chose "single lens") the Film meter needs a single lens: the joined 0.5x/1x camera takes no
        // hand-set exposure. Below 1x it is the ultra-wide, from 1x up the main lens (2x and 4x cropped from it).
        if Self.filmMeter {
            if lastZoom < 0.99, let u = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back), pickFormat(u) != nil { return u }
            if let w = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), pickFormat(w) != nil { return w }
        }
        let kinds: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera]
        for k in kinds { if let d = AVCaptureDevice.default(k, for: .video, position: .back), pickFormat(d) != nil { return d } }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    /// Front or back camera: the camera is set up again from the start.
    /// The picture's shape. As the web app: 1:1 and 4:3 take the camera's whole 4:3 picture (1920 x 1440); 16:9 asks for its wide one (1920 x 1080).
    private var wantH = 1440
    private var lastShape = "4:3"
    func setShape(_ shape: String) {
        lastShape = shape
        if developWas != nil { return }          // a photo is being developed: it keeps its own shape; this one is used after
        renderer?.setShape(shape)
        let h = shape == "16:9" ? 1080 : 1440
        videoQueue.async {
            guard h != self.wantH else { return }
            self.wantH = h
            self.configure()
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func flip() {
        // (5 Dec) allowed while filming: the clip waits for the moment the camera needs to turn, then goes straight on
        let rec = recorder.isRecording
        if rec { recorder.hold(true) }
        videoQueue.async {
            self.facingFront.toggle()
            self.configure()
            if !self.session.isRunning { self.session.startRunning() }
            if rec { self.recorder.hold(false) }
        }
    }
    func pauseRecording(_ on: Bool) { recorder.pause(on) }
    /// (5 Dec, Auto film) What the light is like: how hard the camera is working to see (ISO x shutter time: small in
    /// sun, large in the dark) and the colour of the light in kelvin (low for lamps, high for shade).
    /// (6 Dec) the live numbers for Pro's readout: ISO, shutter time in seconds, colour of the light in kelvin
    var readout: (iso: Int, shutter: Double, kelvin: Int)? {
        guard let dev = device, let l = light else { return nil }
        return (Int(dev.iso.rounded()), dev.exposureDuration.seconds, Int((l.kelvin / 100).rounded()) * 100)
    }
    var light: (work: Double, kelvin: Double)? {
        guard let dev = device else { return nil }
        // (5 Dec, the app stopped dead here on the phone) while the camera is still settling its colour, its numbers can be
        // outside what this question accepts, and asking with them ends the app. They are brought inside the limits first.
        var g = dev.deviceWhiteBalanceGains
        let top = dev.maxWhiteBalanceGain
        guard top >= 1, g.redGain.isFinite, g.greenGain.isFinite, g.blueGain.isFinite else { return nil }
        g.redGain = min(max(1, g.redGain), top); g.greenGain = min(max(1, g.greenGain), top); g.blueGain = min(max(1, g.blueGain), top)
        let k = Double(dev.temperatureAndTintValues(for: g).temperature)
        return (Double(dev.iso) * dev.exposureDuration.seconds, k)
    }

    /// (5 Dec) Is the scene dark enough to want the light? Judged the way the camera itself judges: how long the shutter
    /// stays open times how much it has had to boost the picture. A lit room in daytime gives about 3 to 6; a dim room
    /// in the evening 15 and up. Only asked at the moment of shooting, with the light off, so the light cannot fool it.
    var isDark: Bool {
        guard let dev = device, dev.hasTorch else { return false }
        return Double(dev.iso) * dev.exposureDuration.seconds > 12
    }
    var hasLight: Bool { device?.hasTorch ?? false }

    func setTorch(_ on: Bool) {
        guard let dev = device, dev.hasTorch, (try? dev.lockForConfiguration()) != nil else { DispatchQueue.main.async { self.torch = false }; return }
        dev.torchMode = on ? .on : .off
        dev.unlockForConfiguration()
        DispatchQueue.main.async { self.torch = on }
    }

    /// White balance (3 Dec): 0 the phone decides (as before); 1 sun, 2 cloud, 3 lamp lock the camera to that light,
    /// like loading daylight or tungsten film, so warm lamplight stays warm instead of being "fixed".
    private var wbMode = 0
    func setWhiteBalance(_ m: Int) { wbMode = m; applyWhiteBalance() }
    /// (11 Dec, button check) what the camera itself reports, so a control that does nothing cannot pass unseen
    var testState: [String: Double] {
        guard let d = device else { return [:] }
        var o: [String: Double] = ["locked": d.exposureMode == .locked ? 1 : 0, "iso": Double(d.iso), "zoom": Double(d.videoZoomFactor),
                                   "zoomBase": Double(zoomBase), "torch": d.torchMode == .on ? 1 : 0, "front": d.position == .front ? 1 : 0,
                                   "fx": Double(d.focusPointOfInterest.x), "fy": Double(d.focusPointOfInterest.y)]
        if let c = videoOut.connection(with: .video) { o["steady"] = c.activeVideoStabilizationMode == .off ? 0 : 1 }
        return o
    }
    private var wbSoft = false, wbN = 0
    /// (11 Dec) the light chosen, done by the app: the camera balanced the picture for the light it found (its auto
    /// gains); the gains it would use for the chosen light, over the ones it used, put back the colour that light gives
    /// (a lamp room on "Sun" turns orange, as on daylight film). Read every twelfth camera picture and eased.
    private func wbFollow() {
        guard wbSoft, let dev = device else { return }
        wbN += 1; if wbN % 12 != 1 { return }
        let top = dev.maxWhiteBalanceGain
        var now = dev.deviceWhiteBalanceGains
        guard top >= 1, now.redGain.isFinite, now.greenGain > 0, now.blueGain.isFinite else { return }
        now.redGain = min(max(1, now.redGain), top); now.greenGain = min(max(1, now.greenGain), top); now.blueGain = min(max(1, now.blueGain), top)
        let kelvin: Float = wbMode == 1 ? 5500 : wbMode == 2 ? 6500 : 3200
        var want = dev.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: kelvin, tint: 0))
        guard want.redGain.isFinite, want.greenGain > 0, want.blueGain.isFinite else { return }
        want.redGain = min(max(1, want.redGain), top); want.greenGain = min(max(1, want.greenGain), top); want.blueGain = min(max(1, want.blueGain), top)
        var m = SIMD3<Float>((want.redGain / want.greenGain) / (now.redGain / now.greenGain), 1, (want.blueGain / want.greenGain) / (now.blueGain / now.greenGain))
        m = m.clamped(lowerBound: SIMD3<Float>(repeating: 0.25), upperBound: SIMD3<Float>(repeating: 4))
        let was = renderer?.wbMul ?? SIMD3<Float>(1, 1, 1)
        renderer?.wbMul = was + (m - was) * 0.5
        Self.lastWB = String(format: "wb soft: x %.2f %.2f %.2f", m.x, m.y, m.z)
    }
    static var lastWB = ""
    private func applyWhiteBalance() {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        defer { dev.unlockForConfiguration() }
        // (11 Dec, Pulkit: "is wb working?" - measured: Auto, Sun and Lamp gave the very same camera colour) the joined
        // 0.5x/1x camera cannot be locked to a light, so the choice did nothing. Where it cannot, the camera stays on auto
        // and the app shifts the colour itself (wbFollow below), as a film loaded for that light would.
        wbSoft = wbMode != 0 && !dev.isLockingWhiteBalanceWithCustomDeviceGainsSupported
        if wbMode == 0 || wbSoft {
            if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { dev.whiteBalanceMode = .continuousAutoWhiteBalance }
            if wbMode == 0 { renderer?.wbMul = SIMD3<Float>(1, 1, 1) }
            return
        }
        renderer?.wbMul = SIMD3<Float>(1, 1, 1)
        let kelvin: Float = wbMode == 1 ? 5500 : wbMode == 2 ? 6500 : 3200
        var g = dev.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: kelvin, tint: 0))
        let top = dev.maxWhiteBalanceGain
        g.redGain = min(max(1, g.redGain), top); g.greenGain = min(max(1, g.greenGain), top); g.blueGain = min(max(1, g.blueGain), top)
        dev.setWhiteBalanceModeLocked(with: g, completionHandler: nil)
    }


    /// (11 Dec) The Film meter. Reads the camera picture's brightness the way a film camera's meter does (weighted to the
    /// middle, or to where the picture was tapped), works out how far off it is in stops from the picture's own exposure,
    /// and moves the exposure there itself: quickly when the picture is too bright (a light came into view: no white
    /// flash), slowly when it is too dark (as a film camera's needle settles). The shutter stays as long as the lamps allow
    /// (as on a film camera: natural movement blur); the sensitivity (ISO) does the rest, and only in bright sun does the
    /// shutter get shorter.
    private func runMeter(_ pb: CVPixelBuffer, _ sb: CMSampleBuffer) {
        guard let dev = device else { Self.lastMeter = "meter: no camera"; return }
        guard dev.isExposureModeSupported(.custom) else { Self.lastMeter = "meter: this camera (\(dev.deviceType.rawValue)) has no hand-set exposure"; return }
        guard CVPixelBufferLockBaseAddress(pb, .readOnly) == kCVReturnSuccess else { Self.lastMeter = "meter: picture not readable"; return }
        var sum = 0.0, wsum = 0.0, clip = 0.0
        if let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) {
            let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0), bpr = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
            let full = CVPixelBufferGetPixelFormatType(pb) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            let px = Double(meterPoint.x), py = Double(meterPoint.y)
            for y in stride(from: 8, to: h, by: 24) {
                let row = base.advanced(by: y * bpr).assumingMemoryBound(to: UInt8.self)
                let dy = Double(y) / Double(h) - py
                for x in stride(from: 8, to: w, by: 24) {
                    var v = Double(row[x]); if !full { v = (v - 16) * 255 / 219 }
                    let dx = Double(x) / Double(w) - px
                    let wt = 0.35 + exp(-(dx * dx + dy * dy) / 0.045)
                    sum += wt * v; wsum += wt; if v >= 250 { clip += wt }
                }
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, .readOnly)
        guard wsum > 0 else { return }
        let mean = max(1, sum / wsum), clipShare = clip / wsum
        var e = 2.2 * log2(Self.meterTarget / mean)                 // stops away from the aim
        if clipShare > 0.02 { e -= min(1.5, (clipShare - 0.02) * 15) }   // a lot of the picture blown: come down further
        // the exposure this very picture was taken with (its own notes), so the camera's delay cannot fool the meter
        var e0 = dev.exposureDuration.seconds * Double(dev.iso)
        if let exif = CMGetAttachment(sb, key: kCGImagePropertyExifDictionary, attachmentModeOut: nil) as? [String: Any],
           let t = exif[kCGImagePropertyExifExposureTime as String] as? Double,
           let iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue, t > 0, iso > 0 { e0 = t * iso }
        guard e0 > 0 else { return }
        if meterLogE == 0 { meterLogE = log2(dev.exposureDuration.seconds * Double(dev.iso)) }
        let d = log2(e0) + e - meterLogE
        Self.lastMeter = String(format: "meter: centre %.0f of 255, blown %.1f%%, %+.2f stop", mean, clipShare * 100, e)
        if abs(d) < 0.08 { return }
        meterLogE += d * (d < 0 ? 0.5 : 0.12)                      // down fast, up slowly
        let f = dev.activeFormat
        let maxT = dev.activeMaxExposureDuration.isValid && dev.activeMaxExposureDuration.seconds > 0 ? dev.activeMaxExposureDuration.seconds : f.maxExposureDuration.seconds
        let minT = f.minExposureDuration.seconds
        let total = exp2(meterLogE)
        var t = min(maxT, 1.0 / Double(max(1, fps)) / 2)           // the film camera's shutter: half the frame time (180 degrees)
        t = min(t, maxT)
        var iso = total / t
        if iso < Double(f.minISO) { iso = Double(f.minISO); t = max(minT, total / iso) }
        if iso > Double(f.maxISO) { iso = Double(f.maxISO); t = min(maxT, max(t, total / iso)) }
        meterLogE = log2(t * iso)
        guard (try? dev.lockForConfiguration()) != nil else { return }
        dev.setExposureModeCustom(duration: CMTime(seconds: t, preferredTimescale: 1_000_000), iso: Float(iso), completionHandler: nil)
        dev.unlockForConfiguration()
        meterOn = true
    }

    /// Auto exposure on: the phone keeps adjusting. Off: the exposure stays where it is now.
    func setAutoExposure(_ on: Bool) {
        autoExp = on
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        if on, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        else if !on, dev.isExposureModeSupported(.locked) { dev.exposureMode = .locked }
        dev.unlockForConfiguration()
    }

    /// Zoom smoothly to a step (1×, 2×, 3×), like the iPhone camera.
    func rampZoom(_ z: CGFloat) {
        lastZoom = z
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        dev.ramp(toVideoZoomFactor: factor(z, dev), withRate: 6)
        dev.unlockForConfiguration()
    }

    func startRecording(fps: Int, done: @escaping (Bool) -> Void) {
        guard let r = renderer else { done(false); return }
        recorder.start(width: r.fullSize.0, height: r.fullSize.1, fps: fps, done: done)     // full size: the screen may be drawn smaller
    }

    func stopRecording(_ done: @escaping (URL?) -> Void) { recorder.stop(done) }
    var clipWasTooShort: Bool { recorder.tooShort }

    // (4 Dec) My films: one camera picture is held and shown through every film, so the small pictures all match
    private let holdLock = NSLock()
    private var holding = false
    private var held: CVPixelBuffer?
    private var lastPB: CVPixelBuffer?                    // (7 Dec) the camera's latest picture, untouched, for "Change look" later
    /// (7 Dec, quality of life: "change the look afterwards") the camera's own picture, before any film: upright, cut to
    /// the picture's shape, mirrored as the shot was. Kept beside the photo so another look can be put on it later.
    func original() -> UIImage? {
        guard let ci = uprightCI(), let cg = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
    /// the camera's latest picture, upright, mirrored as shots are, cut to the picture's shape
    private func uprightCI() -> CIImage? {
        holdLock.lock(); let pb = lastPB; holdLock.unlock()
        guard let pb else { return nil }
        let mirror = UserDefaults.standard.object(forKey: "mirrorFront") as? Bool ?? true
        var ci = CIImage(cvPixelBuffer: pb).oriented(facingFront ? (mirror ? .leftMirrored : .left) : .right)
        let e = ci.extent
        var aspect: CGFloat = 3.0 / 4.0
        if let r = renderer { aspect = CGFloat(r.fullSize.0) / CGFloat(max(r.fullSize.1, 1)) }
        var cut = e
        if e.width / e.height > aspect { cut.size.width = e.height * aspect; cut.origin.x += (e.width - cut.width) / 2 }
        else { cut.size.height = e.width / aspect; cut.origin.y += (e.height - cut.height) / 2 }
        ci = ci.cropped(to: cut)
        return ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
    }

    // MARK: - (8 Dec, QoL) manual focus with its glow, and the brightness graph
    private let smallCtx = CIContext(options: [.cacheIntermediates: false])
    private func small(_ side: CGFloat) -> CIImage? {
        guard let ci = uprightCI() else { return nil }
        let k = side / max(ci.extent.width, ci.extent.height)
        return ci.transformed(by: CGAffineTransform(scaleX: k, y: k))
    }
    /// nil: the camera focuses by itself again. 0 near ... 1 far.
    func setManualFocus(_ v: Float?) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        if let v, dev.isLockingFocusWithCustomLensPositionSupported {
            focusToken += 1                                       // a tap's six-second return to the middle must not undo it
            dev.setFocusModeLocked(lensPosition: min(max(v, 0), 1), completionHandler: nil)
        } else if dev.isFocusModeSupported(.continuousAutoFocus) {
            dev.focusMode = .continuousAutoFocus
        }
        dev.unlockForConfiguration()
    }
    /// what is sharp right now, as orange edges on a clear picture the picture's shape (focus peaking)
    func focusEdges() -> UIImage? {
        guard let ci = small(480) else { return nil }
        let r = ci.extent
        // (8 Dec, Pulkit: "focus guide is broken, shows weird outlines") in a dim room the camera's noise was read as sharp
        // detail and outlined all over. Now the noise is smoothed out first, and only the sharpest edges in this picture
        // show: the line is set from the strongest edge found, so a soft, out-of-focus picture shows next to nothing
        let calm = ci.applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": 0.06, "inputSharpness": 0.2])
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.7]).cropped(to: r)
        let strength = calm.applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 6])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]).cropped(to: r)
        var top: Float = 1
        var px = [UInt8](repeating: 0, count: 4)
        let peak = strength.applyingFilter("CIAreaMaximum", parameters: [kCIInputExtentKey: CIVector(cgRect: r)])
        smallCtx.render(peak, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        top = Float(px[0]) / 255
        let line = max(0.3, 0.55 * top)                 // never below 0.3: a flat, blurry picture shows nothing
        let edges = strength.applyingFilter("CIColorThreshold", parameters: ["inputThreshold": line])
        let orange = CIImage(color: CIColor(red: 0.93, green: 0.59, blue: 0.24)).cropped(to: r)
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: r)
        let out = orange.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: clear, kCIInputMaskImageKey: edges])
        guard let cg = smallCtx.createCGImage(out, from: r) else { return nil }
        return UIImage(cgImage: cg)
    }
    /// how much of the picture sits at each brightness, dark to bright, the largest at 1
    func brightness(bins n: Int = 48) -> [Float] {
        guard let ci = small(160), let cg = smallCtx.createCGImage(ci, from: ci.extent) else { return [] }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        guard ok else { return [] }
        var bins = [Float](repeating: 0, count: n)
        for i in 0..<(w * h) {
            let y = 0.299 * Float(px[i * 4]) + 0.587 * Float(px[i * 4 + 1]) + 0.114 * Float(px[i * 4 + 2])
            bins[min(n - 1, Int(y / 256 * Float(n)))] += 1
        }
        let top = max(bins.max() ?? 1, 1)
        return bins.map { $0 / top }
    }
    /// (6 Dec, Pulkit: "camera doesn't work") The screen is paused (held still, not drawn) while the app makes pictures for
    /// itself: the film tray's previews, the test sheet, the looks' pictures. These used to each switch the pause on and
    /// off on their own, so one could switch it off under another, or one that never finished left the camera frozen. Now
    /// each asks for a pause and gives it back; the screen moves again when nobody holds one, and never later than 30 s.
    private var pauses = 0
    private var pauseGen = 0
    func pause(_ on: Bool) {
        let apply = { [weak self] in
            guard let self else { return }
            self.pauses = max(0, self.pauses + (on ? 1 : -1))
            let p = self.pauses > 0
            self.renderer?.quiet = p
            self.holdPicture(p)
            if p && on {
                self.pauseGen += 1
                let g = self.pauseGen
                DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                    guard let self, self.pauseGen == g, self.pauses > 0 else { return }
                    self.pauses = 0; self.renderer?.quiet = false; self.holdPicture(false)
                }
            }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }
    func holdPicture(_ on: Bool) { holdLock.lock(); holding = on; if !on { held = nil }; holdLock.unlock() }

    /// (4 Dec, Pulkit: "i'd like to be able to develop my film") A photo from the library takes the camera's place and
    /// stays there, so it can be seen through any film and edited with every slider, until endDevelop.
    /// Gives back the photo's shape (height over width), nil if it could not be opened.
    private var developWas: (mirror: Bool, step: Int, fx: Int)?
    func beginDevelop(_ image: UIImage) -> CGFloat? {
        guard let r = renderer, !recorder.isRecording, let pb = PhotoImport.pixelBuffer(from: image) else { return nil }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        let size = PhotoImport.frameSize(width: w, height: h)
        if developWas == nil { developWas = (r.mirror, r.step, r.fxStyle) }
        r.mirror = false; r.step = 0; r.fxStyle = 0      // (6 Dec, audit) no Split or Echo on a photo being developed
        r.setShape(width: size.0, height: size.1)
        holdLock.lock(); holding = true; held = pb; holdLock.unlock()
        return CGFloat(h) / CGFloat(w)
    }
    func endDevelop() {
        guard let r = renderer, let was = developWas else { return }
        developWas = nil
        holdPicture(false)
        r.mirror = was.mirror; r.step = was.step; r.fxStyle = was.fx
        r.shotRect = nil
        r.setShape(lastShape)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === videoOut {
            guard var pb = CMSampleBufferGetImageBuffer(sb) else { return }
            holdLock.lock()
            if holding { if held == nil { held = pb }; if let h = held { pb = h } } else { lastPB = pb }
            holdLock.unlock()
            // the camera's real exposure for this picture (shutter time x boost), from the picture's own notes; else the camera's settings
            var gain: Double? = nil
            if FilmRenderer.realDay, let exif = CMGetAttachment(sb, key: kCGImagePropertyExifDictionary, attachmentModeOut: nil) as? [String: Any],
               let t = exif[kCGImagePropertyExifExposureTime as String] as? Double,
               let iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue { gain = t * iso }
            else if FilmRenderer.realDay, let d = device { gain = d.exposureDuration.seconds * Double(d.iso) }   // only read when used
            wbFollow()
            renderer?.process(pb, time: CMSampleBufferGetPresentationTimeStamp(sb), hlg: hlg, gain: gain)
            // (11 Dec) the Film meter, every third camera picture; the HDR picture keeps the
            // phone's own exposure for now
            if Self.filmMeter, !autoExp || hlg || holding { Self.lastMeter = "meter: off because exp lock \(autoExp ? 0 : 1) hdr \(hlg ? 1 : 0) hold \(holding ? 1 : 0)" }
            if Self.filmMeter, autoExp, !hlg, !holding {
                meterN += 1
                if meterN % 3 == 0, !meterHold { runMeter(pb, sb) }
            } else if meterOn {
                meterOn = false; meterLogE = 0
                if autoExp, let dev = device, (try? dev.lockForConfiguration()) != nil {
                    if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
                    dev.unlockForConfiguration()
                }
            }
        } else {
            recorder.appendAudio(sb)
            if renderer?.fxStyle == 4 || recorder.isRecording { listenForBeat(sb) }
        }
    }
    // (6 Dec) Beat: a kick is a sudden jump in loudness over the last second's average, at most about 4 a second
    private var loudAvg: Float = 0, lastKick = 0.0
    /// (7 Dec, quality of life) how loud the mic is while a clip records, 0...1, for the little meter beside the time
    static var micLevel: Float = 0
    private func listenForBeat(_ sb: CMSampleBuffer) {
        guard let fd = CMSampleBufferGetFormatDescription(sb), let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fd)?.pointee,
              let block = CMSampleBufferGetDataBuffer(sb) else { return }
        var len = 0; var ptr: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &len, dataPointerOut: &ptr) == noErr, let ptr else { return }
        var sum: Float = 0, n = 0
        if asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0 {
            ptr.withMemoryRebound(to: Float.self, capacity: len / 4) { f in for i in stride(from: 0, to: len / 4, by: 2) { sum += f[i] * f[i]; n += 1 } }
        } else {
            ptr.withMemoryRebound(to: Int16.self, capacity: len / 2) { f in for i in stride(from: 0, to: len / 2, by: 2) { let v = Float(f[i]) / 32768; sum += v * v; n += 1 } }
        }
        guard n > 0 else { return }
        let loud = (sum / Float(n)).squareRoot()
        Self.micLevel = max(0, min(1, (20 * log10(max(loud, 1e-5)) + 50) / 50))   // -50 dB .. 0 dB
        guard renderer?.fxStyle == 4 else { return }
        let now = CACurrentMediaTime()
        if loud > 0.02 && loud > loudAvg * 1.6 && now - lastKick > 0.25 { lastKick = now; renderer?.beat() }
        loudAvg = loudAvg * 0.95 + loud * 0.05
    }
}

// MARK: - Camera Control: a film picker on the side button (iOS 18)
extension CameraModel {
    fileprivate func addCameraControl() {
        guard #available(iOS 18.0, *), session.supportsControls else { return }
        for c in session.controls { session.removeControl(c) }
        let picker = AVCaptureIndexPicker("Film", symbolName: "film", localizedIndexTitles: Films.all.map(\.name))
        picker.setActionQueue(.main) { [weak self] i in self?.onFilmPicked?(i) }
        if session.canAddControl(picker) { session.addControl(picker); filmPicker = picker }
        session.setControlsDelegate(self, queue: controlsQueue)
    }
    /// keep the side button's film in step with the strip
    func showFilm(_ i: Int) {
        guard #available(iOS 18.0, *), let p = filmPicker as? AVCaptureIndexPicker, i >= 0, i < p.localizedIndexTitles.count else { return }
        if p.selectedIndex != i { p.selectedIndex = i }
    }
}

@available(iOS 18.0, *)
extension CameraModel: AVCaptureSessionControlsDelegate {
    func sessionControlsDidBecomeActive(_ session: AVCaptureSession) {}
    func sessionControlsWillEnterFullscreenAppearance(_ session: AVCaptureSession) {}
    func sessionControlsWillExitFullscreenAppearance(_ session: AVCaptureSession) {}
    func sessionControlsDidBecomeInactive(_ session: AVCaptureSession) {}
}

import AVFoundation
import ImageIO
import CoreImage
import UIKit

/// The phone's camera and microphone. Picks a 3:4 picture with HDR (HLG, 10 bit) when the phone has it,
/// so bright lights keep their brightness and halation can find them.
final class CameraModel: NSObject, ObservableObject,
                         AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    /// (11 Dec, measured indoors: 1.5 under came out too bright and pinker) the HDR picture aimed 2 stops under.
    /// (14 Dec, Pulkit's curtain video: the shade broke into hard teal / navy / black patches) at 2 under the shade sat in the
    /// HDR picture's last few dark steps, where the camera's own noise clean-up leaves flat plateaus, and the lift back to the
    /// plain picture (20-40 times there) turned each step into a hard jump. Now 1 under: twice the light on the sensor, more
    /// steps in the shade. The conversion takes the stop back out (hdrScale), so the film sees the same brightness as before;
    /// the HDR picture now holds up to about 2.1 times white above white (was 4.3).
    static let hdrBias: Float = -1.0
    /// the HDR picture's light that is the plain picture's white: 0.234 at 2 under (fitted, 11 Dec), times 2 per stop less under
    static let hdrScale: Double = 0.234 * pow(2, Double(-2.0 - hdrBias) * -1)
    static var lastSpace = ""
    // (11 Dec) The Film meter (app-set exposure) was tried and removed: the joined 0.5x/1x camera takes no hand-set exposure,
    // and on a single lens 0.5x became a jump ("this isn't fun to use"). Its code is on branch good/2026-12-11-1200.
    private var mbN = 0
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
    /// (13 Dec night, the record-button hang) the camera's settings (its speed, the torch) are changed on their own line, never
    /// on the screen's: changing them waits for the camera, and while the camera is busy (settling its exposure, starting up)
    /// that wait froze the whole screen. One line, so the changes still happen in the order they were asked for.
    private let camQueue = DispatchQueue(label: "reel8.camera.settings", qos: .userInitiated)
    static let stillQueue = DispatchQueue(label: "reel8.still", qos: .userInitiated)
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
                    DispatchQueue.main.async { self.ready = true; self.prepareRecorder(after: 5) }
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
        physical = false; physUltra = false        // set again by backCamera() when a slide film locks the camera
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
        // (13 Dec, Pulkit: "yes") full-detail photos: a real still from the camera, as well as the live picture
        if Self.fullPhotoOn, session.canAddOutput(photoOut) { session.addOutput(photoOut) }

        let pick = pickFormat(dev).map { withHDR($0, dev) }
        if let pick, (try? dev.lockForConfiguration()) != nil {
            dev.activeFormat = pick.format
            let d = CMVideoFormatDescriptionGetDimensions(pick.format.formatDescription)
            print("Reel8 camera mode: \(d.width)x\(d.height) binned=\(pick.format.isVideoBinned) fps=\(pick.format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }) scaled to \(String(describing: scaleTo))")
            if pick.hlg { dev.activeColorSpace = .HLG_BT2020 }
            dev.unlockForConfiguration()
        }
        applyWhiteBalance()
        if session.outputs.contains(photoOut), let big = dev.activeFormat.supportedMaxPhotoDimensions.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
            photoOut.maxPhotoDimensions = big
            if let c = photoOut.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            print("Reel8 still photos: up to \(big.width)x\(big.height), raw \(photoOut.availableRawPhotoPixelFormatTypes.contains { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) })")
        }
        let ten = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, eight = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange   // as Safari on iPhone
        let canTen = videoOut.availableVideoPixelFormatTypes.contains(ten)
        hlg = (pick?.hlg ?? false) && canTen
        // (8 Dec) the HDR picture: the camera aims darker, so bright windows keep more; the conversion lifts the rest.
        // (developer sessions) at half a stop under, a bright screen's top greys hit the top of the HDR picture: now 2 under
        if (try? dev.lockForConfiguration()) != nil {
            let bias: Float = hlg ? CameraModel.hdrBias : (FilmRenderer.headroomOn ? -FilmRenderer.headroomStops : 0)   // (12 Dec) headroom for lamps
            dev.setExposureTargetBias(min(max(bias, dev.minExposureTargetBias), dev.maxExposureTargetBias), completionHandler: nil)
            Self.smoothFocus(dev)                           // (15 Dec) from the start, not only after a tap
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
        if physical {      // (13 Dec) one lens at a time: the 0.5x lens's own zoom 1 is 0.5x on the screen
            let hasUltra = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil
            base = physUltra ? 2 : 1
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
    private var stepWas = false
    private var spareFps = 0
    /// (13 Dec night) the spare movie writer made for the clip size and speed now in use, a moment from now (Recorder)
    func prepareRecorder(after secs: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
            guard self.ready, let r = self.renderer, !self.recorder.isRecording else { return }
            self.recorder.prepareSpare(width: r.fullSize.0, height: r.fullSize.1, fps: self.fps)
        }
    }
    func setFPS(_ fps: Int) {
        self.fps = fps
        renderer?.fps = fps
        if fps != spareFps { spareFps = fps; prepareRecorder(after: 2) }
        let mix = (renderer?.step ?? 0) > 0
        stepWas = mix
        camQueue.async { self.applyRate(fps, mix) }
    }
    private func applyRate(_ fps: Int, _ mix: Bool) {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        let ranges = dev.activeFormat.videoSupportedFrameRateRanges
        // (6 Dec, lag and heat) The camera ran at 60 pictures a second whatever the film's speed, and every picture costs the
        // chip and the battery. The film needs twice its own speed to mix two pictures into each frame (FilmRenderer's
        // rateFits: 1.9 times or more), so the camera now runs at exactly that: 36 for 18, 48 for 24. 40% fewer pictures at 18.
        // (12 Dec, heat: the video thread spent ~5-7 ms on every camera picture, 48 a second at 24) since 11 Dec each film
        // frame is made from one camera picture (clips too), so the second picture was thrown away. The camera now runs at
        // the film's own speed; only step printing, which keeps the shutter open over several pictures, takes twice.
        let want = Double(fps * (mix ? 2 : 1))
        let fits = Self.rateFromFilm && ranges.contains { $0.minFrameRate <= want && want <= $0.maxFrameRate }
        let rate = fits ? Int(want) : ranges.contains { $0.maxFrameRate >= 60 } ? 60 : ranges.contains { $0.maxFrameRate >= 30 } ? 30 : fps
        let t = CMTime(value: 1, timescale: CMTimeScale(rate))
        dev.activeVideoMinFrameDuration = t
        dev.activeVideoMaxFrameDuration = t
        // (10 Dec, Pulkit: bands across the picture at 24 frames a second, "when i go from 24 -> 18 fps, it gets sorted")
        // Lamps on mains power pulse 100 times a second (120 where the mains is 60 Hz). The phone reads its picture line by
        // line, so an exposure that is not a whole number of pulses catches a different part of the pulse on each line:
        // bands. At 24 the camera takes 48 pictures a second and in dim light held each open for 1/48 s (2.08 pulses).
        // The longest exposure is now the largest whole number of pulses that fits: 1/50 s here (1/60 on 60 Hz mains).
        // the longest exposure stays half a film frame, as a film camera's 180 degree shutter (1/50 at 24), whatever the rate
        let half = 1.0 / (Self.mains60 ? 120.0 : 100.0), frame = 1.0 / Double(max(rate, fps * 2))
        let pulses = max(1, (frame / half + 0.001).rounded(.down))
        let longest = CMTime(seconds: pulses * half, preferredTimescale: 1_000_000)
        let f = dev.activeFormat
        if CMTimeCompare(longest, f.minExposureDuration) >= 0, CMTimeCompare(longest, f.maxExposureDuration) <= 0 { dev.activeMaxExposureDuration = longest }
        print(String(format: "Reel8 lamps: %d pictures a second, longest exposure 1/%.0f s", rate, 1 / (pulses * half)))
        dev.unlockForConfiguration()
    }
    /// (12 Dec 13:38, Pulkit picked "1": smooth viewfinder only while zooming) the screen shows the film at its own speed
    /// (24 or 18 pictures a second), so a zoom moved in visible steps. While a finger is on the zoom the camera and the
    /// screen run at 60, as the glass viewfinder of a real camera would; on letting go they go back to the film's speed.
    /// Never while recording (the clip keeps the film's speed) or step printing.
    private(set) var smoothing = false
    func smoothView(_ on: Bool) {
        if on == smoothing { return }
        if on, (recorder.isRecording || (renderer?.step ?? 0) > 0) { return }
        if !on { smoothing = false; setFPS(fps); return }
        // (13:42, his recording: "breathing" while zooming) going to 60 made the longest exposure drop from 1/50 to 1/100, so
        // the camera doubled its ISO mid-zoom and the picture pulsed in brightness. Now it goes to twice the film's speed
        // (48 at 24, 36 at 18): the 1/50 exposure still fits, so nothing about the exposure changes, only the smoothness
        let want = Double(fps * 2)
        guard let dev = device, dev.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= want && want <= $0.maxFrameRate }) else { return }
        smoothing = true
        renderer?.fps = fps * 2
        camQueue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            let t = CMTime(value: 1, timescale: CMTimeScale(want))
            dev.activeVideoMinFrameDuration = t
            dev.activeVideoMaxFrameDuration = t
            dev.unlockForConfiguration()
        }
    }
    /// mains power at 60 Hz (the Americas, Korea, Taiwan, the Philippines, Saudi Arabia, half of Japan); 50 Hz elsewhere
    private static let mains60: Bool = {
        let r = Locale.current.region?.identifier ?? ""
        return ["US", "CA", "MX", "BR", "CO", "VE", "PE", "EC", "CU", "DO", "GT", "HN", "NI", "CR", "PA", "SV", "PR", "KR", "TW", "PH", "SA", "JP"].contains(r)
    }()

    /// (5 Dec) Tap the picture: the camera focuses there and judges its exposure there. p is a share of the picture
    /// (0...1 from its top left). The camera's own grid lies on its side, hence the turn; the front camera is mirrored.
    func focus(at p: CGPoint) {
        guard let dev = device else { return }
        let q = facingFront ? CGPoint(x: p.y, y: p.x) : CGPoint(x: p.y, y: 1 - p.x), ae = autoExp
        camQueue.async {                                     // (13 Dec night) off the screen's thread, as the camera's speed
            guard (try? dev.lockForConfiguration()) != nil else { return }
            if dev.isFocusPointOfInterestSupported {
                dev.focusPointOfInterest = q
                if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus; Self.smoothFocus(dev) }
            }
            if dev.isExposurePointOfInterestSupported {
                dev.exposurePointOfInterest = q
                if ae, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            }
            dev.unlockForConfiguration()
        }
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
    /// (15 Dec, Pulkit's balcony clips: distant detail crawling, not in the iPhone camera or Dehancer) measured: our picture
    /// changed size 0.084% and turned 0.044 degrees from frame to frame (iPhone camera 0.009% and 0.007). The camera was on
    /// continuous focus without Apple's smooth autofocus, so it made small quick corrections all the time, and this lens
    /// changes size a little as it focuses. Smooth autofocus (made for video) moves focus slowly instead, as a person
    /// turning a focus ring would. Needs the device locked for configuration.
    static func smoothFocus(_ dev: AVCaptureDevice) {
        if dev.isSmoothAutoFocusSupported, !dev.isSmoothAutoFocusEnabled { dev.isSmoothAutoFocusEnabled = true }
    }
    func lockFocus(at p: CGPoint) {
        guard let dev = device else { return }
        focusToken += 1                                       // no going back to the middle after six seconds
        let q = facingFront ? CGPoint(x: p.y, y: p.x) : CGPoint(x: p.y, y: 1 - p.x), ae = autoExp
        camQueue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            if dev.isFocusPointOfInterestSupported {
                dev.focusPointOfInterest = q
                if dev.isFocusModeSupported(.autoFocus) { dev.focusMode = .autoFocus }        // focuses once, then holds
            }
            if dev.isExposurePointOfInterestSupported {
                dev.exposurePointOfInterest = q
                if ae, dev.isExposureModeSupported(.autoExpose) { dev.exposureMode = .autoExpose }   // judges once, then holds
            }
            dev.unlockForConfiguration()
        }
    }
    /// focus and brightness are judged from the middle of the picture again
    func centreMetering() {
        guard let dev = device else { return }
        let ae = autoExp
        camQueue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            let mid = CGPoint(x: 0.5, y: 0.5)
            if dev.isFocusPointOfInterestSupported { dev.focusPointOfInterest = mid; if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus; Self.smoothFocus(dev) } }
            if dev.isExposurePointOfInterestSupported {
                dev.exposurePointOfInterest = mid
                if ae, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            }
            dev.unlockForConfiguration()
        }
    }

    private var lastZoom: CGFloat = 1, autoExp = true        // what the screen shows, kept to be put back after a set-up
    func setZoom(_ z: CGFloat) {
        lastZoom = z
        // (13 Dec) a slide film locked to daylight uses one lens at a time: passing 1x changes lens (hysteresis 0.98/1.02)
        if physical, !recorder.isRecording, physUltra ? z > 1.02 : z < 0.98,
           AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil { relens(); return }
        guard let dev = device else { return }
        // (12 Dec 13:34, Pulkit: "the zooming in feels a bit jerky and unnatural") the zoom was set in a jump at every touch
        // event, which arrive unevenly. Now the camera glides to it (Apple's own ramp, which the next call takes over), as
        // the iPhone Camera does: fast enough to keep up with the finger, smooth between touches
        // (13 Dec night) set off the screen's thread: a touch never waits for a busy camera
        camQueue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            let f = self.factor(z, dev)
            if abs(f - dev.videoZoomFactor) >= 0.002 { dev.ramp(toVideoZoomFactor: f, withRate: 12) }
            dev.unlockForConfiguration()
        }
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
        if wantsLock() {      // (13 Dec) slide film: a single lens, so the colour can be locked to daylight
            if lastZoom < 0.99, let u = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back),
               u.isLockingWhiteBalanceWithCustomDeviceGainsSupported, pickFormat(u) != nil { physical = true; physUltra = true; return u }
            if let w = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
               w.isLockingWhiteBalanceWithCustomDeviceGainsSupported, pickFormat(w) != nil { physical = true; return w }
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
        prepareRecorder(after: 2.5)                  // the clip size follows the shape
        let tall = shape == "Free" && FilmRenderer.freeRatio > 1.45     // Free taller than 4:3 is cut from the wide camera picture too
        let h = shape == "16:9" || shape == "1.66" || tall ? 1080 : 1440      // (11 Dec) Super 16's 1.66 is cut from the wide camera picture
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
        guard let dev = device, dev.hasTorch else { DispatchQueue.main.async { self.torch = false }; return }
        camQueue.async {
            guard (try? dev.lockForConfiguration()) != nil else { DispatchQueue.main.async { self.torch = false }; return }
            dev.torchMode = on ? .on : .off
            dev.unlockForConfiguration()
            DispatchQueue.main.async { self.torch = on }
        }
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
    private var wbSoft = false, wbN = 0, wbLogN = 0, heldM = 0.0, heldAway = 0
    /// (16 Dec, Pulkit: "yes", the live colour test: 500T and 200T swung 13 to 16 in warmth while held still, the others under 1)
    /// the phone's auto colour is no longer left running under a film. Once the light has been steady it is locked, as a film
    /// camera's balance is: nothing moves, so nothing has to be undone late. It is let go only when the light really changes
    /// (the camera picture's own warmth moved more than 0.15 for about 3 seconds), never during a clip, and locked again 1.5 s on.
    private var wbLocked = false, wbLockWarm = Double.nan, wbAwayN = 0, wbFreeAt = Date.distantPast
    /// (13 Dec, Pulkit: "let's try") a slide film's colour is fixed in the factory and gets no lab correction, so on a slide
    /// film the camera is locked to daylight, as the film is, instead of running on the phone's auto colour and being
    /// shifted back by the phone's guess of the light (beige walls fooled it: the same 1 pm sun read 4,760 to 5,230 K).
    /// The joined 0.5x/1x camera cannot be locked, so the single lens is used: the 1x lens, or the 0.5x lens below 1x.
    /// Changing between them sets the camera up again (a short blink), as turning a film camera's lens turret does.
    private var physical = false, physUltra = false, lensSwitching = false
    private func wantsLock() -> Bool {
        guard !facingFront, wbMode == 0, filmLight() == 1, let id = renderer?.film.id else { return false }
        return FilmRenderer.slides16.contains(Films.pairB[id] ?? id)
    }
    private func relens() {
        guard !lensSwitching, !recorder.isRecording else { return }
        lensSwitching = true
        videoQueue.async {
            self.configure()
            if !self.session.isRunning { self.session.startRunning() }
            self.lensSwitching = false
        }
    }
    /// (11 Dec, Pulkit picked "B") a real-film (B) stock sees the light as that film would: the camera is held to the light
    /// the film is made for (daylight film 5500 K; lamp film 3200 K, or 5500 K with the 85 filter on) instead of the phone
    /// correcting every light to white. Only while the light choice is on Auto; a chosen light still wins.
    private var filmMode = 0
    /// (11 Dec 19:10, Pulkit: "not fixed" — fall back) films no longer hold the camera to their own light: Auto is the phone's
    /// own again. filmMode stays 0; only a light you choose holds the camera.
    static let filmHold = true        // (11 Dec 19:40, Pulkit: "build this fix in today's colour") back on
    private var mode: Int { wbMode != 0 ? wbMode : filmMode }
    /// (12 Dec, Pulkit: "yes" to "True film colour", the Super 16 Vision3 50D/250D frames: "how did they get this beautiful
    /// green tint") every film is now held to the light it is made for, not only the real-film (B) versions: the real films
    /// on 16mm and 35mm, and the app's own looks by the negative they are printed from (chai: Ektar, daylight). A camcorder
    /// balances itself, as the phone does, so MiniDV and VHS stay on auto. Off in Settings > True film colour.
    private func filmLight() -> Int {
        guard let r = renderer, UserDefaults.standard.object(forKey: "trueFilmColour") as? Bool ?? true else { return 0 }
        let cam = UserDefaults.standard.string(forKey: "cam") ?? ""
        if cam == "minidv" || cam == "vhs" { return 0 }
        let id = r.film.id
        let base = Films.pairB[id] ?? Lab.negative[id] ?? id
        return FilmRenderer.tungsten.contains(base) && r.look.lab.no85 ? 3 : 1
    }
    /// (11 Dec) the light chosen, done by the app: the camera balanced the picture for the light it found (its auto
    /// gains); the gains it would use for the chosen light, over the ones it used, put back the colour that light gives
    /// (a lamp room on "Sun" turns orange, as on daylight film). Read every twelfth camera picture and eased.
    /// (15 Dec 06:51, Pulkit's dawn-sky clip: "colors smearing from warm to cool", a steady swing every 0.75 s) on a film
    /// that holds its own light, the phone's auto colour keeps running and each picture is shifted back by it. That shift was
    /// worked out every 12th picture only; in between, the phone's colour drifted with the dawn light and the picture drifted
    /// with it, then snapped back at the next check. Now the shift follows the phone's colour on every picture. The slow
    /// things (which light the film holds, the 3-second rule for a real change of light) keep their own pace below.
    private var wbWant: AVCaptureDevice.WhiteBalanceGains? = nil
    private func wbEveryPicture() {
        guard wbSoft, !Self.labColourOn, developWas == nil, let dev = device, let want = wbWant else { return }
        let top = dev.maxWhiteBalanceGain
        var now = dev.deviceWhiteBalanceGains
        guard top >= 1, now.redGain.isFinite, now.greenGain > 0, now.blueGain.isFinite else { return }
        now.redGain = min(max(1, now.redGain), top); now.greenGain = min(max(1, now.greenGain), top); now.blueGain = min(max(1, now.blueGain), top)
        var m = SIMD3<Float>((want.redGain / want.greenGain) / (now.redGain / now.greenGain), 1, (want.blueGain / want.greenGain) / (now.blueGain / now.greenGain))
        m = m.clamped(lowerBound: SIMD3<Float>(repeating: 0.25), upperBound: SIMD3<Float>(repeating: 4))
        renderer?.wbMul = m
        Self.lastGains = String(format: "gains %.3f/%.3f/%.3f mode %ld", now.redGain, now.greenGain, now.blueGain, dev.whiteBalanceMode.rawValue)
    }
    static var lastGains = ""
    static var lastPhotoTiming = "-"     // (16 Dec) the last photo's time, shown in the speed line
    private func wbFollow() {
        wbN += 1; if wbN % 12 != 1 { wbEveryPicture(); return }
        // (13 Dec 00:00, Pulkit: "the editor turns every image warm as soon as I load it") a photo brought in to develop was
        // given the light of the room the phone was in (a bulb-lit room at night: red x1.15, blue x0.70), and the lab and
        // night lift on saving. That photo was taken somewhere else and is already balanced: it gets none of them.
        if developWas != nil { renderer?.wbMul = SIMD3<Float>(1, 1, 1); renderer?.labOK = false; return }
        if ((renderer?.step ?? 0) > 0) != stepWas { let f = fps; DispatchQueue.main.async { self.setFPS(f) } }   // step printing turned on or off: the camera's rate follows
        let fm = Self.filmHold ? filmLight() : 0
        if fm != filmMode { filmMode = fm; FilmRenderer.filmLightOn = mode != 0; applyWhiteBalance(); print("Reel8 film light: \(renderer?.film.id ?? "-") held to \(fm == 0 ? "auto" : fm == 3 ? "3200 K" : "5500 K")") }
        if wantsLock() != physical { relens(); return }     // (13 Dec) changed to or from a slide film: the camera is set up again
        guard wbSoft, let dev = device else { return }
        wbLockStep(dev)
        let top = dev.maxWhiteBalanceGain
        var now = dev.deviceWhiteBalanceGains
        guard top >= 1, now.redGain.isFinite, now.greenGain > 0, now.blueGain.isFinite else { return }
        now.redGain = min(max(1, now.redGain), top); now.greenGain = min(max(1, now.greenGain), top); now.blueGain = min(max(1, now.blueGain), top)
        FilmRenderer.sceneK = Double(dev.temperatureAndTintValues(for: now).temperature)   // (13 Dec) for the lab's daylight aim
        let kelvin: Float = mode == 1 ? 5500 : mode == 2 ? 6500 : 3200
        var want = dev.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: kelvin, tint: 0))
        guard want.redGain.isFinite, want.greenGain > 0, want.blueGain.isFinite else { return }
        want.redGain = min(max(1, want.redGain), top); want.greenGain = min(max(1, want.greenGain), top); want.blueGain = min(max(1, want.blueGain), top)
        wbWant = want                                       // (15 Dec) for the shift on every picture in between
        var m = SIMD3<Float>((want.redGain / want.greenGain) / (now.redGain / now.greenGain), 1, (want.blueGain / want.greenGain) / (now.blueGain / now.greenGain))
        m = m.clamped(lowerBound: SIMD3<Float>(repeating: 0.25), upperBound: SIMD3<Float>(repeating: 4))
        // (12 Dec, Pulkit: "yes" to the lab-scan version) a light you choose gives its full colour; a film holding its own
        // light keeps only part of it, as a lab scanner takes most of the cast out: a white wall by a window stays near
        // white, a lamp room stays warm, a tube stays a little green.
        // (12 Dec 19:33, Pulkit: pointing at the lamp turned the room from yellow to white, "is this how real cameras
        // work?") No: film does not follow the scene. The light shift above is kept whole, so the picture is the film
        // held to its light whatever the phone's own auto colour does. For the rebuilt real films a lab's balance then
        // takes out most of the room's cast, set from the light the camera measured but held steady: it only moves when
        // the light really changes (more than about 35 mired, for 3 seconds) and then eases over 4 seconds, as a lab sets
        // one balance per scene. Warm/cool kept 15%, tube green kept 50%; dark night frames keep all their warmth.
        let mRaw = m
        let sceneM = 1e6 / Double(max(1500, dev.temperatureAndTintValues(for: now).temperature))
        if heldM == 0 { heldM = sceneM }
        // wbFollow runs about 1.5 times a second. Once the light has clearly changed (35 mired, 3 seconds) the balance
        // follows it all the way (to within 5 mired), not just to the edge of the 35: that left a room under-corrected.
        if abs(sceneM - heldM) > 35 { heldAway += 1 } else if abs(sceneM - heldM) < 5 { heldAway = 0 }
        if heldAway > 4 { heldM += (sceneM - heldM) * 0.3 }
        // (12 Dec 20:50, Pulkit: "No lab correction") the live lab balance made a colour wash slide over the picture as the
        // light changed. Off: the film's own colour only. Kept here, switched off, in case it is wanted on the saved photo later.
        renderer?.labOK = wbMode == 0 && FilmRenderer.labScanned.contains(renderer?.film.id ?? "")   // (12 Dec) the lab, once per photo or clip (FilmRenderer.labGains)
        if Self.labColourOn, wbMode == 0, FilmRenderer.labScanned.contains(renderer?.film.id ?? "") {
            let heldK = Float(1e6 / heldM)
            var hg = dev.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: heldK, tint: 0))
            hg.redGain = min(max(1, hg.redGain), top); hg.greenGain = min(max(1, hg.greenGain), top); hg.blueGain = min(max(1, hg.blueGain), top)
            // the cast the film shows in this light (held), and what the lab takes out of it
            let cx = logf((want.redGain / want.greenGain) / (hg.redGain / hg.greenGain)), cz = logf((want.blueGain / want.greenGain) / (hg.blueGain / hg.greenGain))
            let pw = cx * 0.507 - cz * 0.862, pt = cx * 0.862 + cz * 0.507
            var dn = (FilmRenderer.frameMean - 0.006) / 0.006;   // (12 Dec: his bulb-lit room reads 0.02 to 0.09; dark streets below 0.01)
            dn = min(1, max(0, dn)); let night = Float(dn * dn * (3 - 2 * dn))
            // (12 Dec 19:35, his room still read 0.82 orange) the phone's video camera keeps more of a bulb's warmth than its
            // gains say (its photo app shows the same wall at 0.30), so the lab also takes out half of how far the light is
            // warmer than daylight, along the light's line (measured on his rooms: about red x0.74, blue x1.66 at 3000 K)
            // (12 Dec 19:45, his first comparison pair: camera picture cast 0.46, film 0.62; my copy of the film needs this
            // at 1.0 to land at 0.30, his iPhone photo of the room and the middle of real Portra indoors, 0.28)
            // (12 Dec 19:46, his second pair, a selfie in the same room: the front camera read the bulbs as 2,700 K and left
            // the wall at 0.14; the back camera read them as 3,500 K and left it at 0.45. The front camera's own balance
            // already takes the warmth out, the back one keeps it, so the extra is the back camera's only.)
            // (12 Dec 20:41, his store at 3,000 K went deep blue, while his kitchen and living room needed a lot taken out) the
            // light alone cannot say how much to take out: the phone's camera sometimes leaves a bulb's warmth in its picture
            // and sometimes takes it out itself. So, as a lab scanner does, it is read from the picture (FilmRenderer.camWarm).
            // Fitted on nine of his comparison pairs (kitchen, living room, selfie, store, fish stall x2, traffic, flyover,
            // garage) so each lands near real Portra (orange 0.28): total warmth given = 0.3 - 1.15 x the camera picture's.
            let cw = FilmRenderer.camWarm.isNaN ? 0.3 : FilmRenderer.camWarm
            let aim = Float(min(0.4, max(-1.2, 0.3 - 1.15 * cw)))
            let tx = -(0.5 * pt * 0.862) * night, tz = -(0.5 * pt * 0.507) * night
            m = SIMD3<Float>(m.x * expf(tx), 1, m.z * expf(tz))
            let nu = logf(m.x) * 0.507 - logf(m.z) * 0.862
            let d = (aim - nu) * night
            m.x *= expf(d * 0.507); m.z *= expf(-d * 0.862)
        }
        let was = renderer?.wbMul ?? SIMD3<Float>(1, 1, 1)
        renderer?.wbMul = Self.labColourOn ? was + (m - was) * 0.5 : m      // (15 Dec) followed on every picture now: no easing needed (it lagged)
        Self.lastWB = String(format: "wb soft: x %.2f %.2f %.2f", m.x, m.y, m.z)
        wbLogN += 1
        if wbLogN % 4 == 1 {     // (12 Dec, diagnosis: Portra on Auto still deep orange indoors) what the light step is doing
            let w = renderer?.wbMul ?? SIMD3<Float>(1, 1, 1)
            Self.lastDiag = String(format: "camera light %.0f K · film shift %.2f/%.2f · after lab %.2f/%.2f · held %.0f K",
                                   Double(dev.temperatureAndTintValues(for: now).temperature), mRaw.x, mRaw.z, m.x, m.z, 1e6 / max(heldM, 1))
            print(String(format: "Reel8 WBDIAG film=%@ wbMode=%ld filmMode=%ld soft=%ld sceneK=%.0f raw=%.2f/%.2f kept=%.2f/%.2f mul=%.2f/%.2f/%.2f",
                         renderer?.film.id ?? "-", wbMode, filmMode, wbSoft ? 1 : 0,
                         Double(dev.temperatureAndTintValues(for: now).temperature), mRaw.x, mRaw.z, m.x, m.z, w.x, w.y, w.z) + String(format: " | held %.0f K, frame %.3f", 1e6 / max(heldM, 1), FilmRenderer.frameMean) + " | lock " + wbLockNote)
        }
    }
    /// (16 Dec) see wbLocked: lock the phone's colour once settled, let it go only for a real change of light
    private var wbLockNote = "-"
    private func wbLockStep(_ dev: AVCaptureDevice) {
        guard dev.isWhiteBalanceModeSupported(.locked), dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) else {
            wbLockNote = "cannot lock (\(dev.deviceType.rawValue.replacingOccurrences(of: "AVCaptureDeviceType", with: "")))"; return }
        defer { wbLockNote = (wbLocked ? "held" : "free") + String(format: " warmth %.2f/%.2f, mode %ld", FilmRenderer.camWarm, wbLockWarm, dev.whiteBalanceMode.rawValue) }
        if FilmRenderer.yesterdayColour {        // (16 Dec) the comparison test: yesterday's way, the phone's auto colour running
            if wbLocked, (try? dev.lockForConfiguration()) != nil {
                dev.whiteBalanceMode = .continuousAutoWhiteBalance; dev.unlockForConfiguration(); wbLocked = false; wbFreeAt = Date()
            }
            return
        }
        let warm = FilmRenderer.camWarm
        if !wbLocked {
            // (16 Dec, his log: "lock free, warmth nan": in a scene with too little grey the warmth is never read, and the lock
            // waited for it for ever, leaving the phone's colour running) the lock no longer waits for the warmth reading
            guard Date().timeIntervalSince(wbFreeAt) > 1.5, (try? dev.lockForConfiguration()) != nil else { return }
            dev.whiteBalanceMode = .locked; dev.unlockForConfiguration()
            wbLocked = true; wbLockWarm = warm; wbAwayN = 0
            FilmRenderer.sceneBalanceAsked = true     // (16 Dec) a new light: the lab balances the scene again
            print(String(format: "Reel8 WB held: locked at warmth %.2f", warm))
            return
        }
        if wbLockWarm.isNaN { wbLockWarm = warm }        // the light it was locked in, once it can be read
        if warm.isNaN || wbLockWarm.isNaN || recorder.isRecording { wbAwayN = 0; return }
        wbAwayN = abs(warm - wbLockWarm) > 0.15 ? wbAwayN + 1 : 0
        if wbAwayN > 4, (try? dev.lockForConfiguration()) != nil {
            dev.whiteBalanceMode = .continuousAutoWhiteBalance; dev.unlockForConfiguration()
            wbLocked = false; wbAwayN = 0; wbFreeAt = Date()
            print(String(format: "Reel8 WB held: light changed (warmth %.2f to %.2f), letting the phone settle", wbLockWarm, warm))
        }
    }
    static let labColourOn = false
    static var lastWB = ""
    static var lastDiag = ""      // (12 Dec) the light step's last reading, for the development pairs (DevPair)
    private func applyWhiteBalance() {
        guard let dev = device, (try? dev.lockForConfiguration()) != nil else { return }
        defer { dev.unlockForConfiguration() }
        // (11 Dec, Pulkit: "is wb working?" - measured: Auto, Sun and Lamp gave the very same camera colour) the joined
        // 0.5x/1x camera cannot be locked to a light, so the choice did nothing. Where it cannot, the camera stays on auto
        // and the app shifts the colour itself (wbFollow below), as a film loaded for that light would.
        FilmRenderer.filmLightOn = mode != 0
        wbSoft = mode != 0 && !(physical && wantsLock()) && (wbMode == 0 || !dev.isLockingWhiteBalanceWithCustomDeviceGainsSupported)   // a film's own light is always done softly, so only part of its cast is kept
        if mode == 0 || wbSoft {
            // (16 Dec, Pulkit: "for 500T the screen goes from blue to normal, this wasn't happening yesterday") changing the film
            // let go of the camera's colour lock, so the phone's colour and its light reading moved for a second or two and the
            // lab's correction faded out and back in: blue, then normal. Changing film does not change the light, so a held
            // lock stays held; it is let go only when the light itself changes (wbLockStep).
            if wbLocked && wbSoft && !FilmRenderer.yesterdayColour { return }   // (wbSoft: the lock step keeps watching the light)
            if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { dev.whiteBalanceMode = .continuousAutoWhiteBalance }
            wbLocked = false; wbAwayN = 0; wbFreeAt = Date()      // (16 Dec) locked again by wbLockStep once settled
            if mode == 0 { renderer?.wbMul = SIMD3<Float>(1, 1, 1) }
            return
        }
        renderer?.wbMul = SIMD3<Float>(1, 1, 1)
        let kelvin: Float = mode == 1 ? 5500 : mode == 2 ? 6500 : 3200
        var g = dev.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: kelvin, tint: 0))
        let top = dev.maxWhiteBalanceGain
        g.redGain = min(max(1, g.redGain), top); g.greenGain = min(max(1, g.greenGain), top); g.blueGain = min(max(1, g.blueGain), top)
        dev.setWhiteBalanceModeLocked(with: g, completionHandler: nil)
        wbLocked = false     // held to a chosen light, not the scene's: a later return to auto must let go and settle afresh
        if physical {
            renderer?.labOK = false      // a slide: no lab balance
            Self.lastDiag = String(format: "camera locked to %.0f K on the %@ lens · gains %.2f/%.2f/%.2f", kelvin, physUltra ? "0.5x" : "1x", g.redGain, g.greenGain, g.blueGain)
            print("Reel8 WBLOCK \(Self.lastDiag)")
        }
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
        if smoothing { smoothView(false) }       // (12 Dec) a clip always runs at the film's speed
        guard let r = renderer else { done(false); return }
        recorder.start(width: r.fullSize.0, height: r.fullSize.1, fps: fps, done: done)     // full size: the screen may be drawn smaller
    }

    func stopRecording(_ done: @escaping (URL?) -> Void) { recorder.stop(done) }
    /// (12 Dec) the hidden warm-up clip was taken out (it made opening choppy); 13 Dec night: the spare movie writer
    /// (Recorder.prepareSpare) does its job without filming anything. Always false now.
    private(set) var warming = false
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
        // (12 Dec 19:56, his comparison pairs: the camera picture always came out on its side) the camera already hands over
        // upright frames (videoRotationAngle 90), so this turned them a second time. Turn only a frame that is still lying down.
        // The same sideways picture fed the focus outlines, the brightness graph and "Change look" later.
        let lying = CVPixelBufferGetWidth(pb) > CVPixelBufferGetHeight(pb)
        var ci = CIImage(cvPixelBuffer: pb)
        ci = lying ? ci.oriented(facingFront ? (mirror ? .leftMirrored : .left) : .right) : (facingFront && mirror ? ci.oriented(.upMirrored) : ci)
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
            dev.focusMode = .continuousAutoFocus; Self.smoothFocus(dev)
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

    // MARK: - (13 Dec, Pulkit: "how do we give our images more texture", "yes") full-detail photos
    // A photo was a copy of the live picture: 1152 dots across, already smoothed by the phone. Now the shutter also takes
    // a real still. Where the camera offers its raw picture (the sensor's own, before the phone smooths it), that is
    // developed here with no noise smoothing and no sharpening, so pores, grit and leaves keep their texture. It is cut to
    // the picture's shape, set to the live picture's brightness (the same exposure), and the film is run on it at twice the
    // size, 2304 dots across, for that one picture. The back camera only (the front has no raw picture); on any failure the
    // photo is taken the old way.
    private let photoOut = AVCapturePhotoOutput()
    static let fullPhotoOn = true
    static let fullPhotoW = 2304
    /// (15 Dec) the second, darker picture of each photo: how many stops under, and whether it is taken
    static let bracketOn = false   // (16 Dec, Pulkit: "all") off: its darker picture measured nothing (brightest 0) and cost every photo time; back on once fixed and checked on a lamp
    static let bracketStops: Float = 6
    private var bracketWant = 0
    private var bracketPhotos: [AVCapturePhoto] = []
    private var bracketGot = 0
    /// the camera's exposure for a picture (shutter time x boost), from its own notes
    private static func exposureOf(_ p: AVCapturePhoto) -> Double? {
        guard let exif = p.metadata[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let t = exif[kCGImagePropertyExifExposureTime as String] as? Double,
              let iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue, t > 0, iso > 0 else { return nil }
        return t * iso
    }
    /// the light above the photo's white, from the darker picture brought up to the photo's brightness (its exposure
    /// over the photo's, read from both pictures' notes, and the same brightness match the photo had), a quarter of the
    /// photo's size: only what the photo could not hold (above 1) is kept
    private static let darkQueue = DispatchQueue(label: "reel8.dark", qos: .userInitiated)
    /// linear: the picture's own light, not yet less white (the photo's exposure is put on after)
    private func developDark(_ data: Data, raw: Bool, ev: Double, linear: Bool = false) -> (px: [Float16], w: Int, h: Int, top: Float)? {
        guard let ci0 = developStill(data, raw: raw, fixedEV: ev) else { return nil }
        let w = max(8, Int(ci0.extent.width / 4)), h = max(8, Int(ci0.extent.height / 4))
        var ci = ci0.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: CGFloat(w) / ci0.extent.width, kCIInputAspectRatioKey: 1.0])
        ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
        var f = [Float](repeating: 0, count: w * h * 4)
        Self.stillCI.render(ci, toBitmap: &f, rowBytes: w * 16, bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBAf, colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        do {    // (16 Dec) the darker picture read as 0 everywhere: what it really holds
            var mx: Float = 0, sum: Float = 0; for i in stride(from: 0, to: f.count, by: 4) { mx = max(mx, f[i + 1]); sum += f[i + 1] }
            print(String(format: "Reel8 bracket dark: %d bytes, %@, picture %.0f x %.0f -> %d x %d, green mean %.5f max %.4f",
                         data.count, raw ? "raw" : "processed", ci0.extent.width, ci0.extent.height, w, h, sum / Float(w * h), mx))
        }
        var out = [Float16](repeating: 0, count: w * h * 4), top: Float = 0
        // Core Image's rows run bottom to top; the film's top to bottom
        for y in 0..<h {
            let src = (h - 1 - y) * w * 4, dst = y * w * 4
            for x in 0..<w {
                for c in 0..<3 {
                    let v = f[src + x * 4 + c]
                    let o = v.isFinite ? (linear ? max(0, v) : max(0, v - 1)) : 0
                    out[dst + x * 4 + c] = Float16(o); top = max(top, v.isFinite ? v : 0)
                }
                out[dst + x * 4 + 3] = 1
            }
        }
        return (out, w, h, top)
    }
    static var lastPhotoKind = "live"
    private var photoDone: ((UIImage?, UIImage?) -> Void)?
    private var photoT0: TimeInterval = 0           // (13 Dec) when the shutter was pressed, to time the full-detail photo
    private static let stillCI = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!])
    /// takes a full-detail photo; false if it cannot (the caller takes the old one)
    func takeFullPhoto(_ done: @escaping (UIImage?, UIImage?) -> Void) -> Bool {
        holdLock.lock(); let busy = holding; holdLock.unlock()
        guard Self.fullPhotoOn, !facingFront, !busy, session.outputs.contains(photoOut), renderer != nil, developWas == nil,
              !recorder.isRecording, photoDone == nil else { return false }
        let st: AVCapturePhotoSettings
        bracketWant = 0; bracketPhotos = []; bracketGot = 0
        if let raw = photoOut.availableRawPhotoPixelFormatTypes.first(where: { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) {
            // (15 Dec, Pulkit: "go with your reco") two pictures in one press: the photo, and one far darker in which a bulb is
            // not burnt out, so its real brightness can be measured (developDark) and given to the film's halation
            if Self.bracketOn, photoOut.maxBracketedCapturePhotoCount >= 2, let dev = device {
                let now = dev.exposureTargetBias, dark = max(dev.minExposureTargetBias, now - Self.bracketStops)
                let set = [AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: now),
                           AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: dark)]
                st = AVCapturePhotoBracketSettings(rawPixelFormatType: raw, processedFormat: nil, bracketedSettings: set)
                bracketWant = 2; Self.lastPhotoKind = "raw, bracketed"
            } else {
                st = AVCapturePhotoSettings(rawPixelFormatType: raw); Self.lastPhotoKind = "raw"
            }
        } else if Self.bracketOn, photoOut.maxBracketedCapturePhotoCount >= 2, let dev = device {
            // (15 Dec, his paper lamp: the photo came as "still", no raw on this setup, so no darker twin was taken) the same
            // two pictures as the phone's finished photos. Taking them as a bracket turns off the phone's own merging of
            // pictures, so each keeps its own exposure, and the darker one still measures the bright parts
            let now = dev.exposureTargetBias, dark = max(dev.minExposureTargetBias, now - Self.bracketStops)
            let set = [AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: now),
                       AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: dark)]
            st = AVCapturePhotoBracketSettings(rawPixelFormatType: 0, processedFormat: [AVVideoCodecKey: photoOut.availablePhotoCodecTypes.contains(.jpeg) ? AVVideoCodecType.jpeg : AVVideoCodecType.hevc], bracketedSettings: set)
            st.photoQualityPrioritization = .speed
            bracketWant = 2; Self.lastPhotoKind = "still, bracketed"
        } else {
            st = AVCapturePhotoSettings(); st.photoQualityPrioritization = .speed; Self.lastPhotoKind = "still"
        }
        // (16 Dec, Pulkit: "the app feels slower"; the camera picture stopped 170-210 ms at each photo) the photo is asked for at
        // the smallest size that still covers the finished photo (2304 wide), not the sensor's largest (24 or 48 MP): the
        // finished photo is the same, the camera pauses for less and there is less to develop
        let need = Int32(Self.fullPhotoW)
        let dims = (device?.activeFormat.supportedMaxPhotoDimensions ?? []).filter { min($0.width, $0.height) >= need
            && Int($0.width) * Int($0.height) <= Int(photoOut.maxPhotoDimensions.width) * Int(photoOut.maxPhotoDimensions.height) }
        st.maxPhotoDimensions = dims.min(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) ?? photoOut.maxPhotoDimensions
        photoDone = done; photoT0 = ProcessInfo.processInfo.systemUptime
        let out = photoOut
        camQueue.async { out.capturePhoto(with: st, delegate: self) }     // (14 Dec) asking for the still can take a while: off the screen's thread
        return true
    }
    /// the old photo: the live picture through the film, and the camera's own live picture beside it
    private func oldPhoto(_ done: @escaping (UIImage?, UIImage?) -> Void) {
        Self.lastPhotoKind = "live"
        guard let r = renderer else { done(nil, nil); return }
        r.takePhoto { img in done(img, img == nil ? nil : self.original()) }
    }
    /// the still, developed: upright, cut to the picture's shape, at the live picture's brightness
    private var lastStillEV: Double = 0                 // (15 Dec) the brightness match the last photo had, for its darker twin
    private func developStill(_ data: Data, raw: Bool, fixedEV: Double? = nil) -> CIImage? {
        var img: CIImage?
        if raw, let f = CIRAWFilter(imageData: data, identifierHint: nil) {
            f.luminanceNoiseReductionAmount = 0       // the sensor's own grain stays: no smoothing
            f.colorNoiseReductionAmount = 0.2         // only the coloured speckle a raw picture always has
            f.sharpnessAmount = 0                     // no edge sharpening
            img = f.outputImage
        } else {
            img = CIImage(data: data, options: [.applyOrientationProperty: true])
        }
        guard var ci = img else { return nil }
        holdLock.lock(); let live = lastPB; holdLock.unlock()
        let liveTall = live.map { CVPixelBufferGetHeight($0) >= CVPixelBufferGetWidth($0) } ?? true
        if (ci.extent.height >= ci.extent.width) != liveTall { ci = ci.oriented(.right) }
        ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
        let e = ci.extent
        var aspect: CGFloat = 3.0 / 4.0
        if let r = renderer { aspect = CGFloat(r.fullSize.0) / CGFloat(max(r.fullSize.1, 1)) }
        var cut = e
        if e.width / e.height > aspect { cut.size.width = e.height * aspect; cut.origin.x += (e.width - cut.width) / 2 }
        else { cut.size.height = e.width / aspect; cut.origin.y += (e.height - cut.height) / 2 }
        ci = ci.cropped(to: cut).transformed(by: CGAffineTransform(translationX: -cut.minX, y: -cut.minY))
        let k = CGFloat(Self.fullPhotoW) / ci.extent.width
        ci = ci.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: k, kCIInputAspectRatioKey: 1.0])
        ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
        // the same exposure as the live picture: the still's average light brought to the live picture's (linear light)
        // (14 Dec, Pulkit: HDR photos came out about 3 stops dark, ISO 49 1/466) with HDR on, the live picture is the 10-bit HLG
        // picture, taken 2 stops under for the lamps' sake, and the film never sees it as it is: the conversion (Shaders.metal,
        // web_ingest) lifts it onto the plain picture's own curve (5 times in the middle, 20-40 in the shade). The still was
        // matched to the HLG picture's raw light, so it kept the 2 stops under and missed the lift. Its target is now the
        // live picture as the film gets it: the same conversion, read on a sparse grid (hdrLiveMean).
        if let ev = fixedEV { return abs(ev) > 0.02 ? ci.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev]) : ci }
        lastStillEV = 0
        let liveHDR = live.map { CVPixelBufferGetPixelFormatType($0) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange } ?? false
        let liveA: Double? = liveHDR ? live.flatMap { Self.hdrLiveMean($0) } : uprightCI().flatMap { linMean($0) }
        if let a = liveA, let b = linMean(ci), b > 1e-5 {
            let ev = max(-4, min(4, log2(a / b)))
            print(String(format: "Reel8 still exposure: live %.4f, still %.4f, %+.2f stops%@", a, b, ev, liveHDR ? " (HDR)" : ""))
            lastStillEV = ev
            if abs(ev) > 0.02 { ci = ci.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev]) }
        }
        return ci
    }
    /// (14 Dec) the HDR (HLG) live picture's average brightness as the film gets it: web_ingest's conversion (HLG back to
    /// light, the 0.234 scale, BT.2020 to 709, each colour on the plain picture's measured curve, the matching gain), on a
    /// grid of every 16th dot
    static func hdrLiveMean(_ pb: CVPixelBuffer) -> Double? {
        guard CVPixelBufferLockBaseAddress(pb, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let yb = CVPixelBufferGetBaseAddressOfPlane(pb, 0), let cb = CVPixelBufferGetBaseAddressOfPlane(pb, 1) else { return nil }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let ybpr = CVPixelBufferGetBytesPerRowOfPlane(pb, 0), cbpr = CVPixelBufferGetBytesPerRowOfPlane(pb, 1)
        func hlg(_ e: Double) -> Double { let a = 0.17883277, b = 0.28466892, c = 0.55991073
            return e <= 0.5 ? (e < 0 ? -1 : 1) * e * e / 3 : (exp((e - c) / a) + b) / 12 }
        let xs: [Double] = [3.1e-4, 2.1e-3, 0.0134, 0.0318, 0.0556, 0.1096, 0.384, 1.0, 4.27]
        let ysP: [Double] = [0.0116, 0.0395, 0.1095, 0.1746, 0.2705, 0.3613, 0.497, 0.971, 4.15]
        func toPlain(_ x0: Double) -> Double { let x = max(x0, 1e-7)
            if x <= xs[0] { return ysP[0] * x / xs[0] }
            for i in 0..<8 where x <= xs[i + 1] { let t = log(x / xs[i]) / log(xs[i + 1] / xs[i]); return ysP[i] * pow(ysP[i + 1] / ysP[i], t) }
            return ysP[8] * x / xs[8] }
        let gain = Double(FilmRenderer.lastHdrGain)
        var sum = 0.0, n = 0
        for y in stride(from: 8, to: h, by: 16) {
            let yr = yb.advanced(by: y * ybpr).assumingMemoryBound(to: UInt16.self)
            let cr = cb.advanced(by: (y / 2) * cbpr).assumingMemoryBound(to: UInt16.self)
            for x in stride(from: 8, to: w, by: 16) {
                let yy = (Double(yr[x] >> 6) - 64) / 876
                let u = (Double(cr[(x / 2) * 2] >> 6) - 512) / 896, v = (Double(cr[(x / 2) * 2 + 1] >> 6) - 512) / 896
                let k = Self.hdrScale, r0 = hlg(min(yy + 1.4746 * v, 1)) / k, g0 = hlg(min(yy - 0.16455 * u - 0.57135 * v, 1)) / k, b0 = hlg(min(yy + 1.8814 * u, 1)) / k
                let r = max(0, 1.6605 * r0 - 0.5876 * g0 - 0.0728 * b0), g = max(0, -0.1246 * r0 + 1.1329 * g0 - 0.0083 * b0), b = max(0, -0.0182 * r0 - 0.1006 * g0 + 1.1187 * b0)
                let Y = 0.2126 * toPlain(r) + 0.7152 * toPlain(g) + 0.0722 * toPlain(b)
                sum += min(Y * gain + 0.0025, 4.3); n += 1
            }
        }
        return n > 0 ? sum / Double(n) : nil
    }
    private func linMean(_ ci: CIImage) -> Double? {
        let avg = ci.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        var px = [Float](repeating: 0, count: 4)
        Self.stillCI.render(avg, toBitmap: &px, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf, colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        let y = Double(px[0]) * 0.2126 + Double(px[1]) * 0.7152 + Double(px[2]) * 0.0722
        return y.isFinite ? y : nil
    }
    /// the film run on the still, at its full size, for one picture; then back to the live picture at its own size
    private func filmStill(_ ci: CIImage, over: (px: [Float16], w: Int, h: Int, top: Float)? = nil, _ done: @escaping (UIImage?, UIImage?) -> Void) {
        guard let r = renderer else { done(nil, nil); return }
        let w = Self.fullPhotoW, h = max(2, Int((ci.extent.height / 2).rounded()) * 2)
        var out: CVPixelBuffer?
        let attrs: [CFString: Any] = [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attrs as CFDictionary, &out)
        guard let pb = out, let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = Self.stillCI.createCGImage(ci, from: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBA8, colorSpace: srgb) else { oldPhoto(done); return }
        // written as PhotoImport writes a photo for the film: BT.709 colour, the screen's (sRGB) brightness curve
        CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
        CIContext().render(CIImage(cgImage: cg), to: pb)
        let orig = UIImage(cgImage: cg)
        let was = r.fullSize
        if let o = over { r.setStillOver(o.px, w: o.w, h: o.h) } else { r.stillOver = nil }
        r.stillIn = true
        r.setShape(width: w, height: h)
        holdLock.lock(); holding = true; held = pb; holdLock.unlock()
        func take(_ n: Int) {
            if r.fullSize == (w, h) || n > 40 {
                let full = r.fullSize == (w, h)
                r.takePhoto { img in
                    self.holdPicture(false)
                    r.stillIn = false; r.stillOver = nil
                    r.setShape(width: was.0, height: was.1)
                    if !full { Self.lastPhotoKind += " (not full size)" }
                    done(img, orig)
                }
            } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { take(n + 1) } }
        }
        DispatchQueue.main.async { take(0) }
    }
    func beginDevelop(_ image: UIImage) -> CGFloat? {
        guard let r = renderer, !recorder.isRecording, let pb = PhotoImport.pixelBuffer(from: image) else { return nil }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        let size = PhotoImport.frameSize(width: w, height: h)
        if developWas == nil { developWas = (r.mirror, r.step, r.fxStyle) }
        r.mirror = false; r.step = 0; r.fxStyle = 0      // (6 Dec, audit) no Split or Echo on a photo being developed
        r.wbMul = SIMD3<Float>(1, 1, 1); r.labOK = false   // (13 Dec) not the room's light: see wbFollow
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
            if FilmRenderer.motionBlur, let d = device {                   // (11 Dec) for the film shutter's smear
                mbN += 1; if mbN % 6 == 1 { FilmRenderer.camShutter = d.exposureDuration.seconds }
            }
            let lift: Float = FilmRenderer.headroomOn ? FilmRenderer.headroomStops : 0
            if lift > 0, let g = gain { gain = g * Double(exp2(lift)) }      // the light the scene has is as before; only the camera took less of it
            renderer?.process(pb, time: CMSampleBufferGetPresentationTimeStamp(sb), hlg: hlg, gain: gain, lift: lift)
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

/// (12 Dec 19:37, Pulkit: "a build for the development of this app where I click something, it exports the print and a
/// normal iPhone photo ... with all the information, the stock, the camera") While on, every photo also saves one
/// picture to Photos: the film shot on the left, the camera's own picture before any film on the right (the very
/// picture the film was made from, same moment), and a strip under them with every setting. Off for release.
enum DevPair {
    static var on: Bool { UserDefaults.standard.object(forKey: "devPairs") as? Bool ?? true }

    static func info(film: Film, cam: CameraModel, renderer: FilmRenderer?) -> String {
        let ud = UserDefaults.standard
        let r = cam.readout
        let wb = ["Auto", "Sun", "Cloud", "Lamp"][min(max(ud.integer(forKey: "whiteBalance"), 0), 3)]
        let tf = (ud.object(forKey: "trueFilmColour") as? Bool ?? true) ? "on" : "off"
        let w = renderer?.wbMul ?? SIMD3<Float>(1, 1, 1)
        let df = DateFormatter(); df.dateFormat = "d MMM HH:mm:ss"
        var s = "\(Films.realName[film.id] ?? film.name) [\(film.id)] · \(ud.string(forKey: "cam") ?? "-") · light \(wb) · true film colour \(tf)"
        let pi = FilmRenderer.lastPrint
        s += " · print \(pi >= 0 && pi < Lab.prints.count ? Lab.prints[pi].short : "?")"
        s += "\nISO \(r?.iso ?? 0) · 1/\(r.map { $0.shutter > 0 ? Int((1 / $0.shutter).rounded()) : 0 } ?? 0) s · light \(r?.kelvin ?? 0) K"
        let lb = FilmRenderer.lastLab
        s += String(format: " · colour x %.2f %.2f %.2f · frame %.3f · cam warm %.2f · lab %.2f/%.2f %+.1f stop", w.x, w.y, w.z, FilmRenderer.frameMean, FilmRenderer.camWarm, lb.x, lb.z, FilmRenderer.lastLabEv)
        s += "\n" + CameraModel.lastDiag + " · photo \(CameraModel.lastPhotoKind) · " + df.string(from: Date())
        return s
    }

    /// film | camera, same height, with the strip under them
    static func compose(film: UIImage, original orig0: UIImage, info: String) -> UIImage? {
        // (12 Dec, his first pair: the camera picture came out on its side) turned upright to match the film shot
        var original = orig0
        // (19:50, still on its side: the camera picture is made from a CIImage, so it has no cgImage; make one)
        let cg0 = orig0.cgImage ?? orig0.ciImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
        if (film.size.height > film.size.width) != (orig0.size.height > orig0.size.width), let cg = cg0 {
            original = UIImage(cgImage: cg, scale: 1, orientation: .left).upright()
        }
        let h = min(film.size.height, 1600)
        let fw = film.size.width * h / film.size.height, ow = original.size.width * h / original.size.height
        let strip: CGFloat = 150, gap: CGFloat = 12
        let size = CGSize(width: fw + gap + ow, height: h + strip)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            UIColor.black.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            film.draw(in: CGRect(x: 0, y: 0, width: fw, height: h))
            original.draw(in: CGRect(x: fw + gap, y: 0, width: ow, height: h))
            let p = NSMutableParagraphStyle(); p.lineSpacing = 4
            (info as NSString).draw(in: CGRect(x: 20, y: h + 14, width: size.width - 40, height: strip - 20),
                                    withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 26, weight: .regular),
                                                     .foregroundColor: UIColor.white, .paragraphStyle: p])
        }
    }
}

extension UIImage {
    /// drawn once the right way up, so its size and pixels agree
    func upright() -> UIImage {
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }
}


// (13 Dec) the full-detail still (see takeFullPhoto)
extension CameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard photoDone != nil else { return }
        // (15 Dec) a bracketed press: wait for both pictures, then the brighter is the photo and the darker measures the light
        var darkTwin: AVCapturePhoto? = nil
        var main = photo
        let bracketed = bracketWant > 1
        if bracketed {
            if error == nil { bracketPhotos.append(photo) }
            bracketGot += 1
            if bracketGot < bracketWant { return }
            let got = bracketPhotos; bracketWant = 0; bracketGot = 0; bracketPhotos = []
            let byLight = got.sorted { (Self.exposureOf($0) ?? 0) > (Self.exposureOf($1) ?? 0) }
            guard let m = byLight.first else { photoBroke(); return }
            main = m
            if byLight.count > 1 { darkTwin = byLight.last }
        }
        handlePhoto(main, dark: darkTwin, error: bracketed ? nil : error)   // a bracket's pictures were kept only if they came out
    }
    private func photoBroke() {
        guard let first = photoDone else { return }
        photoDone = nil
        print("Reel8 still photo failed (bracket gave nothing); the live picture is used")
        Self.stillQueue.async { [self] in oldPhoto(first) }
    }
    private func handlePhoto(_ photo: AVCapturePhoto, dark: AVCapturePhoto?, error: Error?) {
        guard let first = photoDone else { return }
        photoDone = nil
        let t0 = photoT0, tGot = ProcessInfo.processInfo.systemUptime
        let done: (UIImage?, UIImage?) -> Void = { a, b in
            let line = String(format: "Reel8 photo timing: still arrived after %.2f s, photo ready after %.2f s (%@)",
                              tGot - t0, ProcessInfo.processInfo.systemUptime - t0, CameraModel.lastPhotoKind)
            print(line); CameraModel.lastPhotoTiming = String(format: "%.2f s", ProcessInfo.processInfo.systemUptime - t0)
            // (16 Dec) said again 3 and 6 seconds later, so it can be read in Xcode under the shutter summary
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { print(line) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { print(line) }
            first(a, b)
        }
        // (14 Dec, Pulkit: "clicking the photo lags the screen"; the press watch: screen froze 320 ms with the saving already
        // moved off) developing the full-detail still (raw decode, cut, brightness match) is done on its own line, never on
        // the screen's, whichever thread the camera calls back on
        let raw = photo.isRawPhoto
        // (16 Dec, Pulkit: "the app feels slower"; a photo took 1.5 s, 0.5 s before the second, darker picture) the darker
        // picture is now developed at the same time as the photo, on its own line, and only scaled to the photo's exposure after
        final class DarkBox: @unchecked Sendable { var v: (px: [Float16], w: Int, h: Int, top: Float)? = nil }
        let darkGroup = DispatchGroup(), darkLin = DarkBox()
        if let d = dark, let dd = d.fileDataRepresentation() {
            darkGroup.enter()
            Self.darkQueue.async { [self] in darkLin.v = developDark(dd, raw: d.isRawPhoto, ev: 0, linear: true); darkGroup.leave() }
        }
        Self.stillQueue.async { [self] in
            guard error == nil, let data = photo.fileDataRepresentation(), let ci = developStill(data, raw: raw) else {
                print("Reel8 still photo failed: \(String(describing: error)); the live picture is used")
                oldPhoto(done); return
            }
            var over: (px: [Float16], w: Int, h: Int, top: Float)? = nil
            darkGroup.wait()
            if let d = dark, let lin = darkLin.v, let eM = Self.exposureOf(photo), let eD = Self.exposureOf(d), eD > 0 {
                let k = Float(pow(2, lastStillEV + log2(eM / eD)))
                var px = lin.px; var top: Float = 0
                for i in stride(from: 0, to: px.count, by: 4) { for c in 0..<3 { let v = Float(px[i + c]) * k; top = max(top, v); px[i + c] = Float16(max(0, v - 1)) } }
                over = (px, lin.w, lin.h, top)
                print(String(format: "Reel8 bracket: darker picture %.1f stops under; brightest spot %.0f times the photo's white", log2(eM / eD), top))
            }
            filmStill(ci, over: over, done)
        }
    }
}

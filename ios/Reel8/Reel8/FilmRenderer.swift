import Foundation
import Metal
import MetalKit
import CoreVideo
import AVFoundation
import UIKit
import QuartzCore

/// The film, drawn exactly as the web app draws it (app.js: step, camFrame, beginFrame, expose, develop, aeStep, weaveStep,
/// rollFilmFlare, rollDamage). The shaders are the web's own (WebGPU.swift); this file is the web's frame code in Swift,
/// in the same order with the same numbers. Where the web reads a setting (S.x), the same setting is read here from Look.
final class FilmRenderer {
    // the picture on the screen: what the web's canvas is on his phone (384 points wide, 3 pixels a point); its height follows the shape
    private(set) var W = 1152, H = 1536
    private var wantShape: (Int, Int)?
    /// 1:1, 4:3 or 16:9 (upright). Takes effect from the next frame.
    /// any size, for a photo brought in from the library (its own shape, not one of the camera's three)
    /// the full viewfinder's height over its width, set by the camera screen: the shape a "Free" clip takes
    static var freeRatio: CGFloat = 1.6
    func setShape(width: Int, height: Int) {
        // (14 Dec 22:38, the app froze: Metal stopped on "Texture Descriptor Validation: height of zero") a size of zero is
        // never asked for: the picture keeps the size it has
        guard width > 0, height > 0 else { print("Reel8: setShape ignored \(width)x\(height)"); return }
        lock.lock(); wantShape = (width, height); lock.unlock()
    }
    func setShape(_ shape: String) {
        // (12 Dec 13:55, Pulkit: "free form shooting what we have now") Free: the clip takes the viewfinder's own shape
        let free = Int((1152 * Self.freeRatio / 16).rounded()) * 16
        let h = shape == "Free" ? free : shape == "1:1" ? 1152 : shape == "16:9" ? 2048 : shape == "1.66" ? 1912 : 1536      // (11 Dec) 1.66: Super 16
        lock.lock(); wantShape = (1152, h); lock.unlock()
    }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private var cache: CVMetalTextureCache?
    private var cacheKind = "", cacheUses = 0         // (8 Dec) what the cache last held, and how many pictures since it was emptied
    private let gpu: WebGPU
    private let ingestPSO: MTLRenderPipelineState
    private let presentPSO: MTLRenderPipelineState
    private var screen: MTLTexture
    // (6 Dec, lag hunt) The screen alone is drawn smaller: 3/4 across and down, a little over half the dots, in the last
    // and most costly pass. The film frame is 520 dots on its short side, so this costs no detail on the screen; the
    // grain is sized by the picture's width, so it looks the same. Clips and photos are always made at full size.
    static let previewScale: Float = 0.75
    private var fullScreen: MTLTexture
    private var smallScreen: MTLTexture?
    private var fullW = 1152, fullH = 1536
    /// the size clips and photos are made at, whatever size the screen is drawn at
    var fullSize: (Int, Int) { (fullW, fullH) }
    private func useSize(small: Bool) {
        if !small {
            if screen !== fullScreen { screen = fullScreen; W = fullW; H = fullH; gpu.screen = screen }
            return
        }
        let w = max(2, Int((Float(fullW) * Self.previewScale / 2).rounded()) * 2), h = max(2, Int((Float(fullH) * Self.previewScale / 2).rounded()) * 2)
        if smallScreen?.width != w || smallScreen?.height != h {
            let sd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            sd.usage = [.renderTarget, .shaderRead]; sd.storageMode = .private
            guard let t = device.makeTexture(descriptor: sd) else { useSize(small: false); return }
            gpu.register(t, .clamp); smallScreen = t
        }
        if let t = smallScreen, screen !== t { screen = t; W = w; H = h; gpu.screen = t }
    }
    private let aeTex: MTLTexture                     // 16 x 16, read back by the CPU (the web's AE target + readPixels)
    private var sfLut: [String: MTLTexture] = [:]
    private var texLoader: MTKTextureLoader?
    /// a spektrafilm table by name, loaded the first time it is wanted (the Lab's prints and the newer films: 3 Dec)
    var ref16Now: Bool { ref16On }                    // (10 Dec) read by the self-test
    /// (10 Dec, Pulkit: "let's fix it") the film kept as "50D" is the one shown as Vision3 250D, so on 16mm it reads the
    /// 250D reference table, not the 50D one
    static func r16Name(_ stock: String) -> String { let a = Films.pairB[stock] ?? stock; return a == "50D" ? "250D" : a }
    /// (11 Dec) a B film (Films.pairB) on any camera but 16mm is worked as Super 8: the same film at a 5.79 mm frame
    private var ref8On = false
    /// (11 Dec, Pulkit: "agree fix this") a real-film stock on any camera but 8mm and 16mm is worked as 35mm film (a 21.95 mm
    /// frame): the same film, grain 0.47 times as strong as on 16mm and its spread 0.47 times as wide
    private var ref35On = false
    private var hdrIn = false                         // (11 Dec) this camera picture came in as HDR packed for real film
    static var chartDay: Float = 1                    // (10 Dec) the self-test's chart: 1 daylight, 0 a dark room (the glow round lights differs)
    static var chartGlow: Float = 0                   // (10 Dec) the self-test's chart: how far over white its lights are taken (0: left at white)
    static var testNoAE = false                       // (10 Dec) the self-test's camera card: the exposure lag held off
    /// (11 Dec) the self-test draws as it does while filming: the full-size picture, camera pictures mixed for movement.
    /// Pulkit's clips came out at 13 to 15 pictures a second; the speed had only ever been read on the smaller live picture.
    static var testFull = false
    /// (11 Dec, Pulkit's clips: 13 pictures a second on 16mm instead of 24, 15 on 8mm instead of 18) a real-film stock at the
    /// full recording size took the chip to 97% busy before the movie was even being written; the last step alone (the
    /// film itself, at full size) was over half of that. While such a stock is filming, the picture is made at the size
    /// the screen already shows (three quarters) and enlarged into the clip. Set as a clip begins, never in the middle.
    static var recSmall = true
    /// (11 Dec) clips: one camera picture per film frame (blending two or three gave ghost doubles on moving bright parts)
    static var oneCamPicture = true
    /// (11 Dec, Pulkit: "movement is too crisp") the film shutter's smear on moving things (Lab: Motion blur)
    static var motionBlur = UserDefaults.standard.bool(forKey: "motionBlur")
    /// the phone's own shutter time for the newest camera picture, in seconds (set by the camera)
    static var camShutter: Double = 0
    private var mbPrevT = 0.0, mbFlip = false, mbHave = false, mgHave = false
    static var lastBlur = ""
    private var recSmallNow = false, recWas = false
    static var rawProbe = false, lastRaw = ""
    /// (11 Dec, Pulkit: "auto-match") the HDR picture's exposure match: share of it above white, and the eased gain
    private var hdrShareN = 0
    /// (11 Dec) the chosen light's colour when the camera itself cannot be locked to it (CameraModel.wbFollow)
    var wbMul = SIMD3<Float>(1, 1, 1)
    /// (11 Dec) the camera is held to a light (one chosen, or a real-film stock's own: CameraModel.filmLight); the 85 filter's
    /// daylight-on-lamp-film colour is then already in the picture and is not laid on again
    static var filmLightOn = false
    static var testNoDarkSmooth = false
    static var testNight = false
    static var lampMax: Float = 4             // (11 Dec) how much brighter than white a lamp in a dark room is taken to be: now only for its warm halation, the picture itself is not brightened (16 made the white blob)
    /// (11 Dec) lamp-balanced (tungsten) films: 3200 K. Daylight (5500 K) on them without the 85 filter, as camera colour:
    /// worked out from the two lights' colours (CIE daylight and a 3200 K lamp) in the camera's colours, green held
    static let tungsten: Set<String> = ["500T", "200T", "NEON"]
    /// (12 Dec 19:02) the real films rebuilt and checked, which get the lab-scan steps (light kept in part, night brightening).
    /// Our own films are not in it and look exactly as before.
    // (13 Dec, Velvia next) Velvia is a slide film: the slide itself is the picture, and a scan copies it as it is. No lab
    // balances its colour or brightens a dark frame, so a lamp-lit room on Velvia stays deep orange and a dark street
    // stays dark, as real slides do. Negatives (Portra, Vision3) keep the lab.
    static let labScanned: Set<String> = ["P400", "50D", "500T", "200T", "X400"]
    static let daylightOnTungsten = SIMD3<Float>(0.576, 1, 2.215)
    /// (11 Dec, Pulkit: "calm the flash in the picture") the camera picture's average light, slow, and the darkening laid on
    /// the film while the phone's own exposure catches up after a light comes into view
    private var calmSlow: Double = 0, calmNow: Float = 0, calmT: Double = 0, calmLogT: Double = 0
    static var lastCalm = ""
    private var hdrGainStops: Float = 0
    static var lastHdrMatch = ""
    static var lastHdrGain: Float = 1                 // (14 Dec) the HDR picture's matching gain now, for the full-detail still
    private var probeN = 0
    static var cpuWas = 0.0                           // (12 Dec, heat) for the cores reading
    static var lastSpeed = ""                         // (10 Dec) the newest speed reading, for the self-test
    static var lastSplit = ""                         // (14 Dec) the split film now in use ("" none), for the button check
    static var testOff = ""                           // (10 Dec) self-test: letters of things held off (v corners, d mist, b bloom, m dust, w wobble, s the 16mm light pass)
    /// (10 Dec, Pulkit: "add more most used colourful and beautiful stocks") slide films on 16mm: no negative and no print,
    /// their reference table is the film itself as scanned
    static let slides16: Set<String> = ["K64", "100D", "VELVIA", "PROVIA"]     // (11 Dec) Provia 100F added, its own 16mm table
    static var quietLog = true                        // (10 Dec) the self-test's lines are not pushed away by the light log; (12 Dec, lag) quiet by default: a line every 2 s for nobody
    private var realPush = false                     // (13 Dec) the film's own push-1 table is in use (the shader's push curve is off)
    private var ref16On = false                       // (10 Dec) 16mm is reading a reference table (web_film.msl, uLab5.w = 3)
    private func table(_ k: String) -> MTLTexture? {
        if let t = sfLut[k] { return t }
        guard let l = texLoader, let u = Bundle.main.url(forResource: "sf_" + k, withExtension: "png"),
              let t = try? l.newTexture(URL: u, options: [.SRGB: false, .generateMipmaps: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue]) else { return nil }
        gpu.register(t, .clamp); sfLut[k] = t
        return t
    }
    private let noiseTex: MTLTexture, grainTex: MTLTexture, dustTex: MTLTexture
    private var grain16Tex: MTLTexture?
    private var gateTex: MTLTexture?
    private var smudgeTex: MTLTexture?                // the web's SMUDGE_IMG: how thick the grease is from place to place

    weak var layer: CAMetalLayer?
    var recorder: Recorder?
    var mirror = false

    private let lock = NSLock()
    private var _look = Look()
    private var _film = Films.all[0]
    private var photoWanted: ((UIImage?) -> Void)?
    var look: Look { get { lock.lock(); defer { lock.unlock() }; return _look } set { lock.lock(); _look = newValue; lock.unlock() } }
    var film: Film { get { lock.lock(); defer { lock.unlock() }; return _film } set { lock.lock(); _film = newValue; lock.unlock() } }
    /// (8 Dec, the looks browser) while it draws each look on the held picture: that look's id, for its own grade; nil otherwise
    private var _previewRecipe: String?
    var previewRecipe: String? { get { lock.lock(); defer { lock.unlock() }; return _previewRecipe } set { lock.lock(); _previewRecipe = newValue; lock.unlock() } }
    /// the split comparison of two films is not drawn by the web's camera; kept so the screens still build
    var preview: (film: Film, split: Float, left: Bool)?
    /// (5 Dec) While true, nothing new is put on the screen: it keeps its last picture. The film tray uses this for the
    /// few seconds it takes to make its small pictures, so the live picture does not flash through every film.
    var quiet = false
    /// (6 Dec, Pulkit: "pressing shutter freezes the camera") a request already waiting (a look's small picture) is
    /// answered with nothing at once, never dropped: dropped, whoever waited for it waited for ever, with the picture held
    func takePhoto(_ done: @escaping (UIImage?) -> Void) {
        lock.lock(); let old = photoWanted; photoWanted = done; lock.unlock()
        if let old { DispatchQueue.main.async { old(nil) } }
    }
    /// (6 Dec) a picture for a look's frame: only when no real photo is waiting, and a real one asked for after it takes its place
    func takePeek(_ done: @escaping (UIImage?) -> Void) { lock.lock(); if photoWanted == nil { photoWanted = done }; lock.unlock() }
    /// (6 Dec, Pulkit: "camera doesn't work") a picture for the app's own use (film previews, the test sheet), that always
    /// answers: with the picture, or with nothing after a few seconds. Waiting for ever left the screen paused for good.
    func grab(timeout: Double = 3) async -> UIImage? {
        await withCheckedContinuation { c in
            let once = Once()
            takePhoto { im in if once.take() { c.resume(returning: im) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { if once.take() { c.resume(returning: nil) } }
        }
    }
    /// a clip starts: the web's film flare at the start of a roll (when "light leak" is on)
    func flashLeak() { lock.lock(); flareWanted = true; lock.unlock() }
    /// (5 Dec) which way round the film frame's picture sits: changes after each clip, so its hair is not always in one
    /// corner. It turns once a clip has ended, never as one starts, where the hair was seen to jump.
    func turnGate() { lock.lock(); gateTurn = Float(Int.random(in: 0...3)); lock.unlock() }
    private var gateTurn = Float(Int.random(in: 0...3))
    private var flareWanted = false
    /// the film gate's long scratch and shake (3 Dec, after Pulkit's 8mm overlay): where the scratch is, how long it stays
    private var scratchX: Float = 0.5, scratchLife = 0, scratchK: Float = 0
    var fps = 18                                      // the film's speed (S.fps)
    /// (4 Dec, Pulkit's idea) Step printing, as in Chungking Express: 0 off, 1 soft (12 frames a second), 2 hard (6).
    /// The film runs slow with the shutter open the whole time, so movement smears; each frame then stays on screen
    /// until the next, so it stutters.
    var step = 0
    /// (6 Dec) Easy's extra ways of shooting, laid over the finished picture: 0 none, 1 split, 2 echo
    var fxStyle = 0
    private var fxPSO: MTLRenderPipelineState?
    private var fxHold: MTLTexture?                     // echo: the trails so far; split: the moment held on the right
    private var fxOut: MTLTexture?
    private var fxHoldT = 0.0, fxLast = 0
    private var fxHold2: MTLTexture?                    // prism: the moment before the held one
    private let fxLock = NSLock()
    private var beatAt = 0.0, beatTaken = 0.0           // beat: when the microphone last heard a kick; when the frame last jumped
    private var burnAt: Double?                         // burn: when the frame stuck in the gate
    private var burnFresh = false
    /// (6 Dec) the microphone heard a beat (from the audio queue)
    func beat() { fxLock.lock(); beatAt = CACurrentMediaTime(); fxLock.unlock() }
    /// (6 Dec) burn: the frame sticks and melts, then the film runs on
    func burn() { fxLock.lock(); if burnAt == nil { burnAt = CACurrentMediaTime(); burnFresh = true }; fxLock.unlock() }
    var stillIn = false                               // (13 Dec) a full-detail still is being worked (CameraModel.filmStill)
    /// (15 Dec, Pulkit: "go with your reco") a photo's light above white, measured from a second, much darker picture taken
    /// in the same press (CameraModel bracket), in the picture's own light units: read by the halation (web_hlin.msl)
    var stillOver: MTLTexture? = nil
    func setStillOver(_ px: [Float16], w: Int, h: Int) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { stillOver = nil; return }
        px.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: w * 8) }
        stillOver = t
    }
    var scaleTo: (Int, Int)?                          // Safari scales a bigger camera mode down to this size

    private struct ScreenP { var shot: SIMD4<Float>; var fill: SIMD4<Float>; var frame: SIMD4<Float> }
    /// Where the shot sits on the screen, as parts of the screen (x, y from the top-left, width, height). Nil: the shot fills the view.
    /// (Its own lock: the frame code already holds `lock` when it draws, and NSLock cannot be taken twice.)
    var shotRect: CGRect? { get { rectLock.lock(); defer { rectLock.unlock() }; return _shotRect } set { rectLock.lock(); _shotRect = newValue; rectLock.unlock() } }
    private var _shotRect: CGRect?
    private let rectLock = NSLock()

    init?() {
        guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue(), let lib = dev.makeDefaultLibrary(),
              let g = WebGPU(device: dev, library: lib) else { return nil }
        device = dev; queue = q; gpu = g
        CVMetalTextureCacheCreate(nil, nil, dev, nil, &cache)
        func pso(_ v: String, _ f: String, _ fmt: MTLPixelFormat) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v); d.fragmentFunction = lib.makeFunction(name: f)
            d.colorAttachments[0].pixelFormat = fmt
            return try? dev.makeRenderPipelineState(descriptor: d)
        }
        guard let ip = pso("web_vs", "web_ingest", .rgba8Unorm), let pp = pso("presentVS", "presentFS", .bgra8Unorm) else { return nil }
        ingestPSO = ip; presentPSO = pp
        fxPSO = pso("presentVS", "styleFS", .bgra8Unorm)
        let sd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
        sd.usage = [.renderTarget, .shaderRead]; sd.storageMode = .private
        let first = dev.makeTexture(descriptor: sd)!
        screen = first; fullScreen = first
        let ad = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 16, height: 16, mipmapped: false)
        ad.usage = [.renderTarget, .shaderRead]; ad.storageMode = .shared
        aeTex = dev.makeTexture(descriptor: ad)!
        let loader = MTKTextureLoader(device: dev)
        texLoader = loader
        func pic(_ n: String, mips: Bool) -> MTLTexture? {
            guard let u = Bundle.main.url(forResource: n, withExtension: "png") else { return nil }
            return try? loader.newTexture(URL: u, options: [.SRGB: false, .generateMipmaps: mips, .textureUsage: MTLTextureUsage.shaderRead.rawValue])
        }
        guard let n = pic("noise_512", mips: false), let gr = pic("grain_1024", mips: false), let du = pic("dust_atlas", mips: true) else { return nil }
        noiseTex = n; grainTex = gr; dustTex = du
        let gt = pic("gate_s8", mips: false)                  // (5 Dec) the film frame's picture; without it the frame stays off
        gateTex = gt
        if let gt { gpu.register(gt, .clamp) }
        gpu.register(n, .wrap); gpu.register(gr, .wrap); gpu.register(du, .mip)
        if let sm = pic("smudge_dirt", mips: false) { gpu.register(sm, .clamp); smudgeTex = sm }
        if let g16 = pic("grain16_1024", mips: false) { gpu.register(g16, .wrap); grain16Tex = g16 }   // (8 Dec) 16mm grain from real scans
        gpu.register(screen, .clamp)
        for k in ["100D", "200T", "250D", "400H", "500T", "50D", "EKTAR", "GOLD", "K64", "P400", "VELVIA"] {
            if let t = pic("sf_" + k, mips: false) { gpu.register(t, .clamp); sfLut[k] = t }
        }
        gpu.screen = screen
    }

    // ---------------------------------------------------------------- the settings, as the web's S
    fileprivate struct S {
        var stock = "200T", fps = 18
        var open = false                                // step printing: the shutter stays open for the whole frame
        var grainAmt: Float = 1, halAmt: Float = 0, bloomAmt: Float = 1, vigAmt: Float = 1, breathAmt: Float = 1
        var weaveAmt: Float = 1, dmgAmt: Float = 1, diffAmt: Float = 0, smAmt: Float = 0, filter: Float = 4, con: Float = 0, ev: Float = 0
        var ae = true, burn = true, cmy: [Float] = [1, 1, 1]
        var lab = Lab()                                 // the Lab tab (3 Dec)
        var lens = Lens()                               // the Lens tab (4 Dec)
        func withoutEffects() -> S {                    // the web's hold: every effect at 0, the plain filter; the film's colour stays
            var s = self
            s.grainAmt = 0; s.halAmt = 0; s.bloomAmt = 0; s.vigAmt = 0; s.breathAmt = 0; s.weaveAmt = 0; s.dmgAmt = 0; s.diffAmt = 0; s.smAmt = 0; s.filter = 4
            var keep = Lab(); keep.border = lab.border; s.lab = keep   // the film's edge stays, so the picture does not jump
            return s
        }
    }
    private func settings() -> S {
        var lk = look; let fm = film
        // (11 Dec) the self-test's chart on a camera that keeps the user's own settings (35mm and the rest) reads the film
        // with every slider at rest; 8mm and 16mm are left as they were measured
        if Self.chartClean, !["super8", "16mm"].contains(UserDefaults.standard.string(forKey: "cam") ?? "") { lk = Look() }
        let warm = lk.filter                 // the Warmth slider by itself, before the film's own warmth is added
        // (8 Dec) the film's own colour sits under the sliders (PhoneFilms.ownColour), so it stays when you hold for "before"
        let oc: [String: Int] = Self.chartClean ? [:] : (PhoneFilms.ownColour[fm.id] ?? [:])   // (10 Dec) the self-test's chart reads the film without the colour laid on it by hand (mina)
        func add(_ k: String, _ v: Float) -> Float { max(-1, min(1, v + Float(oc[k] ?? 0) / 100)) }
        lk.cyan = add("cy", lk.cyan); lk.magenta = add("ma", lk.magenta); lk.yellow = add("ye", lk.yellow)
        lk.filter = add("fi", lk.filter); lk.lab.punch = add("pc", lk.lab.punch)
        var s = S()
        s.stock = fm.id == "BW" ? "B&W" : fm.id
        s.fps = fps
        if step > 0 { s.fps = step == 1 ? 12 : 6; s.open = true }
        s.con = lk.contrast; s.ev = lk.ev; s.ae = lk.autoExposure; s.burn = lk.leak
        s.cmy = [exp2(-0.5 * lk.cyan), exp2(-0.5 * lk.magenta), exp2(-0.5 * lk.yellow)]   // the colour head, as light filtered before the film
        s.lab = lk.lab
        if lk.compare {                                                                    // holding the picture: the web's "Before"
            var b = s.withoutEffects()
            if let f = oc["fi"] { b.filter = max(0, min(8, 4 - (Float(f) / 100 * 4).rounded())) }   // the film's own warmth stays
            if let p = oc["pc"] { b.lab.punch = Float(p) / 100 }
            return b
        }
        s.lens = lk.lens
        s.diffAmt = clamp01(lk.diffusion); s.smAmt = clamp01(lk.smudge); s.bloomAmt = max(0, lk.bloom) * 2;   /* (14 Dec, Pulkit: "keep it as real as possible, if it happens in reality then we should have it") film itself does not bloom (that is lens haze or a filter): Bloom starts at none, the slider adds it, its top twice the old built-in amount */ s.halAmt = max(0, min(2, lk.halation + lk.glow + (PhoneFilms.ownGlow[fm.id] ?? 0)))
        s.grainAmt = max(0, 1 + lk.grain); s.vigAmt = max(0, 1 + lk.corners); s.breathAmt = max(0, 1 + lk.flicker)
        s.weaveAmt = max(0, 1 + lk.wobble); s.dmgAmt = max(0, 1 + lk.dust)
        // (10 Dec, Pulkit picked "Smooth Warmth + Tint") the slider moved in nine jumps (the web's nine filters); now it glides
        // between them. The film's own warmth still sits on a whole filter, so every film looks as it did with the slider at rest.
        s.filter = max(0, min(8, 4 - ((Float(oc["fi"] ?? 0) / 100 * 4).rounded() + warm * 4)))
        // (10 Dec, 16mm step 5) while the test chart is open the camera's own doings are held off (dark corners, mist, bloom,
        // wobble, dust), so the chart shows the film alone: on the fourth chart the corners' darkening reached the top grey
        // bands and read as a third of a stop too dark, and the mist as too bright higher up
        // (10 Dec) the film's own exposure lag (a meter catching up after the light changes) made the same chart read up to a
        // stop darker, depending on what the camera had been pointing at before; for the self-test it is held off, and on the
        // chart the flicker too
        // and the brightness and contrast sliders are read as at rest, so a run does not depend on where they were left
        if Self.chartClean || Self.testNoAE { s.ae = false; s.ev = 0; s.con = 0 }
        if !Self.testOff.isEmpty {
            if Self.testOff.contains("v") { s.vigAmt = 0 }; if Self.testOff.contains("d") { s.diffAmt = 0 }; if Self.testOff.contains("b") { s.bloomAmt = 0 }; if Self.testOff.contains("g") { s.halAmt = 0 }   // (11 Dec) g: the halation slider's glow
            if Self.testOff.contains("m") { s.dmgAmt = 0 }; if Self.testOff.contains("w") { s.weaveAmt = 0 }
        }
        if Self.chartClean { s.breathAmt = 0; s.burn = false }
        if Self.chartClean { s.vigAmt = 0; s.diffAmt = 0; s.bloomAmt = 0; s.weaveAmt = 0; s.dmgAmt = 0; s.smAmt = 0; s.lens.bend = 0; s.lens.fringe = 0; s.lens.soft = 0; s.lens.purple = 0; s.lens.glass = 0; s.lens.star = 0 }   // (10 Dec) the lens too: its red edge was being read as glow
        return s
    }
    private func clamp01(_ x: Float) -> Float { max(0, min(1, x)) }
    /// (3 Dec, Pulkit: "looks too over exposed") the films lifted middle grey about half a stop: start half a stop down
    static let evBase: Float = -0.5
    static var chartClean = false
    /// (7 Dec) look -> the measured film table it now stands on (tools/lookbench.py: each passes grey, skin and colour checks)
    static let measured: [String: String] = [
        "50D": "50D", "100D": "100D", "K64": "K64", "VELVIA": "VELVIA", "400H": "400H", "P400": "P400", "GOLD": "GOLD",
        "EKTAR": "pr_EKTAR_bp", "PEACH": "P400", "SAGE": "400H", "ZEST": "GOLD",
        "MOCHA": "pr_EKTAR_bp", "CHAI": "pr_EKTAR_bp", "MATCHA": "pr_EKTAR_bp", "ESPRESSO": "pr_EKTAR_bp", "CORTADO": "pr_EKTAR_bp",
    ]
    // (8 Dec night, colour proposal) the EKTAR table turned yellow-greens orange and pushed every hue 22° on the chart (the
    // others: 7-13°); its Ektar-on-bright-print sister keeps hues (8°). And each look gets its own character back, made so a
    // grey stays grey: its colour mixing with every row summing to 1, its own contrast and saturation, as much of its tint
    // as fits, and for a few a small turn of hue round the grey line to hold skin. Every one passes tools/lookbench.py's
    // limits (grey, lit wall, white, saturation, skin, clipping, shadows), and (8 Dec, after Pulkit's blue silvia200 lamp
    // photo) the black and dark-grey patches stay within 7 levels of neutral. Made by tools/charblend.py (shadows).
    static let measuredChar: [String: WebChar] = [
        "50D": WebChar(m0: [1, 0, 0], m1: [0, 1, 0], m2: [0, 0, 1], shT: [0.06, 0.058, 0.068], hiT: [0.06, 0.05, 0.045], ch: [0.8, 0.88, 0.42]),
        "100D": WebChar(m0: [0.8951, 0.0922, 0.0127], m1: [0.0114, 0.9013, 0.0874], m2: [0.0249, 0.093, 0.8821], shT: [-0.012, 0.008, 0.036], hiT: [-0.004, 0.012, 0.028], ch: [0.92, 0.5, 0.55]),
        "K64": WebChar(m0: [0.9615, 0.0385, 0], m1: [0.02, 0.98, 0], m2: [0, 0.0465, 0.9535], shT: [0, 0, 0], hiT: [0, 0, 0], ch: [0.78, 0.85, 0.5]),
        "VELVIA": WebChar(m0: [1.0433, 0.0309, -0.0743], m1: [-0.1098, 1.0489, 0.061], m2: [0.0728, -0.0679, 0.995], shT: [-0.021, 0.014, 0.0245], hiT: [-0.014, 0.0035, 0.0175], ch: [1, 1, 0.5]),
        "400H": WebChar(m0: [0.9149, 0.0638, 0.0213], m1: [0, 0.9615, 0.0385], m2: [0, 0.0746, 0.9254], shT: [0, 0.011, 0.019], hiT: [0, 0.008, 0.014], ch: [0.74, 0.8, 0.42]),
        "P400": WebChar(m0: [0.9815, 0.0556, -0.037], m1: [0.0612, 0.9388, 0], m2: [0.0698, 0.0698, 0.8605], shT: [0.027, 0.0108, -0.0054], hiT: [0.027, 0.0144, -0.009], ch: [1.08, 0.86, 0.48]),
        "GOLD": WebChar(m0: [0.9603, 0.0672, -0.0275], m1: [0.0092, 0.9717, 0.019], m2: [0.019, -0.0188, 0.9998], shT: [0.0056, 0.0048, -0.004], hiT: [0.012, 0.012, -0.004], ch: [0.96, 1.05, 0.5]),
        "PEACH": WebChar(m0: [0.9909, 0.0182, -0.0091], m1: [0.0202, 0.9394, 0.0404], m2: [0.0108, 0.043, 0.9462], shT: [0.025, 0, 0.035], hiT: [0.085, 0.03, 0.05], ch: [0.76, 0.95, 0.42]),
        "ZEST": WebChar(m0: [0.978, 0.0774, -0.0554], m1: [-0.0003, 0.9812, 0.0192], m2: [0.0164, -0.0167, 1.0003], shT: [0, 0, 0], hiT: [0, 0, 0], ch: [1.07, 1.125, 0.48]),
        "MOCHA": WebChar(m0: [0.9623, 0.0377, 0], m1: [0.0417, 0.9583, 0], m2: [0.0227, 0.0455, 0.9318], shT: [0.007, -0.0028, -0.007], hiT: [0.028, 0.0084, -0.028], ch: [1.24, 0.78, 0.4]),
        "ESPRESSO": WebChar(m0: [0.9815, 0, 0.0185], m1: [0, 0.9783, 0.0217], m2: [0, 0.045, 0.955], shT: [0.027, -0.0072, 0.0072], hiT: [0, -0.0045, 0], ch: [1.4, 0.8, 0.5]),
        "CORTADO": WebChar(m0: [0.9804, 0.0196, 0], m1: [0.0196, 0.9804, 0], m2: [0, 0.0204, 0.9796], shT: [0.07, 0.055, 0.045], hiT: [0.035, 0.022, 0.004], ch: [0.78, 0.78, 0.38]),
        "EKTAR": WebChar(m0: [1, 0, 0], m1: [0, 1, 0], m2: [0, 0, 1], shT: [0.0273, -0.0153, -0.012], hiT: [0, 0, 0], ch: [1, 1, 0.5]),
        "SAGE": WebChar(m0: [0.95, 0.05, 0], m1: [0, 1, 0], m2: [0, 0.0673, 0.9327], shT: [0.0221, -0.0164, 0.0033], hiT: [0.002, 0.0044, 0.0008], ch: [1.06, 1.06, 0.46]),
        "MATCHA": WebChar(m0: [0.8899, 0.1022, 0.0079], m1: [-0.0452, 1.0377, 0.0076], m2: [-0.0452, 0.1208, 0.9243], shT: [0.0328, -0.012, -0.0088], hiT: [-0.003, 0.012, 0.003], ch: [1.06, 1, 0.48]),
        "CHAI": WebChar(m0: [0.9991, 0.0482, -0.0474], m1: [0.0298, 0.9906, -0.0204], m2: [-0.0252, -0.0351, 1.0603], shT: [0.0343, -0.0142, -0.0111], hiT: [0.025, 0.015, -0.015], ch: [1.108, 1.0682, 0.482]),
    ]

    // ---------------------------------------------------------------- the web's frame-to-frame state
    private struct Dyn { var breath: Float = 0, ae: Float = 0, aeRef: Float = 0, aeN = 0, aeT: Double = 0, aeF: Double = 0, aeX: Float = 0, aeY: Float = 0 }
    private var dyn = Dyn()
    private struct WVs { var s: [Float] = [0, 0], m: [Float] = [0, 0], k: Float = 0, seed: UInt32 = 90210, x: Float = 0, y: Float = 0 }
    private var WV = WVs()
    private struct Flr { var n = 1_000_000_000, len = 0, amp: Float = 0, y: Float = 0.5, reach: Float = 0.3, white = 0, far = false, flip = false, flash: Float = 1
                         var LK: [Float] = [0, 0, 0, 0], LK2: [Float] = [0, 0, 0, 0], mul: Float = 1 }
    private var FLR = Flr()
    private let damage = Damage()
    private func R() -> Float { Float.random(in: 0..<1) }
    private static let ROT: [[Float]] = [[1,0,0,1],[0,1,-1,0],[-1,0,0,-1],[0,-1,1,0],[-1,0,0,1],[1,0,0,-1],[0,1,1,0],[0,-1,-1,0]]
    private static let GM = (gs: Float(0.85), k: Float(0.0685 * 0.7), rho: Float(0.15), skew: Float(0.35), jit: Float(0.5))   // GRAIN[2], the grain he chose; (7 Dec) 30% less overall

    private func wvR() -> Float { WV.seed = WV.seed &* 1664525 &+ 1013904223; return Float(Double(WV.seed) / 4294967296) }
    private func wvG() -> Float { (wvR() + wvR() + wvR() - 1.5) * 2 }
    /// (14 Dec, Pulkit: "do it") Super 8's float in its gate, measured on a real Kodachrome 40 overscan (1,800 frames, the frame
    /// lines against the sprocket hole, so hand shake does not count): up and down 0.18% of the picture's height typically,
    /// 0.05% from frame to frame once the scan's own measuring noise (0.06%) is taken out; mostly a slow drift. Our 8mm on a
    /// tripod measured 0.04% and 0.03%: five times too steady, and jittery rather than drifting. The slow drift is now 6 times
    /// and the quick part 2 times what they were (fitted in a simulation of this step). Sideways keeps its share until a
    /// sharper scan measures it. Other cameras are as they were.
    private static func gateFloat() -> (slow: Float, quick: Float) {
        UserDefaults.standard.string(forKey: "cam") == "super8" ? (6, 2) : (1, 1)
    }
    private func weaveStep() {
        let gf = Self.gateFloat()
        for i in 0..<2 { let up: Float = i == 1 ? 1.5 : 1
            WV.s[i] = WV.s[i] * 0.985 + wvG() * 0.000086 * up * gf.slow
            WV.m[i] = WV.m[i] * 0.8 + wvG() * 0.00021 * up * gf.quick }
        if wvR() < 0.012 { WV.k += wvG() * 0.0012 * gf.quick }
        WV.k *= 0.6
        WV.x = WV.s[0] + WV.m[0] + wvG() * 0.00022 * gf.quick; WV.y = WV.s[1] + WV.m[1] + wvG() * 0.0003 * gf.quick + WV.k
    }
    private func startFilmFlare(_ k: Float) {
        FLR.n = 0; FLR.len = Int((6 + (6 + 12 * R()) * k).rounded())
        FLR.amp = (0.6 + 0.8 * R()) * k
        FLR.white = k > 0.6 && R() < 0.6 ? 1 + Int(floor(R() * 3)) : 0
        FLR.y = R(); FLR.reach = 0.12 + (0.08 + 0.38 * R()) * k
        FLR.far = R() < 0.3; FLR.flip = R() < 0.3
        FLR.flash = 1 + (1.5 + 2.5 * R()) * min(1, 0.4 + k)
    }
    private func rollFilmFlare() {
        FLR.LK = [0, 0, 0, 0]; FLR.LK2 = [0, 0, 0, 0]; FLR.mul = 1
        if FLR.n >= FLR.len { return }
        let t = Float(FLR.n) / Float(FLR.len), env = pow(1 - t, 1.5)
        let a = FLR.amp * env * (0.3 + 0.7 * R()) * (R() < 0.12 ? 0.15 : 1) * 2.6
        let near = FLR.flip ? (FLR.far ? a * 0.5 * R() : 0) : a, far = FLR.flip ? a : (FLR.far ? a * 0.5 * R() : 0)
        FLR.LK[0] = near; FLR.LK[1] = FLR.y + (R() - 0.5) * 0.6; FLR.LK[2] = FLR.reach * (0.45 + 0.8 * env) * (0.7 + 0.6 * R()); FLR.LK[3] = R() * 200
        FLR.LK2[0] = FLR.n < FLR.white ? (3.2 - Float(FLR.n)) * (0.6 + 0.4 * R()) : a * 0.05 * R()
        FLR.LK2[1] = far; FLR.LK2[2] = R() < 0.5 ? a * 0.9 * R() : 0; FLR.LK2[3] = R()
        FLR.mul = FLR.n == 0 ? FLR.flash : FLR.n == 1 ? 1 + (FLR.flash - 1) * 0.3 : FLR.n == 2 ? 1 + (FLR.flash - 1) * 0.08 : 1
        FLR.n += 1
    }

    // ---------------------------------------------------------------- movement: film frames in step with the camera (the web's MV)
    private static let NOMINAL: [Double] = [15,18,20,24,25,30,36,48,50,54,60,72,90,96,100,108,120]
    private struct Mv { var locked = false, A = 0.0, B = 0, nom = 0.0, rate = 0.0, base = 0, count = 0, curF = -1, parts = 0, wsum: Float = 0, done = true
                        var good = 0, bad = 0, samples: [(Double, Int)] = [], lastRender = 0.0 }
    private var MV = Mv()
    private var lastFrame = 0.0
    private func nominalRate(_ r: Double) -> Double { var best = 0.0; for n in Self.NOMINAL where abs(r - n) < abs(r - best) { best = n }
        return best > 0 && abs(r - best) <= best * 0.035 ? best : 0 }
    private func rateFits(_ nom: Double, _ fps: Int) -> Bool { nom > 0 && (nom == Double(fps) || nom >= Double(fps) * 1.9) }
    private func groupStart(_ F: Int, _ A: Double, _ B: Int) -> Int { Int(ceil(Double(F) * A / Double(B))) }
    private func shutterWeight(_ k: Int, _ g: Int, _ open: Bool = false) -> Float { if open { return 1 }; let m = max(1, Int((Double(g) * 0.55).rounded())); return k < m ? 1 : (g == 2 && k == 1 ? 0.6 : 0) }

    // ---------------------------------------------------------------- one camera picture arrives
    private var frames = 0
    private var srcAspect: Float = 0.75
    /// (11 Dec, Pulkit: "option for anamorphic de-squeeze 1.33x, 1.5x") an anamorphic adapter on the phone squeezes the
    /// picture along the phone's long side (it is used with the phone held sideways). 1 is off. The camera picture is
    /// taken as that much longer, so the frame shows it at its true shape (16:9 fits 1.33x exactly; other shapes crop).
    static var desqueeze: Float = { let d = UserDefaults.standard.double(forKey: "desqueeze"); return d >= 1 ? Float(d) : 1 }()
    private var FG: (pw: Int, ph: Int, Pt: WebGPU.Target)?

    // Halation from the camera's real exposure (this app knows it; the web app has to guess from the picture).
    // camGain: shutter time x boost for the newest picture. filmLog: the same, eased over 1.5 s, as the film's own exposure.
    private var hqFlip = false, hqN = 0, hqSize = 0
    private var haloClear = false                      // (12 Dec) the glow map has been cleared while unused
    private weak var haloClearedTex: MTLTexture?       // which glow map was cleared (a new size makes a new one)
    static let haloSkip = true                         // (12 Dec, heat) false: always work the glow map out, as before
    static let haloCarry: Float = 0.2               // how much of the last frame's hot-light map is kept (the web keeps 0.5)
    private var aeReady = false
    private var scanAim: Float = 0, scanLift: Float = 0      // (12 Dec) lab-scan brightness for dark scenes, in stops
    /// (12 Dec 19:22, Pulkit: "yea") the lab scanner's colour balance for the rebuilt real films: the phone's video camera
    /// leaves a bulb-lit room far warmer than its photo app (measured: our step changed it by only 1%, the room still came
    /// out deep orange). A scanner looks at each frame and takes out most of the overall cast: judged from the near-grey
    /// parts only, 15% of warm/cool and 50% of green (tube lights) kept, at most 0.85 stop. Dark night frames (a black sky
    /// with lamps) are left as they are: real Portra night streets stay orange (68 measured, typical cast 0.40).
    private var scanGain = SIMD3<Float>(1, 1, 1), scanGainAim = SIMD3<Float>(1, 1, 1)
    static var sceneK: Double = 0     // (12 Dec) the light the camera measured, in kelvin (CameraModel)
    /// (12 Dec 23:07, Pulkit: "yes" to the lab scanning once) a real lab sets the colour once for each frame it scans; a
    /// cinema lab once for each shot. So the lab's colour is set when a photo is taken, or when a clip starts and kept for
    /// the whole clip. The viewfinder is never moved by it (that was the sliding colour wash). Settings > Lab scan.
    static var labScanOn: Bool { UserDefaults.standard.object(forKey: "labScan") as? Bool ?? true }
    /// (16 Dec, Pulkit: films "look like the iPhone camera" - "yes, please") grey-to-grey in daylight made every film close to
    /// the phone's own picture and took their character away. Off by default now: each film keeps its own colour; on, as a choice.
    static var labNeutralOn: Bool { UserDefaults.standard.bool(forKey: "labNeutral") }
    /// (15 Dec) halation from the film's own optics for the real films (false: the old hot-light glow, as before)
    static let sfHalation = true
    /// (14 Dec, test only) shows the halation's glow map instead of the picture, to see what light reaches it
    /// (14 Dec) films made as two tables, film and print (tools/sf/mk_split.py): the negative's density at the top of the tables
    static let splitFilms = true
    /// (14 Dec, task #54) every split film's numbers, made with its tables (tools/sf/mk_rollout.py, sf_split.json): keyed by
    /// the film's table name, with "p1" after it for its push-1 tables
    struct SplitInfo { let dmax: Float, grainScale: Float, m: [[Float]], sigma: Float, tail: Float, tw: Float, ss: Float; var lightInv: [String: [[Float]]] = [:]; var positive = false; var dmaxC: [Float] = [0, 0, 0] }
    static let splitInfo: [String: SplitInfo] = {
        guard let u = Bundle.main.url(forResource: "sf_split", withExtension: "json"), let d = try? Data(contentsOf: u),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: [String: Any]] else { return [:] }
        var out: [String: SplitInfo] = [:]
        for (k, v) in j {
            func f(_ n: String) -> Float { (v[n] as? NSNumber)?.floatValue ?? 0 }
            let m = ((v["dir_M"] as? [[NSNumber]]) ?? []).map { $0.map { $0.floatValue } }
            guard m.count == 3, m.allSatisfy({ $0.count == 3 }) else { continue }
            var si = SplitInfo(dmax: f("dmax"), grainScale: f("grain_scale"), m: m, sigma: f("dir_sigma_um"), tail: f("dir_tail_um"), tw: f("dir_tail_w"), ss: f("slope_scale"))
            si.positive = (v["positive"] as? Bool) ?? false          // (14 Dec) a slide film (Velvia): no print, couplers from its silver
            if let dc = (v["dmax_c"] as? [NSNumber])?.map({ $0.floatValue }), dc.count == 3 { si.dmaxC = dc }
            for (t, pv) in (v["prints"] as? [String: [String: Any]]) ?? [:] {      // (14 Dec) print timing, tools/sf/mk_printlights.py
                if let li = (pv["light_inv"] as? [[NSNumber]])?.map({ $0.map { $0.floatValue } }), li.count == 3, li.allSatisfy({ $0.count == 3 }) { si.lightInv[t] = li }
            }
            out[k] = si
        }
        return out
    }()
    /// (14 Dec, Pulkit: "do it") the mist filters (spektrafilm model/diffusion.py, fitted by tools/sf/diffusion/mk_diffusion.py):
    /// the Gaussian ladder (sigma as a share of the frame's long side), and per type its core share, per-colour ladder weights,
    /// and the share of light moved at each filter strength
    struct MistInfo { let sigma: [Float]; let core: [Float]; let w: [[[Float]]]; let strengths: [[Float]]; let ps: [[Float]] }
    static let mistInfo: MistInfo? = {
        guard let u = Bundle.main.url(forResource: "sf_diffusion", withExtension: "json"), let d = try? Data(contentsOf: u),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let sg = j["sigma_frac"] as? [NSNumber],
              let fams = j["families"] as? [String: [String: Any]] else { return nil }
        var core: [Float] = [], w: [[[Float]]] = [], st: [[Float]] = [], ps: [[Float]] = []
        for m in Lab.mists {
            guard let f = fams[m.key], let c = f["core"] as? NSNumber, let wr = f["weights_rgb"] as? [[NSNumber]],
                  let s = f["strengths"] as? [NSNumber], let p = f["p_s"] as? [NSNumber], wr.count == 3, wr.allSatisfy({ $0.count == sg.count }) else { return nil }
            core.append(c.floatValue); w.append(wr.map { $0.map { $0.floatValue } }); st.append(s.map { $0.floatValue }); ps.append(p.map { $0.floatValue })
        }
        return MistInfo(sigma: sg.map { $0.floatValue }, core: core, w: w, strengths: st, ps: ps)
    }()
    /// (14 Dec, Pulkit: "behave exactly like a real lens") a ray-traced lens's numbers (tools/lens/mk_lens_table.py)
    struct LensInfo { let hMax: Float, offset: Float, nAxis: Float, efl: Float, group: Float, picture: Bool, zoom: Float }
    private static var lensCache: [String: LensInfo] = [:]
    static func lensInfo(_ name: String) -> LensInfo? {
        if let c = lensCache[name] { return c }
        let li = readLensInfo(name); if let li { lensCache[name] = li }
        return li
    }
    private static func readLensInfo(_ name: String) -> LensInfo? {
        guard let u = Bundle.main.url(forResource: "sf_lens_\(name)", withExtension: "json"), let d = try? Data(contentsOf: u),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        func f(_ k: String) -> Float { (j[k] as? NSNumber)?.floatValue ?? 0 }
        return LensInfo(hMax: f("h_max_mm"), offset: f("offset_um"), nAxis: f("n_axis"), efl: f("efl_mm"), group: f("group_um"),
                        picture: (j["field"] as? String) == "picture", zoom: max(1, f("zoom")))
    }
    /// (14 Dec, Pulkit picked "a") a house lens shows a narrower view than the phone's (1.5x): the camera picture is taken in by
    /// that much before anything else (the live picture keeps its detail: 1280 camera dots still fill its 864)
    fileprivate static func lensZoom(_ s: S) -> Float {
        guard s.lens.kind > 0, s.lens.kind < Lens.kinds.count, !chartClean, let li = lensInfo(Lens.kinds[s.lens.kind].table) else { return 1 }
        return li.zoom
    }
    /// (15 Dec, rebuild 3) Kodak's own measured grain: the scale of each film's table (tools/mtf/mk_kgrain.py, from the
    /// data sheets' rms granularity curves, Selwyn's law). 250D from its 2009 sheet's curves. Superia 400 (X400): Fuji's one
    /// published figure (rms 4, data sheet AF3-151E), its shape across density borrowed from the three Kodak curves.
    /// Portra 400 (P400): Kodak publishes no rms figure for it, so its shape is Vision3 500T's measured grain
    /// (tools/mtf/mk_kgrain2.py), its amount set from 13 real Portra 400 lab scans (16 Dec, tools/mtf/pg/meas.py:
    /// flattest patch at a 48 um film aperture, scans 4 to 8, the app 7 to 10, so 0.8 of 500T; lab scanners may smooth a little)
    static let kodakGrainScale: [String: Float] = ["500T": 1.39, "200T": 1.371, "250D": 0.712, "X400": 0.624, "P400": 1.112]
    /// (14 Dec, task #49) the negative's grain, spektrafilm's model; the scale of each film's grain table (mk_grain.py)
    static let splitGrain = true
    /// (14 Dec, Pulkit: "keep it as real as possible"; picked a pro camera for 16mm) what the camera itself gives at the Wobble
    /// and Flicker sliders' middle. 16mm is a pin-registered, crystal-motor pro camera (Arri 16 SR, Aaton): the old 16mm
    /// standard lets a projector jump 0.2% and weave 0.15% of the picture's width, and SMPTE's camera test takes a pro
    /// camera as steady within 0.0004 in (about 0.1% of a 16mm frame). The app's wobble at 1 was 0.34% sideways and 0.48% up
    /// and down: at 0.3 it is 0.10% and 0.14%. A crystal motor under steady light gives next to no flicker: 0.1 of the old
    /// (about 0.1% from frame to frame). Super 8 and 35mm keep theirs until they are measured.
    static func camSteady() -> (weave: Float, flicker: Float) {
        UserDefaults.standard.string(forKey: "cam") == "16mm" ? (0.3, 0.1) : (1, 1)
    }
    /// (15 Dec, rebuild 4) DIR couplers across the picture from Kodak's own sharpness curves (tools/mtf/fitdir.py): the
    /// curve's rise above 100% at low detail is the developer's edge effect. Per film the inhibitor's reach (a Gaussian, in
    /// micrometres) and per layer its pull on itself (the edge gain over the film's slope). Kodak gives no cross-layer
    /// figure, so each layer holds back only itself; the films' colour crossing stays in their colour tables.
    /// 50D shows no rise, so none. Superia borrows Portra 400's reach (an estimate).
    static let kodakDir: [String: (reach: Float, m: SIMD3<Float>)] = [
        "500T": (reach: 75, m: SIMD3(0.170, 0.194, 0.139)),
        "200T": (reach: 42, m: SIMD3(0.220, 0.230, 0.195)),
        "250D": (reach: 96, m: SIMD3(0.097, 0.145, 0.117)),
        "P400": (reach: 54, m: SIMD3(0.227, 0.260, 0.235)),
        "X400": (reach: 54, m: SIMD3(0.203, 0.219, 0.173)),
    ]
    /// (14 Dec, task #44) DIR couplers across the picture (tools/sf/mk_dir.py; each film's numbers in sf_split.json)
    static let splitDir = true
    /// (14 Dec, Pulkit: "yes", the speed pass) TEST: every 10 seconds one part is held off and the chip's load is logged with
    /// its name ("Reel8 AB"), so each part's cost is measured on the phone itself, on the same scene. Off for normal builds.
    static let speedAB = false
    static let abParts = ["all on", "film step empty", "film step to print", "film step to gate", "no lens", "no mist", "no halation", "no scatter", "no couplers", "no grain"]
    static var abNow = "all on"
    static var abSum: [String: (Double, Int)] = [:], abLast = ""
    /// (14 Dec, speed test: "chip busy" read 101% with the film step empty) the picture's command lists overlap on the chip,
    /// so adding their times counts the same moments twice. The real share: the times the chip was busy with any of them,
    /// each moment once (the union of their spans)
    static let spanLock = NSLock()
    static var spans: [(Double, Double)] = []
    static func addSpan(_ c: MTLCommandBuffer) { spanLock.lock(); spans.append((c.gpuStartTime, c.gpuEndTime)); spanLock.unlock() }
    static func takeTrueBusy(_ el: Double) -> Double {
        spanLock.lock(); let s = spans.sorted { $0.0 < $1.0 }; spans.removeAll(); spanLock.unlock()
        var tot = 0.0, a = -1.0, b = -1.0
        for (x, y) in s where y > x { if x > b { if b > a { tot += b - a }; a = x; b = y } else { b = max(b, y) } }
        if b > a { tot += b - a }
        return tot / max(el, 1e-3) * 100
    }
    /// (15 Dec) light spreading inside a split film (filmSpread, web_fspread.msl)
    static let splitScatter = true
    /// (15 Dec, rebuild 2) each film's own spread of light, fitted to Kodak's measured sharpness curves (data sheets
    /// H-1-5219, H-1-5213, H-1-5207, H-1-5203, E-4050; tools mtf/fit.py): two widths in micrometres on the film, and per
    /// colour the share spread by each (the rest stays sharp). Fit within 4-7% of the sheets from 4 to 75 lines a mm.
    /// Velvia and Superia have no Kodak-style curve here: they borrow Portra 400's, an estimate until their own is read.
    static let filmSpread: [String: (s1: Float, s2: Float, w1: SIMD3<Float>, w2: SIMD3<Float>)] = [
        "500T": (s1: 3.83, s2: 7.30, w1: SIMD3(0.802, 0.911, 0.278), w2: SIMD3(0.000, 0.000, 0.591)),
        "200T": (s1: 2.98, s2: 4.92, w1: SIMD3(0.000, 0.869, 0.957), w2: SIMD3(0.907, 0.131, 0.000)),
        "250D": (s1: 4.00, s2: 6.49, w1: SIMD3(0.000, 0.599, 0.765), w2: SIMD3(0.804, 0.170, 0.000)),
        "V50D": (s1: 4.57, s2: 7.21, w1: SIMD3(0.612, 0.912, 0.863), w2: SIMD3(0.314, 0.000, 0.000)),
        "P400": (s1: 3.53, s2: 5.48, w1: SIMD3(0.000, 0.883, 0.827), w2: SIMD3(0.817, 0.000, 0.000)),
    ]
    /// (14 Dec, test only) log every older effect's setting every 3 s (task #53)
    static let fxAudit = false
    /// (15 Dec) the real films that have halation from their own optics (web_hring.msl)
    static let ringFilms: Set<String> = ["500T", "200T", "250D", "V50D", "P400", "VELVIA", "X400"]
    /// (15 Dec, Pulkit: "rebuild this from research papers"; "add these experiments as quick switches on the viewfinder (a/b)
    /// dont tell me which one is which") halation from the film's own optics (web_hring.msl): the 64 radii and softenings of
    /// the reflected ring, in base thicknesses (hal/radii.py: Lambertian light, Fresnel and total reflection at n 1.48)
    static let ringR: [Float] = [0.7259, 1.3187, 1.6161, 1.7596, 1.8293, 1.8627, 1.8961, 1.9299, 1.9644, 1.9994, 2.0350, 2.0714, 2.1084, 2.1461, 2.1846, 2.2239, 2.2641, 2.3052, 2.3473, 2.3903, 2.4345, 2.4798, 2.5263, 2.5740, 2.6232, 2.6738, 2.7259, 2.7797, 2.8352, 2.8926, 2.9521, 3.0137, 3.0776, 3.1440, 3.2131, 3.2851, 3.3603, 3.4389, 3.5213, 3.6078, 3.6987, 3.7946, 3.8960, 4.0034, 4.1176, 4.2393, 4.3694, 4.5092, 4.6600, 4.8233, 5.0011, 5.1959, 5.4108, 5.6494, 5.9170, 6.2201, 6.5677, 6.9723, 7.4519, 8.0340, 8.7621, 9.7116, 11.0265, 13.0306]
    static let ringS: [Float] = [0.8671, 0.9602, 0.7481, 0.5429, 0.3850, 0.3125, 0.3164, 0.3218, 0.3273, 0.3331, 0.3392, 0.3454, 0.3518, 0.3585, 0.3654, 0.3726, 0.3802, 0.3880, 0.3961, 0.4046, 0.4136, 0.4228, 0.4325, 0.4426, 0.4533, 0.4644, 0.4762, 0.4886, 0.5016, 0.5152, 0.5297, 0.5451, 0.5612, 0.5785, 0.5968, 0.6163, 0.6371, 0.6594, 0.6834, 0.7091, 0.7367, 0.7667, 0.7992, 0.8347, 0.8734, 0.9157, 0.9625, 1.0144, 1.0721, 1.1369, 1.2098, 1.2929, 1.3883, 1.4988, 1.6285, 1.7829, 1.9697, 2.2004, 2.4928, 2.8752, 3.3977, 4.1560, 5.3613, 6.4047]
    /// share of the light reaching the base that comes back: an air gap behind the base (backing gone) 0.584; a black
    /// backing whose binder matches the base's index (no total reflection, the rest absorbed) 0.004 (hal/psf.py)
    static let ringBack: (none: Float, black: Float) = (0.584, 0.004)
    /// ESTIMATE, to be settled by a real Super 8 roll (Pulkit's gold-standard test): of that returning light, the share
    /// each layer takes. Blue none (the yellow filter layer stops blue before the base: Kodak's layer diagram); red most,
    /// its layer lying on the base; green a third of red.
    static let ringColour = SIMD3<Float>(0.25, 0.08, 0)
    /// base thickness in micrometres: cine stocks about 0.135 mm of acetate (Super 8 films measure about 0.150 mm with
    /// their layers, super8wiki); 35mm still films 0.130 mm
    static func ringBase(_ name: String) -> Float { ["P400", "VELVIA", "X400"].contains(name) ? 130 : 135 }
    /// (14 Dec, Pulkit: "keep it", the Grain size slider on the real films) a coarser or finer emulsion of the same film: the
    /// silver grains' size times this. Bigger grains are fewer for the same density, so each dot's grain swings more (its
    /// spread grows with the grains' width, the square root of their area) and the clumps grow as wide. Half as big ...
    /// twice as big; the grain type's fine and chunky are the same idea.
    /// (15 Dec, Pulkit: "yes"; his Velvia photo had coloured speckle on a plain wall) film grain is clumps of dye clouds with
    /// a real size on the film, not one speck per picture dot. Dye clouds are about 1 to 10 um, and grain clumps are usually
    /// taken as 8 to 12 um (Vitale, "Film grain, resolution and fundamental film particles"); slow films finer, fast films
    /// coarser (ESTIMATE per speed, no maker publishes it). The noise is laid in clumps that wide, and its swing set so a
    /// 48 um reading still gives the data sheet's rms (Selwyn): clumps bigger than a dot swing by the table's value over the
    /// clump width; clumps smaller than a dot average inside it, as before. Grain size slider: coarser emulsion, as before.
    static let grainClumpUm: [String: Float] = ["VELVIA": 6, "50D": 6, "V50D": 6, "200T": 8, "250D": 8, "P400": 10, "X400": 10, "500T": 10]
    private func grainClump(_ film: String, _ scale: Float, _ pxUm: Float, _ s: S) -> (g: Float, w: Float) {
        let L = Self.grainClumpUm[film] ?? 8, u = splitGrainSize(s), g = u * L / pxUm
        // (16 Dec, Pulkit: "the app feels slower") clumps up to 1.6 dots wide (the live picture, 8 um dots) are laid one a dot:
        // the same swing a dot, a third of the work (the wider clumps read four noise cells for every dot). Photos keep them.
        if g < 1.6 { return (1, scale / L) }
        return (g, scale / L / max(g, 1))
    }
    private func splitGrainSize(_ s: S) -> Float {
        let k = Lab.grains.indices.contains(s.lab.grainKind) ? s.lab.grainKind : 0
        return exp2(max(-1, min(1, s.lab.grainSize))) * (k == 1 ? 0.65 : k == 2 ? 1.6 : 1)
    }
    private var sfHalNow = SIMD4<Float>(0, 0, 0, 0)
    private var sfLogT: Double = 0
    private var spLogT: Double = 0
    private var fxLogT: Double = 0
    private var liveLab = SIMD3<Float>(1, 1, 1), liveEv: Float = 0      // (14 Dec) the lab as the live picture shows it, eased
    var labOK = false                                  // set by CameraModel.wbFollow: light on Auto, a real film on 16mm
    private var clipLab: SIMD3<Float>? = nil
    private var clipEv: Float? = nil
    private var labEvFrame: Float = 0
    static var lastLabEv: Float = 0
    static var lastPrint = 0
    static var lastLab = SIMD3<Float>(1, 1, 1)
    /// the lab's colour for this frame: fitted on nine of his comparison pairs so each lands near real Portra (orange
    /// 0.28): the total warmth given = 0.3 - 1.15 x the camera picture's own warmth (camWarm). Green/magenta untouched,
    /// so tubes stay as Kodak's sheet says film sees them.
    // (16 Dec, his 200T clip: warmth rising and snapping back about once a second; logged: the lab's colour swung between
    // 1.33/0.62 and 1.0 as "enough grey in the frame" flipped on and off from one reading to the next, and the eased picture
    // chased each flip) a lab sets its balance and keeps it: when a reading finds too little grey, the last balance stays.
    private var labLastGood = SIMD3<Float>(1, 1, 1)
    /// (16 Dec, Pulkit: "yes", the neutral lab balance) a lab scanner looks at the scanned frame and sets its grey to grey. Here:
    /// the camera's own picture (the 16 x 16 meter read, which already carries the current balance) is put through this film's
    /// own tables on the phone's processor, the colour of its near-grey parts in the finished picture is read, and the balance
    /// is moved to take it out: three steps a second apart, then held. It is done again only when the colour lock lets go and
    /// locks on a new light, or the film or print changes. Your own look's colour sliders are not in it, so they stay yours.
    private var sceneLab = SIMD3<Float>(1, 1, 1)
    private var sceneKey = "", sceneSteps = 0, sceneNextT = 0.0
    static var sceneBalanceAsked = false
    private var balT: (key: String, f: [UInt16], p: [UInt8], dmax: Float)?
    private func loadRGB16(_ name: String) -> [UInt16]? {
        guard let u = Bundle.main.url(forResource: name, withExtension: "png"), let src = CGImageSourceCreateWithURL(u as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height; var px = [UInt16](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 16, bytesPerRow: w * 8,
                                    space: cg.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue) else { return false }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        return ok ? px : nil
    }
    private func loadRGB8(_ name: String) -> [UInt8]? {
        guard let u = Bundle.main.url(forResource: name, withExtension: "png"), let src = CGImageSourceCreateWithURL(u as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height; var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: cg.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        return ok ? px : nil
    }
    /// a 33 x 33 x 33 table (x = r + 33 b, y = g, 4 values a cell), read between cells; q 0...1
    private func lutCPU(_ t: UnsafeBufferPointer<Float>, _ q: SIMD3<Float>) -> SIMD3<Float> {
        let n = 33, m = Float(n - 1)
        let r = min(max(q.x, 0), 1) * m, g = min(max(q.y, 0), 1) * m, b = min(max(q.z, 0), 1) * m
        let r0 = min(Int(r), n - 2), g0 = min(Int(g), n - 2), b0 = min(Int(b), n - 2)
        let fr = r - Float(r0), fg = g - Float(g0), fb = b - Float(b0)
        var out = SIMD3<Float>(0, 0, 0)
        for db in 0...1 { for dg in 0...1 { for dr in 0...1 {
            let w = (dr == 1 ? fr : 1 - fr) * (dg == 1 ? fg : 1 - fg) * (db == 1 ? fb : 1 - fb)
            let o = ((g0 + dg) * n * n + (b0 + db) * n + r0 + dr) * 4
            out += w * SIMD3<Float>(t[o], t[o + 1], t[o + 2])
        } } }
        return out
    }
    private var balF: [Float] = [], balP: [Float] = []
    /// one step of the scene balance from the meter's 16 x 16 picture (px, as read in the AE block)
    private func balanceStep(_ px: [UInt8], now: Double) {
        let split = Self.lastSplit
        if !Self.labNeutralOn { sceneKey = ""; sceneLab = SIMD3<Float>(1, 1, 1) }   // turned on later: measured afresh
        guard labOK, Self.labScanOn, Self.labNeutralOn, !split.isEmpty, !(recorder?.isRecording ?? false) else { return }
        let parts = split.split(separator: "@", omittingEmptySubsequences: false); let key = String(parts[0]), tag = parts.count > 1 ? String(parts[1]) : ""
        let want = split
        if want != sceneKey || Self.sceneBalanceAsked { sceneKey = want; Self.sceneBalanceAsked = false; sceneSteps = 1; sceneNextT = now + 1500 }
        guard sceneSteps > 0, now >= sceneNextT else { return }
        if balT?.key != want {
            guard let f = loadRGB16("sf_s16f_\(key)"), let p = loadRGB8(tag.isEmpty ? "sf_s16p_\(key)" : "sf_s16p\(tag)_\(key)") ?? loadRGB8("sf_s16p_\(key)"),
                  let info = Self.splitInfo[key] else { sceneSteps = 0; return }
            balT = (want, f, p, info.dmax); balF = f.map { Float($0) / 65535 }; balP = p.map { Float($0) / 255 }
        }
        // the camera's picture as the film sees it: light from the meter's pixels, the frame's middle placed at a grey card
        var lins: [SIMD3<Float>] = []
        for i in stride(from: 0, to: px.count, by: 4) { lins.append(SIMD3<Float>(powf(Float(px[i]) / 255, 2.2), powf(Float(px[i + 1]) / 255, 2.2), powf(Float(px[i + 2]) / 255, 2.2))) }
        let ys = lins.map { $0.x * 0.2126 + $0.y * 0.7152 + $0.z * 0.0722 }.sorted()
        let k = 0.18 / max(ys[ys.count / 2], 1e-4)
        // the whole balance found here at once, on the processor: the picture is tried with a balance, its finished grey read,
        // the balance moved, five rounds; then set once, so the screen eases to it a single time instead of stepping
        func cast(_ mul: SIMD3<Float>) -> (Float, Float)? {
            var xs: [Float] = [], zs: [Float] = []
            balF.withUnsafeBufferPointer { fb in balP.withUnsafeBufferPointer { pb in
                for l0 in lins {
                    let l = l0 * mul
                    let y = (l.x * 0.2126 + l.y * 0.7152 + l.z * 0.0722) * k
                    guard y > 0.03, y < 1.2 else { continue }
                    var lt = l * k * 1.41421356
                    lt = SIMD3<Float>(min(lt.x, 2), min(lt.y, 2), min(lt.z, 2))
                    let u = SIMD3<Float>(0.875 * powf(lt.x * 0.5, 1.0 / 3), 0.875 * powf(lt.y * 0.5, 1.0 / 3), 0.875 * powf(lt.z * 0.5, 1.0 / 3))
                    let o = lutCPU(pb, lutCPU(fb, u))
                    let lin = SIMD3<Float>(powf(max(o.x, 1e-3), 2.2), powf(max(o.y, 1e-3), 2.2), powf(max(o.z, 1e-3), 2.2))
                    xs.append(logf(lin.x / lin.y)); zs.append(logf(lin.z / lin.y))
                }
            } }
            guard xs.count > 20 else { return nil }
            // the near-grey parts only, as the meter's own grey reading does: four rounds around the current estimate
            var cx: Float = 0, cz: Float = 0
            for _ in 0..<4 {
                var sx: Float = 0, sz: Float = 0, n: Float = 0
                for j in 0..<xs.count where (xs[j] - cx) * (xs[j] - cx) + (zs[j] - cz) * (zs[j] - cz) < 0.09 { sx += xs[j]; sz += zs[j]; n += 1 }
                if n < max(20, 0.15 * Float(xs.count)) { return nil }
                cx = sx / n; cz = sz / n
            }
            return (cx, cz)
        }
        sceneSteps = 0
        var mul = SIMD3<Float>(1, 1, 1), first: (Float, Float)? = nil, last: (Float, Float)? = nil
        for _ in 0..<6 {
            guard let c = cast(mul) else { break }
            if first == nil { first = c }; last = c
            mul.x *= expf(-c.0); mul.z *= expf(-c.1)
        }
        guard let c0 = first, let c1 = last else { print("Reel8 scene balance: too little grey, kept"); return }
        let cx = c0.0, cz = c0.1
        sceneLab = SIMD3<Float>(min(max(sceneLab.x * mul.x, 0.5), 2), 1, min(max(sceneLab.z * mul.z, 0.5), 2))
        _ = c1
        print(String(format: "Reel8 scene balance: %@ grey in the picture read %.3f/%.3f, balance now %.3f/%.3f", want, cx, cz, sceneLab.x, sceneLab.z))
    }
    /// (16 Dec, Pulkit: "build a testing system ... compares yesterday's result vs today's") the comparison test's switch:
    /// true puts back yesterday's colour handling (the phone's auto colour left running, the lab dropping out when it finds
    /// too little grey). Only the test sets it, and it always puts it back.
    static var yesterdayColour = false
    func labGains() -> SIMD3<Float> {
        guard labOK, Self.labScanOn, !Self.camWarm.isNaN else { return SIMD3<Float>(1, 1, 1) }
        guard Self.camGreyFound else { return Self.yesterdayColour ? SIMD3<Float>(1, 1, 1) : labLastGood }
        let w = wbMul
        let u = Double(logf(w.x)) * 0.507 - Double(logf(w.z)) * 0.862
        // (12 Dec 23:32, his crates under white LEDs went orange: the camera's picture was cool, -0.23, and the fit, made on
        // pictures from 0.15 up, gave it +0.4 of warmth) a lab balances a cool frame toward neutral, never on to orange:
        // the warmth given is held at most 0.15, where the fit's coolest pictures sat.
        // (13 Dec 07:41, Pulkit: "yes") the fit above was made on bulb-lit rooms and night streets, where real Portra keeps an
        // orange cast (0.28 indoors). In daylight a lab balances the frame close to neutral: six unedited Portra 400 lab scans
        // of daylight (A. Gibson, Berlin and Stockholm) measured casts of 0.02 to 0.19, none warm, while his sunny morning
        // came out orange 0.20 to 0.34. So from 4,000 K (bulbs, dusk) to 5,000 K (daylight) the warmth aim goes to 0: the
        // film's own colour and the scene's own light, nothing added.
        var aim = min(0.15, max(-1.2, 0.3 - 1.15 * Self.camWarm))
        let k = Self.sceneK
        var day = 0.0
        if k > 0 { let t = min(1, max(0, (k - 4000) / 1000)); day = t * t * (3 - 2 * t); aim *= 1 - day }
        // (16 Dec, Pulkit: "yes" - 500T and 200T went yellow in daylight: the lab took the camera's whole colour step back
        // out, as if the film had been shot under its own lamp light) in daylight the lab adds nothing: the film's own colour in
        // the scene's own light, as the note above says. So from 4,000 K to 5,000 K the lab's whole correction fades to none,
        // not only its warmth aim. Daylight films were already near none; tungsten films no longer get a yellow push. Bulb
        // and dusk light keep the fitted balance as before.
        let d = Float((aim - u) * (1 - day))
        // (16 Dec, Pulkit: "yes" to a neutral lab balance) in daylight the lab sets grey to grey in the finished picture, as a
        // scanner does with each scene (sceneLab, see balanceStep): measured once when the light settles, then held
        let dy = Self.labNeutralOn ? Float(day) : 0
        labLastGood = SIMD3<Float>(expf(d * 0.507) * powf(sceneLab.x, dy), 1, expf(-d * 0.862) * powf(sceneLab.z, dy))
        return labLastGood
    }
    static var camGreyFound = true        // (13 Dec) the last frame had enough near-grey to balance by (see the AE read)
    static var camWarm: Double = .nan     // (12 Dec 20:41) how warm the camera's own picture is (see the AE read)
    static var frameMean: Double = 0.05  // (12 Dec) the frame's mean light, before the film
    private var lastCheck = 0.0
    /// the phone is hot: lighter work until it cools (see camFrame)
    private var easy = false
    /// (7 Dec, quality of life) set on the main thread: Low Power Mode, or battery under 20% and not charging
    static var saver = false
    static let speedLog = true       // speed lines in Xcode's console (3 Dec lag hunt; on for the 12 Dec lag measure)
    static let mathsCheck = false    // quick vs full-precision maths, pass by pass (3 Dec: final picture at most 1/255 apart in 0.04% of values)
    // how hard the chip works: printed to Xcode's console every 2 s (3 Dec, finding the lag)
    private var perfGpu = 0.0, perfN = 0, perfT = 0.0, perfPre = 0.0, perfIn = 0.0, perfInN = 0, perfCam = 0, perfCpu = 0.0
    private var camGain = 0.0, filmLog = 0.0, filmT = 0.0, realLogT = 0.0
    // the web's SMUDGE and SMUDGE_THR
    static let smAng: Float = -0.42, smSteps: [Float] = [0.008, 0.016, 0.032, 0.064, 0.12], smHaze: Float = 0.5, smStreak: Float = 2.6, smThr: Float = 0.84   // the live web app's values (3 Dec)
    static let realDay = true                       // (4 Dec) day or night for the halation from the camera's true exposure, not guessed from the picture
    static let realLight = false                    // off: tried 3 Dec, the glow came out far too strong when the camera darkened. Same halation as the web app.
    /// (12 Dec, Pulkit's bathroom lamp: flat white patches with hard edges, on every look) the plain camera picture cut the
    /// lamp's glow on the wall off at white, and the look then had only a few levels left for it. Worked out on his iPhone HDR
    /// clip of the same wall (docs/highlights.md): the camera takes the picture 0.8 stop darker, and here it is brought back
    /// up with a soft top, so the middle is the same and the glow fades: flat white 28% of the frame down to 14%, the glow
    /// 4 levels up to 19-29. Off until measured on the phone (the phone's own picture is not straight light; HDR showed it).
    static let headroomOn = false
    static let headroomStops: Float = 0.5     // (12 Dec 03:00 sweep: 0.5 gives the same gain as 0.8-1.3, less noise)
    private var liftNow: Float = 0
    private var lastIn: CFTimeInterval = 0
    func process(_ pb: CVPixelBuffer, time: CMTime, hlg: Bool, gain: Double? = nil, lift: Float = 0) {
        liftNow = hlg ? 0 : lift
        // (12 Dec, shutter-freeze hunt) a camera picture that comes late: the picture on screen stops while the rest moves on
        // (13 Dec night) also during the press watch; the time of the last picture is always kept, so the first gap is true
        do {
            let now = CACurrentMediaTime()
            if HitchWatch.on || HitchWatch.watching {
                if lastIn > 0 { HitchWatch.worstPicture = max(HitchWatch.worstPicture, (now - lastIn) * 1000) }
                if lastIn > 0, now - lastIn > 0.12 { print(String(format: "[picture] %.0f ms without a camera picture  last: %@", (now - lastIn) * 1000, HitchWatch.shared.tag)) }
            }
            lastIn = now
        }
        let now = CACurrentMediaTime() * 1000
        defer { perfCpu += CACurrentMediaTime() * 1000 - now }
        if let g = gain, g > 0 { camGain = g } else { camGain = 0 }      // a photo being developed has no exposure of its own
        let s = settings()
        lock.lock(); let fw = flareWanted; flareWanted = false; let ws = wantShape; wantShape = nil; lock.unlock()
        if let ws, ws.0 > 0, ws.1 > 0, ws.0 != W || ws.1 != H, !(recorder?.isRecording ?? false) {   // never a texture of zero size
            let sd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: ws.0, height: ws.1, mipmapped: false)
            sd.usage = [.renderTarget, .shaderRead]; sd.storageMode = .private
            if let t = device.makeTexture(descriptor: sd) { fullScreen = t; screen = t; gpu.register(t, .clamp); gpu.screen = t; W = ws.0; H = ws.1; fullW = ws.0; fullH = ws.1; smallScreen = nil; MV.curF = -1; MV.done = true }
        }
        lock.lock(); let photoDue = photoWanted != nil; lock.unlock()
        let recNow = recorder?.isRecording ?? false
        if recNow != recWas { recWas = recNow; recSmallNow = recNow && Self.recSmall && ref16On }
        useSize(small: Self.previewScale < 1 && !photoDue && ((!recNow && !Self.testFull) || recSmallNow || (Self.testFull && Self.testOff.contains("h"))))
        if fw && s.burn { let u = R(); startFilmFlare(u < 0.2 ? 1 : u < 0.65 ? 0.55 : 0.22) }
        guard let cb = queue.makeCommandBuffer() else { return }
        gpu.cb = cb
        if FilmRenderer.mathsCheck, now - lastCheck > 12000, !gpu.checking { lastCheck = now; gpu.checking = true; gpu.checks = [] }
        var yRef: CVMetalTexture?, cRef: CVMetalTexture?
        var developed = false
        defer {
            if !developed { let keep = (yRef, cRef), used = yRef != nil; cb.addCompletedHandler { [weak self] c in _ = keep; if used { self?.perfIn += (c.gpuEndTime - c.gpuStartTime) * 1000; self?.perfInN += 1; FilmRenderer.addSpan(c) } }; cb.commit() }
        }
        // the camera picture, as the browser hands it to WebGL
        // (13 Dec) a full-detail still is read at its own size, never scaled down to the camera picture's
        let srcW = (stillIn ? nil : scaleTo?.0) ?? CVPixelBufferGetWidth(pb), srcH = (stillIn ? nil : scaleTo?.1) ?? CVPixelBufferGetHeight(pb)
        // (8 Dec, HDR test) full: 1 full range, 0 video range, 2 the 10-bit HDR (HLG) picture
        let pf = CVPixelBufferGetPixelFormatType(pb), ten = pf == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        // (11 Dec) 3: the HDR picture for a real-film stock, its light above white kept whole (Shaders.metal)
        var full: Float = ten ? (ref16On ? 3 : 2) : (pf == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange ? 1 : 0)
        hdrIn = full > 2.5
        if ten && Self.testNoDarkSmooth { full += 10 }    // (11 Dec) test only: the HDR dark smoothing off
        // (11 Dec) how much of the HDR picture is above white, read every 8th picture from a sparse grid of the brightness
        // plane (white is code 699 of the 10-bit HLG picture after the 0.234 scale). The plain picture darkens the frame the
        // more of it is bright; measured: 4% above white needs +0.2 stop, 9% -0.74, 22% -0.9 (dim room, lamp, window). The
        // gain eases toward its aim over about a second, so it never jumps.
        if hdrIn, !Self.chartClean {
            hdrShareN += 1
            if hdrShareN % 8 == 1, CVPixelBufferLockBaseAddress(pb, .readOnly) == kCVReturnSuccess {
                if let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) {
                    let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0), bpr = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
                    var n = 0, over = 0
                    for y in stride(from: 4, to: h, by: 16) {
                        let row = base.advanced(by: y * bpr).assumingMemoryBound(to: UInt16.self)
                        for x in stride(from: 4, to: w, by: 16) { n += 1; if Int(row[x]) >> 6 > 817 { over += 1 } }   // (14 Dec) white at 1 stop under (was 699 at 2 under)
                    }
                    let share = n > 0 ? Float(over) / Float(n) : 0
                    let t = max(0, min(1, (share - 0.04) / 0.06)), aim = 0.2 - 1.1 * t * t * (3 - 2 * t)
                    hdrGainStops += (aim - hdrGainStops) * 0.25
                    Self.lastHdrMatch = String(format: "above white %.1f%%  aim %+.2f  now %+.2f stop", share * 100, aim, hdrGainStops)
                }
                CVPixelBufferUnlockBaseAddress(pb, .readOnly)
            }
        }
        var hdrGain: Float = (hdrIn && !Self.chartClean) ? exp2(hdrGainStops) : 1
        if hdrIn { Self.lastHdrGain = hdrGain }
        // (11 Dec, Pulkit: "calm the flash in the picture") swinging onto a light, the phone's own exposure takes about a
        // third of a second to come down, and in that time the picture is several stops too bright: a white flash. Each
        // camera picture's average light is read here (a sparse grid of its brightness plane) against a slow average of
        // the last second; when it jumps up by more than half a stop, the film is darkened by the jump at once, on this
        // very picture, and lets go over about a third of a second as the phone comes down. Detail the camera lost to
        // white cannot come back, but the burst of white becomes a short, soft brightening.
        if !Self.chartClean, CVPixelBufferLockBaseAddress(pb, .readOnly) == kCVReturnSuccess {
            if let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) {
                let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0), bpr = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
                var sum = 0.0, n = 0.0
                for y in stride(from: 8, to: h, by: 32) {
                    let row = base.advanced(by: y * bpr)
                    for x in stride(from: 8, to: w, by: 32) {
                        let v = ten ? Double(Int(row.assumingMemoryBound(to: UInt16.self)[x]) >> 8) : Double(row.assumingMemoryBound(to: UInt8.self)[x])
                        let g = v / 255; sum += g * g * (0.6 + 0.4 * g); n += 1        // about the light (a 2.2 curve, cheaply)
                    }
                }
                let L = max(1e-4, sum / max(1, n)), t = CACurrentMediaTime(), dt = calmT > 0 ? min(0.25, t - calmT) : 0
                calmT = t
                if calmSlow <= 0 { calmSlow = L }
                let jump = Float(log2(L / calmSlow))
                // (11 Dec, first swings on the phone: jumps of +0.51 and +0.60 stop were darkened only 0.31 and 0.51; the film's
                // own contrast makes a camera jump look bigger) from a third of a stop, the whole jump and a third more
                let aim: Float = jump > 0.33 ? -min(2.5, jump * 1.3) : 0
                calmNow = aim < calmNow ? aim : calmNow + (aim - calmNow) * Float(1 - exp(-dt / 0.3))
                if abs(calmNow) < 0.02 { calmNow = 0 }
                calmSlow *= pow(L / calmSlow, 1 - exp(-dt / 1.0))
                if calmNow < -0.05 { Self.lastCalm = String(format: "calm: jump %+.2f stop, darkened %.2f", jump, calmNow) }
#if DEBUG
                if aim < -0.3, t - calmLogT > 0.5, !Self.quietLog { calmLogT = t; print("Reel8 " + Self.lastCalm) }
#endif
            }
            CVPixelBufferUnlockBaseAddress(pb, .readOnly)
        }
        // (11 Dec, Pulkit's HDR photos: shadows crushed to black with red patches) what the 10-bit picture really holds at
        // its dark end, read once every 48 pictures for the self-test: the brightness plane's lowest, 1%, middle and top values
        if Self.rawProbe, CVPixelBufferGetPlaneCount(pb) >= 2 { probeN += 1; if probeN % 24 == 1 {
            // the brightness plane's values at 15 places from darkest to brightest (per thousand of the picture), in the
            // picture's own steps: 10-bit for the HDR picture (black 64, top 940), 8-bit for the plain one
            CVPixelBufferLockBaseAddress(pb, .readOnly)
            if let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) {
                let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0), bpr = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
                var v: [Int] = []; v.reserveCapacity(w * h / 36)
                // the middle of the picture only (both kinds of picture show the same view there)
                for y in stride(from: h / 8, to: h * 7 / 8, by: 6) {
                    if ten { let row = base.advanced(by: y * bpr).assumingMemoryBound(to: UInt16.self); for x in stride(from: w / 8, to: w * 7 / 8, by: 6) { v.append(Int(row[x]) >> 6) } }
                    else { let row = base.advanced(by: y * bpr).assumingMemoryBound(to: UInt8.self); for x in stride(from: w / 8, to: w * 7 / 8, by: 6) { v.append(Int(row[x])) } }
                }
                v.sort()
                if !v.isEmpty {
                    let at = [5, 20, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950, 980, 995]
                    let cuts = at.map { v[min(v.count - 1, v.count * $0 / 1000)] }
                    Self.lastRaw = "\(ten ? "HDR10" : "PLAIN8") \(w)x\(h): " + cuts.map { String($0) }.joined(separator: " ")
                    // (11 Dec, pink-purple shade indoors) the colour planes' lean in five brightness bands (darkest 2%, 2-10%,
                    // 10-30%, 30-60%, 60-100% of the picture): blue-minus and red-minus from neutral, in thousandths of the range
                    if let cb = CVPixelBufferGetBaseAddressOfPlane(pb, 1) {
                        let bpr1 = CVPixelBufferGetBytesPerRowOfPlane(pb, 1)
                        let edges = [cuts[1], v[v.count / 10], cuts[5], v[v.count * 6 / 10], Int.max]
                        var sb = [Double](repeating: 0, count: 5), sr = sb, n = sb
                        for y in stride(from: h / 8, to: h * 7 / 8, by: 6) {
                            let yr = base.advanced(by: y * bpr), cr = cb.advanced(by: (y / 2) * bpr1)
                            for x in stride(from: w / 8, to: w * 7 / 8, by: 6) {
                                let l: Int, u: Double, vv: Double
                                if ten {
                                    l = Int(yr.assumingMemoryBound(to: UInt16.self)[x]) >> 6
                                    let c = cr.assumingMemoryBound(to: UInt16.self)
                                    u = (Double(Int(c[(x / 2) * 2]) >> 6) - 512) / 896; vv = (Double(Int(c[(x / 2) * 2 + 1]) >> 6) - 512) / 896
                                } else {
                                    l = Int(yr.assumingMemoryBound(to: UInt8.self)[x])
                                    let c = cr.assumingMemoryBound(to: UInt8.self)
                                    u = (Double(c[(x / 2) * 2]) - 128) / 255; vv = (Double(c[(x / 2) * 2 + 1]) - 128) / 255
                                }
                                var k = 0; while l > edges[k] { k += 1 }
                                sb[k] += u; sr[k] += vv; n[k] += 1
                            }
                        }
                        Self.lastRaw += " | cbcr " + (0..<5).map { n[$0] > 0 ? "\(Int(1000 * sb[$0] / n[$0])),\(Int(1000 * sr[$0] / n[$0]))" : "-" }.joined(separator: " ")
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(pb, .readOnly)
        } }
        func upload() -> Bool {
            guard yRef == nil else { return true }
            guard let cache else { return false }
            // (8 Dec, stress test: crashed after 340 rounds, starting a clip, inside the system's texture cache, on the
            // colour plane) only a two-plane camera picture is read, every result is checked, and the cache lets go of old
            // pictures now and then and whenever the picture's size or kind changes: after many camera changes it was
            // holding pictures from camera setups that no longer existed
            guard CVPixelBufferGetPlaneCount(pb) >= 2 else { return false }
            let w0 = CVPixelBufferGetWidthOfPlane(pb, 0), h0 = CVPixelBufferGetHeightOfPlane(pb, 0)
            let w1 = CVPixelBufferGetWidthOfPlane(pb, 1), h1 = CVPixelBufferGetHeightOfPlane(pb, 1)
            guard w0 > 0, h0 > 0, w1 > 0, h1 > 0 else { return false }
            let kind = "\(pf)-\(w0)x\(h0)"
            cacheUses += 1
            if kind != cacheKind || cacheUses >= 90 { CVMetalTextureCacheFlush(cache, 0); cacheKind = kind; cacheUses = 0 }
            guard CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, ten ? .r16Unorm : .r8Unorm, w0, h0, 0, &yRef) == kCVReturnSuccess,
                  CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, ten ? .rg16Unorm : .rg8Unorm, w1, h1, 1, &cRef) == kCVReturnSuccess   // plane 1: the colour
            else { yRef = nil; cRef = nil; return false }
            guard let yR = yRef, let cR = cRef, let yT = CVMetalTextureGetTexture(yR), let cT = CVMetalTextureGetTexture(cR) else { return false }
            let src = gpu.target("SRC", srcW, srcH)
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = src.tex; rp.colorAttachments[0].loadAction = .dontCare; rp.colorAttachments[0].storeAction = .store
            guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return false }
            enc.setRenderPipelineState(ingestPSO)
            var flip: Float = -1; enc.setVertexBytes(&flip, length: 4, index: 0)
            enc.setFragmentTexture(yT, index: 0); enc.setFragmentTexture(cT, index: 1); enc.setFragmentBytes(&full, length: 4, index: 0); enc.setFragmentBytes(&hdrGain, length: 4, index: 1); // (14 Dec, his chair photo: the saved photo cooler and brighter than the live picture) the lab's colour and night
            // brightness were only put on the photo or clip, so the live picture never showed what would be saved. The live
            // picture now shows them too, eased (about half a second, so it never jumps), and a photo or clip takes exactly what
            // the screen shows at that moment: what you see is what you get.
            if !recNow {
                let g = labGains(), k: Float = 0.08
                liveLab = SIMD3<Float>(expf(logf(liveLab.x) + (logf(g.x) - logf(liveLab.x)) * k), expf(logf(liveLab.y) + (logf(g.y) - logf(liveLab.y)) * k), expf(logf(liveLab.z) + (logf(g.z) - logf(liveLab.z)) * k))
            }
            if recNow { if clipLab == nil { clipLab = liveLab } } else { clipLab = nil }
            let labMul = recNow ? (clipLab ?? SIMD3<Float>(1, 1, 1)) : liveLab   // (12 Dec) the lab, once: photo or clip

            if photoDue || recNow { Self.lastLab = labMul }
            // (12 Dec 23:15, Pulkit: "1", night exposure like real Portra) the lab's scanner also sets each frame's brightness
            // once: a thin night negative is printed up. Fitted on five of his night pairs (real Portra night scans sit at a
            // middle brightness of 0.13): lifted to a frame light of 0.075, at most 2.5 stops; daylight and lit rooms untouched.
            let lift0: Float = (labOK && Self.labScanOn) ? Float(min(2.5, max(0, log2(0.075 / max(Self.frameMean, 1e-4))))) : 0
            if !recNow { liveEv += (lift0 - liveEv) * 0.08 }
            if recNow { if clipEv == nil { clipEv = liveEv } } else { clipEv = nil }
            labEvFrame = recNow ? (clipEv ?? 0) : liveEv
            if photoDue || recNow { Self.lastLabEv = labEvFrame }
            var wbm = wbMul * scanGain * labMul      // (12 Dec) the lab scanner's balance (see scanAim)
            if look.lab.no85, !Self.filmLightOn, Self.tungsten.contains(Films.pairB[film.id] ?? film.id) { wbm *= Self.daylightOnTungsten }   // (11 Dec, Pulkit: blown highlights on Lamp) only while the camera is not already held to a light: else it was done twice   // (11 Dec) no 85 filter
            enc.setFragmentBytes(&wbm, length: MemoryLayout<SIMD3<Float>>.stride, index: 2)
            var lift = liftNow; enc.setFragmentBytes(&lift, length: 4, index: 3)     // (12 Dec) the camera's darker picture brought back up (headroom)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4); enc.endEncoding()
            srcAspect = Float(srcW) / Float(srcH)
            return true
        }

        // camFrame: does the camera's speed fit the film's? then each film frame is a few camera pictures mixed (the shutter)
        let t = time.seconds
        MV.count += 1; perfCam += 1
        MV.samples.append((now, MV.count))
        while MV.samples.count > 2, now - MV.samples[0].0 > 1500 { MV.samples.removeFirst() }
        if MV.samples.count >= 12, let f0 = MV.samples.first, let f1 = MV.samples.last, f1.0 - f0.0 > 600 {
            MV.rate = Double(f1.1 - f0.1) / ((f1.0 - f0.0) / 1000)
        }
        let nom = nominalRate(MV.rate)
        if !MV.locked {
            MV.good = rateFits(nom, s.fps) && nom == MV.nom ? MV.good + 1 : 0; MV.nom = nom
            if MV.good >= 12 { MV.locked = true; MV.A = nom; MV.B = s.fps; MV.base = Int((t * nom).rounded()); MV.curF = -1; MV.done = true; MV.bad = 0; MV.lastRender = now }
        } else {
            MV.bad = nom == MV.A ? 0 : MV.bad + 1
            if MV.bad >= 30 || s.fps != MV.B { MV.locked = false; MV.good = 0; MV.bad = 0; MV.curF = -1; MV.done = true; lastFrame = now }
        }
        if MV.locked {
            let i = Int((t * MV.A).rounded()) - MV.base
            let Fn = Int(floor(Double(i) * Double(MV.B) / MV.A)), s0 = groupStart(Fn, MV.A, MV.B), g = groupStart(Fn + 1, MV.A, MV.B) - s0, k = i - s0
            if Fn != MV.curF { MV.curF = Fn; MV.parts = 0; MV.wsum = 0; MV.done = false }
            if MV.done { return }
            // (5 Dec, lag hunt: Pulkit and his wife, "overall the app is laggy") the speed lines showed the phone running hot,
            // and a hot phone slows its own chip: the same film frame took 22 ms warm and over 50 ms hot, with nothing
            // left for the buttons and animations. While the phone is hot each film frame is made from one camera
            // picture instead of two or three mixed, which takes about a third of the work away. Moving things lose a
            // little of their smear until it cools. It never changes in the middle of a clip.
            if !(recorder?.isRecording ?? false) { easy = ProcessInfo.processInfo.thermalState.rawValue >= 1 || Self.saver }   // (7 Dec) or the battery saver      // from "warm" on, so it seldom reaches hot at all
            // (6 Dec, lag hunt: the speed lines showed the chip 129% busy with the phone cool, and blending the camera
            // pictures was the largest single cost) The picture on the screen is now always made from one camera picture.
            // Clips still blend them, for the movement's smear, unless the phone was warm as the clip began.
            let rec = (recorder?.isRecording ?? false) || Self.testFull
            // (11 Dec, Pulkit's 16mm 500T clips from a moving car: "see how the highlight trails") two or three camera pictures
            // laid on each other are not a smooth smear but a double picture, and the bright parts (pillar, sky, a lamp) show
            // it most: a ghost a step behind. Clips now take one camera picture per film frame, as the screen already does.
            // (The phone being warm last night turned the blending off, which is likely why clips looked right then.)
            let ez = (!rec || easy || Self.testOff.contains("e") || Self.oneCamPicture) && !s.open     // the open-shutter smear is a look someone chose: it stays
            var last = 0; var j = g - 1; while j > 0 && !ez { if shutterWeight(j, g, s.open) > 0 { last = j; break }; j -= 1 }
            let w = ez ? 0 : shutterWeight(k, g, s.open), wk = w > 0 ? w : (MV.parts == 0 ? 1 : 0)
            if wk > 0, upload() {
                if MV.parts == 0 { beginFrame(s) }
                expose(share: wk / (MV.wsum + wk), s: s); MV.parts += 1; MV.wsum += wk
            }
            if k >= last && MV.parts > 0 { MV.done = true; MV.lastRender = now; developed = true; develop(now: now, s: s, cb: cb, keep: (yRef, cRef), time: time) }
            return
        }
        // the plain way (camera speed does not fit): the film takes the newest camera picture, fps times a second
        let iv = 1000 / Double(s.fps)
        if now - lastFrame < iv - 1 { return }
        lastFrame = (now - lastFrame > iv * 2) ? now : lastFrame + iv
        guard upload() else { return }
        beginFrame(s); expose(share: 1, s: s)
        developed = true; develop(now: now, s: s, cb: cb, keep: (yRef, cRef), time: time)
    }

    // ---------------------------------------------------------------- beginFrame, expose: the camera picture into the small film frame
    /// the Lab's film border (3 Dec), the web's pictureGeom for Super 8: a sprocket strip down one side, a thin edge round the rest
    private func geo(_ s: S) -> (a: Float, t: Float, e: Float) {
        let w = Float(W), h = Float(H), m = min(w, h)
        guard false else { return (w / h, 0, 0) }      // (3 Dec) the sprocket border is out (Pulkit disliked it); lab.border now means the film gate
        let t = WebData.s8Strip * m, e = WebData.s8Edge * m
        return ((w - t - e * 0.7) / (h - 2 * e), t, e)
    }
    private func beginFrame(_ s: S) {
        // (4 Dec, Pulkit) the film frame was always Super 8 small (520 on its short side). "Sharp" makes it 1080: about
        // four times the detail, and far less enlarging, so edges are clean even with the grain taken out.
        // (8 Dec, Pulkit's 16mm references measured: fine detail 0.32 of the mid detail, ours 0.42) 16mm's frame is drawn at
        // 900 on its short side (760 first: "too soft"), between Super 8's 520 and Sharp's 1080, so it comes out soft as a scan of 16mm does
        let cam16 = UserDefaults.standard.string(forKey: "cam") == "16mm"
        let pShort = UserDefaults.standard.bool(forKey: "sharpPicture") ? (cam16 ? 900 : 1080) : (Films.pairB[s.stock] != nil ? 900 : Int(WebData.s8PShort)), a = geo(s).a   // a B film is drawn as 16mm is (900), its softness then made as light
        let pw = a >= 1 ? Int((Float(pShort) * a).rounded()) : pShort, ph = a >= 1 ? pShort : Int((Float(pShort) / a).rounded())
        gpu.target("P2", pw, ph); gpu.target("PB", pw, ph)
        FG = (pw, ph, gpu.target("P", pw, ph))
    }
    private func expose(share: Float, s: S) {
        guard var fg = FG, let src = gpu.existing("SRC") else { return }
        let P = gpu.existing("P")
        let mixIn = share < 1 && gpu.has("mix")
        let to = mixIn ? gpu.target("PB", fg.pw, fg.ph) : fg.Pt
        let out: WebGPU.Target? = mixIn ? gpu.target(fg.Pt === P ? "P2" : "P", fg.pw, fg.ph) : nil
        gpu.bind(0, src.tex)
        let cz: Float = Self.lensZoom(s)                    // the phone's own zoom does the rest (as the web with the camera's zoom); a house lens its narrower view
        let C = (from: Float(1.1), span: Float(0.7), px0: Float(1.45), pxk: Float(0.45), k: Float(140))   // CLEAN
        let sw = Float(src.w), sh = Float(src.h)
        // (15 Dec) the patch of camera picture one film dot covers, in picture units and in camera dots: the film dot averages all of it
        let sa = srcAspect / Self.desqueeze, pa = geo(s).a
        let fu = (1 / Float(fg.pw) / cz * (sa > pa ? pa / sa : 1), 1 / Float(fg.ph) / cz * (sa > pa ? 1 : sa / pa))
        let foot: [Float] = [fu.0, fu.1, fu.0 * sw, fu.1 * sh]
        _ = gpu.use("prep", ["uFoot": .v(foot), "uTex": .tex(0), "uSrcA": .f(srcAspect / Self.desqueeze), "uPicA": .f(geo(s).a), "uZoom": .f(cz), "uMirror": .f(mirror ? 1 : 0),
                             "uClean": .f(min(1, max(0, (cz - C.from) / C.span))), "uCk": .f(C.k),
                             "uPx": .v([(C.px0 + C.pxk * (cz - 1)) / sw, (C.px0 + C.pxk * (cz - 1)) / sh])])
        gpu.draw(to)
        if !mixIn, Self.motionBlur, !s.open { motionSmear(&fg, s: s) }
        if mixIn, let out {
            gpu.bind(0, fg.Pt.tex); gpu.bind(1, to.tex)
            _ = gpu.use("mix", ["uA": .tex(0), "uB": .tex(1), "uShare": .f(share)]); gpu.draw(out)
            fg.Pt = out; FG = fg
        }
    }

    /// (11 Dec) The film shutter's smear. The film frame is made small and grey; where each patch was in the last film
    /// frame is found; each dot is then spread along its move by the share of the frame time the shutter was open
    /// (180 degrees: half) beyond what the phone's own shutter already smeared. Things standing still stay sharp.
    private func motionSmear(_ fg: inout (pw: Int, ph: Int, Pt: WebGPU.Target), s: S) {
        guard gpu.has("mlum"), gpu.has("mflow"), gpu.has("mglob"), gpu.has("mblur") else { return }
        let now = CACurrentMediaTime()
        // (13 Dec, rebuilt) the move picture: 160 dots on the short side (128 was too coarse: every move came in steps of 9 film dots)
        let short = 160, fw = fg.pw >= fg.ph ? Int(Float(short) * Float(fg.pw) / Float(fg.ph)) : short
        let fh = fg.pw >= fg.ph ? short : Int(Float(short) * Float(fg.ph) / Float(fg.pw))
        mbFlip.toggle()
        let cur = gpu.target(mbFlip ? "MLA" : "MLB", fw, fh), prev = gpu.target(mbFlip ? "MLB" : "MLA", fw, fh)
        let fpx: [Float] = [1 / Float(fw), 1 / Float(fh)]
        gpu.bind(0, fg.Pt.tex); _ = gpu.use("mlum", ["uTex": .tex(0), "uPx": .v(fpx)]); gpu.draw(cur)
        let dt = now - mbPrevT; mbPrevT = now
        let had = mbHave; mbHave = true
        guard had, dt > 0.01, dt < 0.2 else { mgHave = false; return }    // the first frame, or after a pause: nothing to compare
        // the shutter is open for half of each film frame (1/48 at 24, 1/36 at 18); the phone's shutter already smeared some
        let open = 0.5 / Double(max(1, s.fps))
        let k = Float(max(0, min(1.5, (open - Self.camShutter) / dt)))
        Self.lastBlur = String(format: "blur: frame %.0f ms, shutter 1/%.0f, phone 1/%.0f, smear %.2f of each move", dt * 1000, 1 / open, Self.camShutter > 0 ? 1 / Self.camShutter : 0, k)
        guard k > 0.02 else { mgHave = false; return }
        // where each patch went (this frame against the last), and the same going back, as a check
        let gPrev = gpu.target(mbFlip ? "MGB" : "MGA", 1, 1, true), gCur = gpu.target(mbFlip ? "MGA" : "MGB", 1, 1, true)
        let useG: Float = mgHave ? 1 : 0
        let flow = gpu.target("MFLOW", fw, fh, true), back = gpu.target("MFLOWB", fw, fh, true)
        gpu.bind(0, cur.tex); gpu.bind(1, prev.tex); gpu.bind(2, gPrev.tex)
        _ = gpu.use("mflow", ["uA": .tex(0), "uB": .tex(1), "uG": .tex(2), "uPx": .v(fpx), "uR": .f(4), "uSign": .f(1), "uUseG": .f(useG)]); gpu.draw(flow)
        gpu.bind(0, prev.tex); gpu.bind(1, cur.tex); gpu.bind(2, gPrev.tex)
        _ = gpu.use("mflow", ["uA": .tex(0), "uB": .tex(1), "uG": .tex(2), "uPx": .v(fpx), "uR": .f(4), "uSign": .f(-1), "uUseG": .f(useG)]); gpu.draw(back)
        // how the whole picture moved: the hand's shake or a pan
        gpu.bind(0, flow.tex); _ = gpu.use("mglob", ["uF": .tex(0), "uPx": .v(fpx)]); gpu.draw(gCur)
        mgHave = true
        let out = gpu.target(fg.Pt === gpu.existing("P") ? "P2" : "P", fg.pw, fg.ph)
        gpu.bind(0, fg.Pt.tex); gpu.bind(1, flow.tex); gpu.bind(2, back.tex); gpu.bind(3, gCur.tex)
        _ = gpu.use("mblur", ["uTex": .tex(0), "uFlow": .tex(1), "uBack": .tex(2), "uGlob": .tex(3), "uFpx": .v(fpx),
                              "uPx": .v([1 / Float(fg.pw), 1 / Float(fg.ph)]), "uK": .f(k), "uDead": .f(1.0)])
        gpu.draw(out)
        fg.Pt = out; FG = fg
    }

    // ---------------------------------------------------------------- develop: the web's develop() for film
    private func develop(now: Double, s s0: S, cb firstCB: MTLCommandBuffer, keep: (CVMetalTexture?, CVMetalTexture?), time: CMTime) {
        guard let fg = FG else { firstCB.commit(); return }
        // (10 Dec, Pulkit: an Eterna LUT over LomoChrome Purple "didn't get read well"; "yes" to a LUT working alone) with
        // the user's LUT on, the film gives no colour of its own: a plain film and a plain table (sf_plain.png hands the
        // camera's picture through unchanged), so the LUT further down meets a clean picture. Grain, glow, fade, the frame
        // and the sliders still work.
        var s = s0
        var abDir = true, abScat = true; var abFilm: Float = 0
        if Self.speedAB {
            let part = Self.abParts[Int(CACurrentMediaTime() / 10) % Self.abParts.count]; Self.abNow = part
            switch part {
            case "no grain": s.grainAmt = 0
            case "no couplers": abDir = false
            case "no dust": s.dmgAmt = 0
            case "no gate": s.lab.border = false
            case "no mist": s.diffAmt = 0
            case "no lens": s.lens.kind = 0
            case "no halation": s.halAmt = 0
            case "no scatter": abScat = false
            case "no bloom": s.bloomAmt = 0
            case "film step empty": abFilm = 1
            case "film step to print": abFilm = 2
            case "film step to gate": abFilm = 3
            default: break
            }
        }
        let lutAlone = ContentView.lutsOn && previewRecipe == nil && !(UserDefaults.standard.string(forKey: "lutNow") ?? "").isEmpty
            && FileManager.default.fileExists(atPath: LutStore.file(UserDefaults.standard.string(forKey: "lutNow") ?? "").path) && table("plain") != nil
        if lutAlone { s.stock = "P400"; s.lab.print = 0; s.lab.cross = 0 }
        Self.lastPrint = s.lab.print      // for the dev pair info strip
        var cb = firstCB
        let pw = fg.pw, ph = fg.ph, Pt = fg.Pt
        let fi = max(0, min(8, s.filter)), fa = WebData.filters[Int(fi)], fb = WebData.filters[min(8, Int(fi) + 1)], ft = fi - Float(Int(fi))
        let f0 = [fa[0] + (fb[0] - fa[0]) * ft, fa[1] + (fb[1] - fa[1]) * ft, fa[2] + (fb[2] - fa[2]) * ft]     // between two filters
        let f = [f0[0] * s.cmy[0], f0[1] * s.cmy[1], f0[2] * s.cmy[2]]
        let off1 = [R(), R()], off2 = [R(), R()], seed = R() * 10
        guard let st = WebData.stocks[s.stock] ?? PhoneFilms.stocks[s.stock], let ch0 = WebData.char[s.stock] ?? PhoneFilms.char[s.stock] else { firstCB.commit(); return }
        // (7 Dec, colour sign-off, Pulkit: "use the open source stocks") the everyday looks are rebuilt on the measured film
        // (spektrafilm) they were tuned from, with nothing hand-tuned on top: the hand tuning is what turned greys cream and
        // skin orange. Each look's own character comes back later as small, checked changes.
        let measured = Self.measured[s.stock]
        let lutKey = measured ?? st.lut ?? s.stock
        var lt: MTLTexture? = (st.sf || measured != nil) ? (sfLut[lutKey] ?? table(lutKey)) : nil      // S.colour is 0: only the films that are made with a table use one
        var ch = measured != nil ? (Self.measuredChar[s.stock] ?? PhoneFilms.plain) : ch0
        // the Lab's print (3 Dec): the same negative printed on another print film or paper, straight from spektrafilm
        ref16On = false; ref8On = false; ref35On = false
        // (11 Dec, Pulkit: "yes") a real-film stock takes the Lab's print: the same negative on that print film or paper, as its
        // own real-film table (Original and Cinema are both the 2383 cinema print it is made on; a slide film has no print)
        // (13 Dec) Cinema has its own table where the film is not already made on the 2383 (Portra: made on Portra Endura);
        // where there is none (Vision3, made on 2383) the plain table is that print
        let bTag = s.lab.print > 0 && s.lab.print < Lab.prints.count ? Lab.prints[s.lab.print].tag : ""
        // (13 Dec night, audit: since the 12 Dec rebuild the real films are shown by their own name, 500T, not as "500T_B", so on
        // 8mm and 35mm they fell back to the old hand-made looks) a real film shown by its own name is worked as its B was:
        // its real-film table on every camera, at that camera's frame size. 16mm keeps its own branch below.
        let realOff16 = ["super8", "reel"].contains(UserDefaults.standard.string(forKey: "cam") ?? "") && Films.isReal(s.stock)   // the other cameras (plastic, instant, tape) keep their own looks
        if let aFilm = Films.pairB[s.stock] ?? (realOff16 ? s.stock : nil), let t = (bTag.isEmpty ? nil : table("r16\(bTag)_\(Self.r16Name(aFilm))")) ?? table("r16_\(Self.r16Name(aFilm))") {
            // (11 Dec) a B film: its A's real-film table on any camera and whatever print is chosen in the Lab (a B film is
            // the real film on its own print, or as scanned for a slide film); worked as Super 8 unless the camera is 16mm
            ref16On = true; let camNow = UserDefaults.standard.string(forKey: "cam") ?? ""; ref8On = camNow == "super8"; ref35On = camNow != "super8" && camNow != "16mm"
            ch = PhoneFilms.plain
            lt = t
        } else if s.lab.print > 0, s.lab.print < Lab.prints.count, UserDefaults.standard.string(forKey: "cam") == "16mm",
                  !Self.slides16.contains(s.stock), table("r16_\(Self.r16Name(s.stock))") != nil,
                  let t = (bTag.isEmpty ? nil : table("r16\(bTag)_\(Self.r16Name(s.stock))")) ?? table("r16_\(Self.r16Name(s.stock))") {
            // (11 Dec, Pulkit: "fix: on 16mm, picking a print in Lab switches a real film to its older table") on 16mm a film
            // with its own real-film table keeps it whatever print is chosen: the same film on that print film or paper, made
            // by the same spektrafilm steps (Cinema is the 2383 the table is made on)
            ref16On = true
            ch = PhoneFilms.plain
            lt = t
        } else if s.lab.print > 0, s.lab.print < Lab.prints.count, let neg = Lab.negative[s.stock], let t = table("pr_\(neg)_\(Lab.prints[s.lab.print].tag)") {
            if !st.sf { ch = PhoneFilms.plain }         // a film drawn without a table had its own colour tuning; the print replaces it
            lt = t
        } else if s.lab.print == 0, UserDefaults.standard.string(forKey: "cam") == "16mm",
                  !Vibes.isShipped(previewRecipe ?? UserDefaults.standard.string(forKey: "recipeNow") ?? ""), let neg = (table("r16_\(Self.r16Name(s.stock))") != nil ? s.stock : nil) ?? Lab.negative[s.stock] ?? (Self.slides16.contains(s.stock) ? s.stock : nil),
                  let t = (neg == s.stock ? table("r16_\(Self.r16Name(neg))") : nil) ?? table("pr_\(neg)_c") {
            // (10 Dec, 16mm step 4) a real film stock on 16mm reads its colour and tone straight from a table made by running
            // the reference itself (spektrafilm: that film on 2383 cinema print), with nothing of ours laid on top: on the
            // test chart the table is within 0.01 of the reference on every grey and 0.009 on the 24 colours.
            ref16On = neg == s.stock && sfLut["r16_\(Self.r16Name(neg))"] != nil
            // (8 Dec, Pulkit picked "Further") 16mm prints its film on cinema print film by default, as 16mm was shown, and
            // nothing tuned on top: the 16mm finish (web_film.msl, uLab5.w) does the rest
            ch = PhoneFilms.plain
            lt = t
        }
        // (13 Dec, Pulkit: "yes") a real push for films with a push table (Vision3 200T): rated a stop faster and developed
        // longer, from Kodak's measured Portra 800 push curves, printed back to normal grey by the lab (tools/sf/push). Push 1
        // only: any push in the Lab uses it; two stops wait for real Vision3 push data.
        realPush = false
        // (13 Dec night, audit) push tables for Vision3 500T, 250D and Portra 400 too, each also on every print choice
        // (tools/sf/push/mkall.py; each film's own print timed back to its normal grey). Superia waits: the borrowed Kodak push
        // data turned its shadows deep blue-cyan. Velvia is a slide film (a different process): no push data.
        if ref16On, s.lab.push > 0.2, let tp = table("r16\(bTag)p1_\(Self.r16Name(Films.pairB[s.stock] ?? s.stock))") { lt = tp; realPush = true }
        if lutAlone { lt = table("plain"); ch = PhoneFilms.plain; ref16On = false; realPush = false }
        // (14 Dec, Pulkit: "no hacks") a split film: its film table makes the negative and its print table the picture
        // (tools/sf/mk_split.py), so grain and the DIR couplers' spread can work on the negative, as on real film.
        // (14 Dec, task #54) every shown negative film, on every print it has, normal or pushed one stop (tools/sf/mk_rollout.py).
        // A print without its own table falls back to the film's own print, as the one-step tables do (Cinema on Vision3 is
        // the 2383 it is made on).
        var splitNow = SIMD4<Float>(0, 0, 0, 0), filmTex: MTLTexture? = nil, grainVTex: MTLTexture? = nil, splitName = ""
        var printShift: [Float] = [0, 0, 0, 0]          // (14 Dec) the print timing, as negative density / dmax
        var grainG = splitGrainSize(s)                  // (15 Dec) the grain clump's width in picture dots (grainClump)
        if Self.splitFilms, ref16On, !lutAlone {
            let nm = Self.r16Name(Films.pairB[s.stock] ?? s.stock), key = nm + (realPush ? "p1" : "")
            if let info = Self.splitInfo[key], let ft = table("s16f_\(key)"),
               let pt = (bTag.isEmpty ? nil : table("s16p\(bTag)_\(key)")) ?? table("s16p_\(key)") {
                lt = pt; filmTex = ft; splitNow = SIMD4<Float>(1, info.dmax, 0, 0); splitName = key
                // (14 Dec, Pulkit picked "b") print timing: the printer lights in points (1/12 stop, 0.025 log exposure each), red,
                // green and blue; more light makes a darker print. Given to the print table as the negative density that makes
                // that light, through the dyes' overlap (tools/sf/mk_printlights.py: within a level of spektrafilm's own printer)
                let usedTag = (!bTag.isEmpty && table("s16p\(bTag)_\(key)") != nil) ? bTag : "own"
                if let li = info.lightInv[usedTag] ?? info.lightInv["own"] {
                    let b = max(-1, min(1, s.lab.prBright)), w = max(-1, min(1, s.lab.prWarm)), tn = max(-1, min(1, s.lab.prTint))
                    let pts: [Float] = [-12 * b - 6 * w, -12 * b + 8 * tn, -12 * b + 6 * w]
                    let dl = pts.map { $0 * 0.025 }
                    for r in 0..<3 { printShift[r] = (li[r][0] * dl[0] + li[r][1] * dl[1] + li[r][2] * dl[2]) / info.dmax }
                }
                // (14 Dec, task #49) the negative's own grain (tools/sf/mk_grain.py), its size fixed on the film: one pixel of the
                // picture is the camera's frame width over the picture's long side. The slider's middle is the film as made.
                // (15 Dec, rebuild 3; Pulkit's blind test: "both look same") Kodak's own measured grain (sf_s16gk_,
                // tools/mtf/mk_kgrain.py) wherever its data sheet gives it; the other films keep their earlier table for now
                let kBase = key.replacingOccurrences(of: "p1", with: "")
                let kodak = Self.kodakGrainScale[kBase].flatMap { sc in table("s16gk_\(kBase)").map { ($0, sc) } }
                if Self.splitGrain, let gv = kodak?.0 ?? table("s16g_\(key)") {
                    grainVTex = gv
                    let camNow = UserDefaults.standard.string(forKey: "cam") ?? ""
                    let frameMM: Float = camNow == "super8" ? 5.79 : (camNow == "16mm" ? 10.26 : 21.95)
                    let pxUm = frameMM * 1000 / Float(max(W, H))
                    let gs = grainClump(kBase, kodak?.1 ?? info.grainScale, pxUm, s); grainG = gs.g
                    splitNow.z = max(0, s.grainAmt); splitNow.w = gs.w
                }
            }
        }
        // (15 Dec, Pulkit: "do these four") Velvia 50's grain from Fuji's own figure (rms 9; its shape across density from
        // Kodak's Ektachrome 100D sheet, tools/mtf/mk_vgrain.py). A slide film has no print: its grain works on the slide's
        // density, which is the picture itself (web_film.msl), in place of the old hand-fitted slide grain
        if Self.splitGrain, ref16On, !lutAlone, splitNow.x < 0.5, Self.r16Name(Films.pairB[s.stock] ?? s.stock) == "VELVIA",
           let gv = table("s16gk_VELVIA") {
            grainVTex = gv
            let camNow = UserDefaults.standard.string(forKey: "cam") ?? ""
            let frameMM: Float = camNow == "super8" ? 5.79 : (camNow == "16mm" ? 10.26 : 21.95)
            let pxUm = frameMM * 1000 / Float(max(W, H))
            let gs = grainClump("VELVIA", 2.299, pxUm, s); grainG = gs.g
            splitNow = SIMD4<Float>(0, 3.5, max(0, s.grainAmt), gs.w)
        }
        Self.lastSplit = splitName.isEmpty ? "" : splitName + "@" + bTag
        let fpw = Float(pw), fph = Float(ph)
        func blur(_ src: WebGPU.Target, _ dst: WebGPU.Target, _ dir: [Float], _ thr: Float = 0) {
            gpu.bind(0, src.tex); _ = gpu.use("blur", ["uTex": .tex(0), "uDir": .v(dir), "uThr": .f(thr)]); gpu.draw(dst)
        }
        // pass 2: soften the picture (real small-gauge film is far softer than a phone), and the lens smudge — the web's, line for line
        var Ps = Pt
        // (14 Dec, Pulkit: "do it", Mist becomes a real filter) the mist filter sits in front of the lens, so it works first, on
        // light: spektrafilm's diffusion filter (web_dmix.msl). Mist is the filter's strength in filter stops (1/8 at the
        // slider's start to 2 at its end, evenly in stops), Mist type its kind. Each kind's spread is a ladder of Gaussians,
        // each twice as wide as the last, as a share of the frame's long side (a filter scatters by angle, and a smaller gauge
        // frames the same view with a shorter lens, so the glow covers the same share of the picture on any gauge). Each
        // Gaussian is made at the smallest size that still holds it (2 to 4 dots wide there). Nothing is added: the light the
        // filter moves is taken from where it was. Replaces the old hand-made mist (the fx pass's wide soft copy).
        var mistDone = false
        if s.diffAmt > 0.001, let mi = Self.mistInfo, gpu.has("dmix"), gpu.has("s16lin") {
            let kind = mi.core.indices.contains(s.lab.mistKind) ? s.lab.mistKind : 1
            let t = clamp01(s.diffAmt), stops = log2(exp2(-3 + 4 * t)), lst = mi.strengths[kind].map { log2($0) }
            var p = mi.ps[kind][0]
            for i in 0..<(lst.count - 1) where stops >= lst[i] { let f = min(1, (stops - lst[i]) / (lst[i + 1] - lst[i])); p = mi.ps[kind][i] + f * (mi.ps[kind][i + 1] - mi.ps[kind][i]) }
            p *= min(1, t / 0.05)                         // from nothing at the slider's very start to 1/8
            let hw = max(16, pw / 2), hh = max(16, ph / 2), longSide = Float(max(hw, hh))
            let hdrM = hdrIn && !Self.chartClean
            let M0 = gpu.target("MI0", hw, hh, true)
            gpu.bind(0, Ps.tex); _ = gpu.use("s16lin", ["uTex": .tex(0), "uK": .f(hdrM ? -1 : 0)]); gpu.draw(M0)
            var chain = [M0]
            for m in 1...7 { let D = gpu.target("MId\(m)", max(4, hw >> m), max(4, hh >> m), true); blur(chain[m - 1], D, [0, 0]); chain.append(D) }
            var G: [WebGPU.Target] = []
            for (k, sgm) in mi.sigma.enumerated() {
                let spx = sgm * longSide                                          // on the half-size picture
                let m = max(0, min(7, Int(floor(log2(max(spx, 1) / 2)))))
                let src = chain[m], lw = src.tex.width, lh = src.tex.height
                let sl = (max(spx / Float(1 << m), 0.3) * max(spx / Float(1 << m), 0.3) - (m > 0 ? 0.083 : 0)).squareRoot()   // less what the halving already spread
                let A = gpu.target("MIa\(k)", lw, lh, true), O = gpu.target("MIg\(k)", lw, lh, true)
                blur(src, A, [sl / 1.69 / Float(lw), 0]); blur(A, O, [0, sl / 1.69 / Float(lh)])
                G.append(O)
            }
            let PM = gpu.target("MIo", pw, ph)
            gpu.bind(0, Ps.tex); for (k, g) in G.enumerated() { gpu.bind(1 + k, g.tex) }
            var vals: [String: WebGPU.V] = ["uA": .tex(0), "uP": .v([p, mi.core[kind], hdrM ? 1 : 0, 0])]
            for k in 0..<G.count { vals["uG\(k)"] = .tex(1 + k); vals["uW\(k)"] = .v([mi.w[kind][0][k], mi.w[kind][1][k], mi.w[kind][2][k], 0]) }
            _ = gpu.use("dmix", vals); gpu.draw(PM)
            Ps = PM; mistDone = true
        }
        // (14 Dec, Pulkit: "the lens should behave exactly like a real lens") the lens itself, ray traced from its real recipe
        // (web_olens.msl, tools/lens): after the filter in front of it, before the film. Sizes are real: the picture is the
        // camera's film frame (Super 8 5.79 mm, 16mm 10.26, 35mm 21.95 across), so a 58 mm Helios on 16mm uses only the middle of
        // its image, as it really does, and its edges show most on the bigger frame. Photos trace each colour's own rays.
        if s.lens.kind > 0, s.lens.kind < Lens.kinds.count, !Self.chartClean, gpu.has("olens") {
            let nm = Lens.kinds[s.lens.kind].table
            if let li = Self.lensInfo(nm), let tr = table("lens_\(nm)_r"), let tg = table("lens_\(nm)_g"), let tb = table("lens_\(nm)_b") {
                let camL = UserDefaults.standard.string(forKey: "cam") ?? ""
                let frameL: Float = camL == "super8" ? 5.79 : (camL == "16mm" ? 10.26 : 21.95)
                // a house lens is laid out over the picture itself (its half diagonal is the lens's 21.63 mm); a real one by the film frame
                let umPx = li.picture ? li.hMax * 1000 / (0.5 * Float(pw * pw + ph * ph).squareRoot()) : frameL * 1000 / Float(max(pw, ph))
                let OL = gpu.target("OL", pw, ph)
                // each tap stands for a group of rays: it reads the picture at that group's size, from the picture's mip levels
                let srcL = li.group > 0 ? (gpu.mipCopy("OLmip", Ps) ?? Ps.tex) : Ps.tex
                gpu.bind(0, srcL); gpu.bind(1, tr); gpu.bind(2, tg); gpu.bind(3, tb)
                _ = gpu.use("olens", ["uA": .tex(0), "uR": .tex(1), "uG": .tex(2), "uB": .tex(3),
                                      "uK": .v([umPx, li.hMax, li.offset, li.group]), "uC": .v([stillIn ? 1 : 0, hdrIn && !Self.chartClean ? 1 : 0, li.efl, 0]),
                                      "uS": .v([Float(pw), Float(ph), 0, 0])])
                gpu.draw(OL); Ps = OL
            }
        }
        // the lens first (4 Dec): bend, colour fringing and soft edges, before anything the film does
        if s.lens.bend != 0 || s.lens.fringe > 0 || s.lens.soft > 0 || s.lens.purple > 0, gpu.has("lens") {
            let LN = gpu.target("LN", pw, ph)
            gpu.bind(0, Ps.tex)
            _ = gpu.use("lens", ["uTex": .tex(0), "uAspect": .f(fpw / fph), "uBend": .f(max(-1, min(1, s.lens.bend))),
                                 "uFringe": .f(clamp01(s.lens.fringe)), "uSoft": .f(clamp01(s.lens.soft)), "uPurple": .f(clamp01(s.lens.purple))])
            gpu.draw(LN); Ps = LN
        }
        let smOn = s.smAmt > 0 && smudgeTex != nil
        if mistDone { s.diffAmt = 0 }                    // (14 Dec) the real filter above took the place of the old mist
        if (s.diffAmt > 0 || smOn), gpu.has("fx") {
            let PX = gpu.target("PX", pw, ph), dw = max(16, pw >> 2), dh = max(16, ph >> 2)
            let DA = gpu.target("DA", dw, dh), DB = gpu.target("DB", dw, dh), MA = gpu.target("MA", dw, dh), MB = gpu.target("MB", dw, dh)
            if smOn {                                   // light that reaches the dust: only what is burnt out (a lamp, the sun, a white sky), spread wide
                blur(Ps, MA, [0.007, 0], Self.smThr); blur(MA, MB, [0, 0.007 * fpw / fph])
                blur(MB, MA, [0.022, 0]); blur(MA, MB, [0, 0.022 * fpw / fph])
                blur(MB, MA, [0.045, 0]); blur(MA, MB, [0, 0.045 * fpw / fph])
            }
            // (10 Dec, 16mm, self-test) the mist lifted a plain grey card by 0.30 of a stop: it added light, where a mist
            // filter only moves it. On a 16mm reference table the mist is now worked as light: the picture as light (lights
            // above white counted as brighter, web_glin.msl) is spread wide, and a share of the light is swapped for it.
            let mistLight = s.diffAmt > 0 && ref16On && gpu.has("glin")
            var mistTex = DB.tex
            if mistLight {
                let LG = gpu.target("DLg", dw, dh, true), LA = gpu.target("DLa", dw, dh, true), LB = gpu.target("DLb", dw, dh, true)
                gpu.bind(0, Ps.tex); _ = gpu.use("glin", ["uTex": .tex(0), "uPx": .v([1 / fpw, 1 / fph])]); gpu.draw(LG)
                blur(LG, LA, [0.0055, 0]); blur(LA, LB, [0, 0.0055 * fpw / fph])
                blur(LB, LA, [0.016, 0]); blur(LA, LB, [0, 0.016 * fpw / fph])
                mistTex = LB.tex
            } else if s.diffAmt > 0 {                   // a wide, soft copy of the picture
                blur(Ps, DA, [0.0055, 0]); blur(DA, DB, [0, 0.0055 * fpw / fph])
                blur(DB, DA, [0.016, 0]); blur(DA, DB, [0, 0.016 * fpw / fph])
            }
            gpu.bind(1, s.diffAmt > 0 ? mistTex : noiseTex); gpu.bind(4, smOn ? MB.tex : noiseTex)
            gpu.bind(6, smOn ? smudgeTex : noiseTex); gpu.bind(5, noiseTex)
            gpu.bind(0, Ps.tex)
            _ = gpu.use("fx", ["uTex": .tex(0), "uDiff": .tex(1), "uSmH": .tex(4), "uDirt": .tex(6), "uStk": .tex(5), "uAsp": .f(fpw / fph),
                               "uDf": .f(mistLight ? -s.diffAmt : s.diffAmt), "uSm": .f(s.smAmt), "uSmK": .v([Self.smHaze, Self.smStreak])])
            gpu.draw(PX)
            Ps = PX
        }
        // (10 Dec, 16mm step 6: sharpness) Kodak's own curve for Vision3 500T (data sheet H-1-5219, green): full sharpness to
        // 20 lines a millimetre, about 85% at 37, 60% at 50, a third at 75. On a 16mm frame those are bars 8, 4, 3 and 2 dots
        // wide: the film alone is sharp. What softens 16mm is the whole chain, a lens and a scan as well; the reference's
        // own render of the chart gives 89%, 51%, 43%, 26% and 13% for bars 16, 8, 6, 4 and 3 dots wide, and a fair lens and
        // scan worked out by hand give about the same. The phone's chart read 100%, 91%, 79%, 64%, 56%. The gap is closed
        // with two blurs before the film sees the picture: three quarters of it 0.8 of a dot wide (lens and film), a
        // quarter 2.5 dots wide (light scattered in the film), sizes on the 1152-dot picture.
        // Second round, same day: the chart's patch edges showed that blur had gone too far (soft even where the
        // reference is crisp) while black-and-white bars were still too sharp. The reference spreads light, not screen
        // values: bright bleeds into dark far more than dark into bright. So the spread is now done on the picture as
        // light: three quarters left as it is, a quarter spread 2.2 dots wide (on the 1152-dot picture). Worked out on the
        // chart beforehand: bars 75/48/41/20/9 against the reference's 71/41/34/21/10, edges within a tenth.
        // (10 Dec, glow round lights) the same pass now carries the glow. A spot at the very top of the camera's range is
        // taken as a light brighter than white (4 times by day, 16 in a dark room), and the light is spread a little
        // further in two faint warm tails. On the chart the lights are left at white unless the self-test asks (chartGlow).
        if splitNow.x > 0.5, Self.splitScatter, abScat, gpu.has("s16lin"), gpu.has("fspread") {
            // (15 Dec, rebuild 2; Pulkit's blind test: "they the same to me", "yes") a split film: light spreading inside the
            // film, from Kodak's own measured sharpness curves (web_fspread.msl, filmSpread), in place of the copied model and
            // of the hand-tuned softness and guessed lamp glow below. Both widths are fixed on the film, in micrometres.
            // When even the wider spread is under one dot of this picture (the live picture: a dot of Super 8 or 16mm is
            // 8-9 micrometres, the spread 5-7), the dot already gathers that light (the shrink step averages all the light
            // under each dot), so nothing is done: no work, no heat. Full-size photos (a dot of 2.5-4.5 micrometres) get it.
            let camS = UserDefaults.standard.string(forKey: "cam") ?? ""
            let frameS: Float = camS == "super8" ? 5.79 : (camS == "16mm" ? 10.26 : 21.95)
            let hdrS = hdrIn && !Self.chartClean
            let sp = Self.filmSpread[Self.r16Name(Films.pairB[s.stock] ?? s.stock)] ?? Self.filmSpread["P400"]!
            let umPx = frameS * 1000 / Float(max(pw, ph))
            if sp.s2 / umPx >= 1 {
                let SC = gpu.target("S16o", pw, ph)
                let LA = gpu.target("FSa", pw, ph, true), LT = gpu.target("FSt", pw, ph, true)
                let LB = gpu.target("FSb", pw, ph, true), LC = gpu.target("FSc", pw, ph, true)
                gpu.bind(0, Ps.tex); _ = gpu.use("s16lin", ["uTex": .tex(0), "uK": .f(hdrS ? -1 : 0)]); gpu.draw(LA)
                let d1 = sp.s1 / umPx / 1.69, d2 = sp.s2 / umPx / 1.69
                blur(LA, LT, [d1 / Float(pw), 0]); blur(LT, LB, [0, d1 / Float(ph)])
                blur(LA, LT, [d2 / Float(pw), 0]); blur(LT, LC, [0, d2 / Float(ph)])
                gpu.bind(0, Ps.tex); gpu.bind(1, LB.tex); gpu.bind(2, LC.tex)
                _ = gpu.use("fspread", ["uA": .tex(0), "uB": .tex(1), "uC": .tex(2), "uW1": .v([sp.w1.x, sp.w1.y, sp.w1.z, hdrS ? 1 : 0]), "uW2": .v([sp.w2.x, sp.w2.y, sp.w2.z, 0])]); gpu.draw(SC)
                Ps = SC
            }
            #if DEBUG
            if now - spLogT > 2000 { spLogT = now; print(String(format: "Reel8 film spread: %@ %.1f um a dot, wide spread %.2f dots: %@", s.stock, umPx, sp.s2 / umPx, sp.s2 / umPx >= 1 ? "applied" : "within the dot, skipped")) }
            #endif
        } else if ref16On, !Self.testOff.contains("s"), gpu.has("s16lin"), gpu.has("s16mix") {
            // (10 Dec, speed read on the phone: this pass took the chip from 70% to 91% busy at 24 pictures a second) the
            // light and its spreading are now made at half size; only the last step, laying them on the picture, is full size
            let hw = max(16, pw / 2), hh = max(16, ph / 2)
            let SA = gpu.target("S16ha", hw, hh, true), SB = gpu.target("S16hb", hw, hh, true), SC = gpu.target("S16o", pw, ph), asp = fpw / fph
            let TA = gpu.target("S16ta", hw, hh, true), TB = gpu.target("S16tb", hw, hh, true), TC = gpu.target("S16tc", hw, hh, true)
            // (11 Dec) Super 8's frame is 1.77 times smaller than 16mm's, so on the picture the same spread of light is
            // 1.77 times as wide
            let wide: Float = ref8On ? 10.26 / 5.79 : ref35On ? 10.26 / 21.95 : 1
            let d2: Float = 2.2 * wide / 1.69 / 1152, d3: Float = 3.93 * wide / 1.69 / 1152, d4: Float = 12.2 * wide / 1.69 / 1152
            let lo16: Float = log2(0.4), hi16: Float = log2(6.0)
            let tn: Float = max(0, min(1, (Float(filmLog) - lo16) / (hi16 - lo16)))
            let dayNow: Float = Self.testNight ? 0 : filmLog == 0 ? 1 : 1 - tn * tn * (3 - 2 * tn)   // (11 Dec) testNight: the self-test's dark room
            // (11 Dec, Pulkit's daytime clips: hazy skies came out as a flat pale sheet, "highlights wash off", which they did
            // not the night before) by day the whole near-white sky was taken as a light 4 times white and spread, and then
            // burned to the film's top. By day nothing is guessed now (1 times: a sky keeps its tone); in a dark room a spot
            // at the top is still a lamp, up to 16 times. Try 3 of 3.
            // (11 Dec 19:25, Pulkit's floor lamp in a dark room: a huge flat white blob with a wide glow, on 8mm, 16mm and 35mm;
            // his iPhone's own video shows a plain tube light) a lamp was taken as 16 times white and spread: far more than
            // the film shows. Now the picture is never brightened; a lamp's light above white (lampMax, dark rooms only) only
            // feeds the warm halation round it (web_s16lin / web_s16mix). Worked out on a frame of his own iPhone video.
            let lightTimes: Float = Self.testOff.contains("o") ? 1 : pow(Self.lampMax, 1 - dayNow)   // o: the warm halo off (test)
            let over: Float = Self.chartClean ? Self.chartGlow : lightTimes - 1
            gpu.bind(0, Ps.tex); _ = gpu.use("s16lin", ["uTex": .tex(0), "uK": .f(hdrIn && !Self.chartClean ? -1 : over)]); gpu.draw(SA)
            blur(SA, SB, [d2, 0]); blur(SB, SA, [0, d2 * asp])            // SA: the light spread 2.2 dots
            blur(SA, TA, [d3, 0]); blur(TA, TB, [0, d3 * asp])            // TB: 4.5 dots, at half size
            blur(TB, TA, [d4, 0]); blur(TA, TC, [0, d4 * asp])            // TC: 13 dots
            gpu.bind(0, Ps.tex); gpu.bind(1, SA.tex); gpu.bind(2, TB.tex); gpu.bind(3, TC.tex)
            _ = gpu.use("s16mix", ["uA": .tex(0), "uB": .tex(1), "uC": .tex(2), "uD": .tex(3), "uK": .f((ref8On ? 0.40 : ref35On ? 0.12 : 0.25) + (hdrIn && !Self.chartClean ? 2 : 0))]); gpu.draw(SC)   // (11 Dec) Super 8: at a quarter its bars read 57/48/42 against the reference's 43/28/25
            Ps = SC
        }
        // (10 Dec, Pulkit: old, dirty, aged glass; "factually correct") web_glass.msl says what each part is and why
        let glassAmt = clamp01(s.lens.glass)
        if glassAmt > 0.001, let dirt = smudgeTex, gpu.has("glass"), gpu.has("glin") {
            let GX = gpu.target("GX", pw, ph), gw = max(16, pw >> 2), gh = max(16, ph >> 2), asp = fpw / fph
            // the picture as light (web_glin.msl), small, in pictures that can hold more than white
            let G0 = gpu.target("G0", gw, gh, true), GA = gpu.target("GA", gw, gh, true), GS = gpu.target("GS", gw, gh, true)
            let B1 = gpu.target("GB1", gw, gh, true), B2 = gpu.target("GB2", gw, gh, true), B3 = gpu.target("GB3", gw, gh, true), B4 = gpu.target("GB4", gw, gh, true)
            gpu.bind(0, Ps.tex); _ = gpu.use("glin", ["uTex": .tex(0), "uPx": .v([1 / fpw, 1 / fph])]); gpu.draw(G0)
            // the skirt: four blurs, each about twice as wide as the one before
            blur(G0, GA, [0.004, 0]); blur(GA, B1, [0, 0.004 * asp])
            blur(B1, GA, [0.009, 0]); blur(GA, B2, [0, 0.009 * asp])
            blur(B2, GA, [0.022, 0]); blur(GA, B3, [0, 0.022 * asp])
            blur(B3, GA, [0.05, 0]); blur(GA, B4, [0, 0.05 * asp])
            // the wiped smudge: the wipe went up to the right at 28 degrees, so the streak lies across it, at 118
            let th: Float = 118 * .pi / 180, sx = cos(th), sy = sin(th) * asp
            blur(B1, GA, [sx * 0.008, sy * 0.008]); blur(GA, GS, [sx * 0.024, sy * 0.024])
            blur(GS, GA, [sx * 0.06, sy * 0.06]); blur(GA, GS, [sx * 0.015, sy * 0.015])
            gpu.bind(0, Ps.tex); gpu.bind(1, B1.tex); gpu.bind(2, B2.tex); gpu.bind(3, B3.tex); gpu.bind(4, B4.tex); gpu.bind(5, GS.tex); gpu.bind(6, dirt)
            _ = gpu.use("glass", ["uTex": .tex(0), "uB1": .tex(1), "uB2": .tex(2), "uB3": .tex(3), "uB4": .tex(4), "uStk": .tex(5), "uDirt": .tex(6),
                                  "uAmt": .f(glassAmt), "uAsp": .f(asp)])
            gpu.draw(GX)
            Ps = GX
        }
        // (4 Dec) the softening is a share of the frame's width, so on the Sharp frame it grew with it and blurred away
        // most of what Sharp had gained (Pulkit: "i am not seeing any difference"). On Sharp it is cut to under a third.
        let sharpK: Float = min(pw, ph) > 600 ? 0.3 : 1
        let sharpK2: Float = min(pw, ph) > 600 ? 0.5 : 1
        let T1 = gpu.target("T1", pw, ph), PB = gpu.target("PB", pw, ph), so = (splitNow.x > 0.5 && Self.splitScatter) ? 0 : WebData.s8Soft * fpw / 600 * sharpK   // (14 Dec) a split film's softness is its own scatter (web_scat.msl)
        blur(Ps, T1, [so / fpw, 0]); blur(T1, PB, [0, so / fph])
        // pass 3: glow from the bright parts only
        // (4 Dec, Pulkit: "please retune" for Sharp) Bloom and halation are soft, wide layers, tuned on the Film frame. On the
        // Sharp frame the same blurs had to reach twice as many dots with the same few samples, so a small lamp could
        // show a row of faint copies instead of a smooth glow, and the chip did four times the work. On Sharp the glow
        // now starts from a half-size copy of the picture, so it is worked out at the Film frame's size: the same glow
        // on both, and less heat. The picture itself stays sharp.
        var Pg = Ps, gpw = pw, gph = ph
        if min(pw, ph) > 600 {
            gpw = pw >> 1; gph = ph >> 1
            let PH = gpu.target("PH", gpw, gph)
            blur(Ps, PH, [0, 0])
            Pg = PH
        }
        let gw = max(16, gpw >> 1), gh = max(16, gph >> 1), fgw = Float(gw), fgh = Float(gh)
        let A = gpu.target("GA", gw, gh), B = gpu.target("GB", gw, gh), hs = WebData.s8Halo * fgw / 300
        blur(Pg, A, [hs / fgw, 0], 0.38); blur(A, B, [0, hs / fgh])
        // (8 Dec) the star filter's rays, at the glow's size, from the half-size picture
        let starAmt = clamp01(s.lens.star)
        var starTex: MTLTexture? = nil
        if starAmt > 0, gpu.has("star") {
            // (15 Dec, Pulkit: "the steps are visible") each of the four lines in two passes (web_star.msl): bright points one
            // pixel apart, then eight apart over that, added into the running total; no gaps anywhere along a ray
            let T1 = gpu.target("ST1", gw, gh, true), SA = gpu.target("STA", gw, gh, true), SB = gpu.target("STB", gw, gh, true)
            // (15 Dec) the grid: fine lines throw the light farther (longer rays, wider colours), coarse ones less; medium as before.
            // The second pass's taps spread with it, so the longest rays are still drawn to their tails
            let gridScale: Float = [1.5, 1.0, 0.65][min(max(s.lens.starGrid, 0), 2)]
            let L = 0.25 * fgh * gridScale, step2: Float = (8 * gridScale).rounded()
            var accT: WebGPU.Target? = nil
            for k in 0..<4 {
                let ang = Float(0.42) + Float(k) * .pi / 4
                gpu.bind(0, Pg.tex); gpu.bind(1, noiseTex)
                _ = gpu.use("star", ["uTex": .tex(0), "uAcc": .tex(1), "uRay": .v([0, 1]), "uAspect": .f(L), "uAng": .f(ang)])
                gpu.draw(T1)
                let out = (k % 2 == 0) ? SA : SB
                gpu.bind(0, T1.tex); gpu.bind(1, accT?.tex ?? noiseTex)
                let rainbow = s.lens.starKind == 1      // (15 Dec) a diffraction grating: the second pass gives each distance its colours
                _ = gpu.use("star", ["uTex": .tex(0), "uAcc": .tex(1), "uRay": .v([(accT == nil ? 2 : 1) + (rainbow ? 2 : 0), step2]), "uAspect": .f(L), "uAng": .f(ang)])
                gpu.draw(out)
                accT = out
            }
            starTex = accT?.tex
        }
        // pass 3b: halation, from the film's own optics
        let H0 = WebData.halo
        let halReach: Float = s.halAmt <= 1 ? 1 : 1 + (s.halAmt - 1) * 0.7
        let halAmt: Float = s.halAmt <= 1 ? s.halAmt : 1 + (s.halAmt - 1) * 0.55
        // (12 Dec, heat: Pulkit "yes to all") the film picture uses this glow map only for the halation slider's red edge (times
        // uHal) and the highlight shoulder (uShoulder). With both at 0 (every real film on 16mm with Halation at 0, the default)
        // the map was worked out every frame (about 30 blur steps, a third of the chip's work) and multiplied by nothing.
        // It is now skipped then, and the map is left clear; the picture is the same.
        // (15 Dec, Pulkit's blind test: "B is 2% better"; "yes to both") real films: halation from the film's own optics
        // (web_hring.msl), in place of the copied model; the old hot-light glow stays off for them
        let ringName = Self.r16Name(Films.pairB[s.stock] ?? s.stock)
        let sfHal = Self.sfHalation && ref16On && !lutAlone && Self.ringFilms.contains(ringName)
        #if DEBUG
        if !sfHal, now - sfLogT > 2000 { sfLogT = now; print("Reel8 halation OFF: stock \(s.stock) real \(ref16On) lutAlone \(lutAlone)") }
        #endif
        let uHalNow: Float = sfHal || (ref16On && (ref8On || ref35On)) ? 0 : st.hal / 3 * halAmt * (WebData.halfit[s.stock] ?? PhoneFilms.halfit[s.stock] ?? 1)
        let uShoulderNow: Float = ref16On ? 0 : WebData.lookShoulder
        let HU2 = gpu.target("HU2", gpw, gph, true)
        var sfHalTex: MTLTexture? = nil                  // (14 Dec, speed) the halation's own, half-size glow map
        sfHalNow = SIMD4<Float>(0, 0, 0, 0)
        if sfHal, gpu.has("hlin"), gpu.has("hring") {
            // The ring's width is fixed on the film itself (the base's thickness), so it is worked out from the camera's
            // frame width: the same light glows wider on Super 8 than on 35mm
            haloClear = false
            let frameMM: Float = ref8On ? 5.79 : ref35On ? 21.95 : 10.26
            // (14 Dec, speed) worked at half the glow map's size
            let hw = max(16, gpw >> 1), hh2 = max(16, gph >> 1)
            let umPerPx = frameMM * 1000 / Float(max(hw, hh2))
            let L0 = gpu.target("HL0", hw, hh2, true)
            let B1 = gpu.target("HB1", hw, hh2, true), B2 = gpu.target("HB2", hw, hh2, true)
            let HU2 = gpu.target("HU2h", hw, hh2, true)
            // the glow is made from the light the camera actually recorded, nothing guessed (14 Dec: no highlight boost); a
            // photo adds the light above white that its darker twin measured (stillOver)
            let over = stillIn ? stillOver : nil
            gpu.bind(0, Pg.tex); gpu.bind(1, over ?? Pg.tex)
            _ = gpu.use("hlin", ["uTex": .tex(0), "uOver": .tex(1), "uOverOn": .f(over != nil ? 1 : 0), "uBoost": .v([0, hdrIn && !Self.chartClean ? 1 : 0, 0, 0]), "uPx": .v([1 / Float(hw), 1 / Float(hh2)])]); gpu.draw(L0)
            // (15 Dec) the ring from the film's optics: four softened copies of the light (each from the last, so every step
            // reads a picture already smooth at its own spacing), then 64 taps round the ring
            // (15 Dec, his phone: the glow map is 520 x 722 on Super 8, so the base is 8 dots thick and the ring's far taps
            // want light softened by up to 100 dots) the four copies are spaced evenly in softness from 1.2 dots to what the
            // farthest tap needs, the wider two made at half and quarter size; each is softened in steps no wider than it is
            // already smooth, so no step skips over a lamp
            let t = Self.ringBase(Self.r16Name(Films.pairB[s.stock] ?? s.stock)) / umPerPx      // base thickness in dots
            let top = max(8, (Self.ringS.max() ?? 1) * t * 2), q = pow(top / 1.2, 1 / 3)
            let L: [Float] = [1.2, 1.2 * q, 1.2 * q * q, top]
            let w3 = max(8, hw / 2), h3 = max(8, hh2 / 2), w4 = max(8, hw / 4), h4 = max(8, hh2 / 4)
            let B3h = gpu.target("HB3h", w3, h3, true), B4 = gpu.target("HB4", w4, h4, true)
            func soften(_ a: WebGPU.Target, _ b: WebGPU.Target, from s0: Float, to s1: Float, w: Int, h: Int, scale: Float) {
                // s0, s1 in full-map dots; this map is `scale` of the full map
                var cur = s0 * scale, src = a
                let want = s1 * scale, tmp = gpu.target("HLt\(w)", w, h, true)
                while cur < want * 0.97 {
                    let step = min((want * want - cur * cur).squareRoot() / 1.69, max(0.7, cur * 0.9)), sp = step * 1.69
                    blur(src, tmp, [step / Float(w), 0]); blur(tmp, b, [0, step / Float(h)])
                    cur = (cur * cur + sp * sp).squareRoot(); src = b
                }
            }
            soften(L0, B1, from: 0, to: L[0], w: hw, h: hh2, scale: 1)
            soften(B1, B2, from: L[0], to: L[1], w: hw, h: hh2, scale: 1)
            soften(B2, B3h, from: L[1], to: L[2], w: w3, h: h3, scale: Float(w3) / Float(hw))
            soften(B3h, B4, from: L[2], to: L[3], w: w4, h: h4, scale: Float(w4) / Float(hw))
            let rr = Self.ringR.map { $0 * t }
            let ll: [Float] = Self.ringS.map { sv in
                let x = sv * t * 2      // twice the half-patch: at half it left a bumpy ring round a small bulb (hal/gpusim.py)
                if x <= L[0] { return 0 }
                for k in 0..<3 where x <= L[k + 1] { return Float(k) + log(x / L[k]) / log(L[k + 1] / L[k]) }
                return 3
            }
            gpu.bind(0, B1.tex); gpu.bind(1, B2.tex); gpu.bind(2, B3h.tex); gpu.bind(3, B4.tex)
            _ = gpu.use("hring", ["uA": .tex(0), "uB": .tex(1), "uC": .tex(2), "uD": .tex(3), "uPx": .v([1 / Float(hw), 1 / Float(hh2)]), "uR": .v(rr), "uL": .v(ll)]); gpu.draw(HU2)
            sfHalTex = HU2.tex
            // the share that comes back: the Halation slider wears the black backing away, from the film as made to none
            // at all (as CineStill washes off Vision3's rem-jet); each layer then takes its share (ringColour). Added to the
            // exposure: the light that came back is extra light, nothing is taken from where it first landed
            let worn = max(0, min(1, s.halAmt)), back = Self.ringBack.black + (Self.ringBack.none - Self.ringBack.black) * worn
            let k = Self.ringColour * back
            sfHalNow = SIMD4<Float>(3, k.x, k.y, k.z)
            #if DEBUG
            if now - sfLogT > 2000 { sfLogT = now; print(String(format: "Reel8 halation: %@ frame %.2f mm, glow map %dx%d, base %.1f dots, backing worn %.2f, returned %.3f/%.3f/%.3f, photo light above white %@", s.stock, frameMM, hw, hh2, t, s.halAmt, k.x, k.y, k.z, over != nil ? "yes" : "no")) }
            #endif
            if camGain > 0 && Self.realDay {                     // the film's eased exposure, as the other branches keep it
                let lc = log2(camGain), dtf = filmT > 0 ? min(1, (now - filmT) / 1000) : 1; filmT = now
                filmLog = filmLog == 0 ? lc : filmLog + (lc - filmLog) * (1 - exp(-dtf / 1.5))
            }
        } else if uHalNow > 0 || uShoulderNow > 0 || !Self.haloSkip {
            haloClear = false
            let HS = gpu.target("HS", gw, gh), HA = gpu.target("HA", gw, gh, true), HB = gpu.target("HB", gw, gh, true), HC = gpu.target("HC", gw, gh, true)
            let HD = gpu.target("HD", gw, gh, true), HF2 = gpu.target("HF", gw, gh, true)
            // (3 Dec, Pulkit picked E) a tight red edge on every film; neon (CineStill, no anti-halation layer) keeps the wide red glow
            // (5 Dec, after reading how spektrafilm sizes halation: a fixed width on the film itself) the red edge is the same
            // few hundredths of a millimetre on any film, so on a bigger frame it covers less of the picture. Super 8 is what the
            // width was tuned on; 16mm's frame is 1.78 times wider, so its edge is 0.56 as wide. The plastic camera's film is
            // about ten times wider: its edge would all but vanish, so it is held at 0.35 to stay smooth.
            // (10 Dec, Pulkit: "16mm and 35 look alike") 35mm's frame is 3.8 times wider than Super 8's, so its glow edge would be
            // 0.26 as wide; held at 0.35, as the plastic camera's, to stay smooth. It was drawn as wide as Super 8's.
            let camHal: Float = ["16mm": 0.56, "plastic": 0.35, "reel": 0.35][UserDefaults.standard.string(forKey: "cam") ?? ""] ?? 1
            let sig = H0["sig"]! * fgw * halReach * (s.stock == "NEON" ? 1.6 : 0.7) * camHal
            func stp(_ v: Float) -> Float { v / 1.45 }
            func blur1(_ src: WebGPU.Target, _ a: WebGPU.Target, _ b: WebGPU.Target, _ s1: Float) { blur(src, a, [s1 / fgw, 0]); blur(a, b, [0, s1 / fgh]) }
            func blur2(_ src: WebGPU.Target, _ a: WebGPU.Target, _ b: WebGPU.Target, _ s1: Float) {
                if s1 > 1.8 { let k = s1 > 3.6 ? 4 : 2, q = s1 / Float(k).squareRoot(); blur1(src, a, b, q); for _ in 1..<k { blur1(b, a, b, q) } }
                else { blur1(src, a, b, s1) }
            }
            gpu.bind(0, Pg.tex); _ = gpu.use("hsrc", ["uTex": .tex(0), "uPx": .v([1 / Float(gpw), 1 / Float(gph)])]); gpu.draw(HS)
            blur1(HS, HA, HB, sig * 2.5); blur1(HB, HA, HB, sig * 5); blur1(HB, HA, HB, sig * 9)
            blur2(HS, HA, HD, stp(sig * 2.5))
            gpu.bind(0, HS.tex); gpu.bind(1, HB.tex); gpu.bind(2, Pg.tex); gpu.bind(3, HD.tex)
            var real: [String: WebGPU.V] = ["uReal": .f(0)]
            if camGain > 0 && Self.realDay {
                let lc = log2(camGain), dtf = filmT > 0 ? min(1, (now - filmT) / 1000) : 1; filmT = now
                filmLog = filmLog == 0 ? lc : filmLog + (lc - filmLog) * (1 - exp(-dtf / 1.5))
                // day or night: bright daylight (0.4 or less, e.g. ISO 50 at 1/125 s) ... a dim room at night (6 or more, e.g. ISO 400 at 1/60 s)
                let t = max(0, min(1, (filmLog - log2(0.4)) / (log2(6.0) - log2(0.4)))), day = 1 - t * t * (3 - 2 * t)
                let ex = max(0.25, min(4, exp2(filmLog - lc)))       // the phone's quick exposure changes taken back out
                // (4 Dec, Pulkit's recording: a window's sky flipping between blue and flooded pink) the shader judged day or
                // night from how bright the picture was, and a dark room with a bright window sits right on that line, so the
                // halation jumped between its daylight strength and 30 times that. Day or night now comes from the camera's
                // true exposure, eased over a second and a half. The exposure correction stays off: it made the glow far too strong.
                real = ["uReal": .f(1), "uRealDay": .f(Float(day)), "uRealExp": .f(Self.realLight ? Float(ex) : 1)]
    #if DEBUG
                if now - realLogT > 2000, !Self.quietLog { realLogT = now; print(String(format: "Reel8 light: camera %.3f  film %.3f  day %.2f  exp %.2f", camGain, exp2(filmLog), day, ex) + (UserDefaults.standard.bool(forKey: "grainInside") ? "  grain IN" : "  grain TOP") + "  dmap \(UserDefaults.standard.integer(forKey: "grainDarkMap"))") }
                #endif
            }
            // (10 Dec, self-test) the same chart read 0.006 darker from one run to the next: the glow round bright things is
            // set by how dark the room is, as the camera sees it. For the chart it is held at daylight so runs agree.
            if Self.chartClean { real = ["uReal": .f(1), "uRealDay": .f(Self.chartDay), "uRealExp": .f(1)] }
            let hv: [String: WebGPU.V] = ["uA": .tex(0), "uB": .tex(1), "uC": .tex(2), "uD": .tex(3), "uArea": .f(H0["area"]!), "uBn": .f(H0["night"]!), "uBd": .f(H0["day"]!), "uEmax": .f(1)]
            _ = gpu.use("hotw", hv.merging(real) { $1 })
            gpu.draw(HC)
            // the hot-light map carried from frame to frame: half this frame, half the last (the web's HQT, v66)
            let HQa = gpu.target("HQa", gw, gh, true), HQb = gpu.target("HQb", gw, gh, true), hq = hqFlip ? HQa : HQb, hp = hqFlip ? HQb : HQa
            hqFlip.toggle()
            if hqN > 0 && hqSize == gw * 10000 + gh { gpu.bind(1, hp.tex) } else { gpu.bind(1, HC.tex); hqN = 0 }   // first frame: only itself (a new picture on the phone holds leftover memory, not black as on the web)
            hqSize = gw * 10000 + gh
            gpu.bind(0, HC.tex); // (4 Dec, Pulkit: "the halation was drifting on lights") at half and half the glow sat where the light WAS, and
            // trailed it whenever the camera or the light moved. Now a fifth of the last frame: enough to stop it shimmering
            _ = gpu.use("lerp", ["uA": .tex(0), "uB": .tex(1), "uK": .f(hqN > 0 ? Self.haloCarry : 0)]); gpu.draw(hq); hqN += 1
            blur2(hq, HA, HB, stp(sig)); blur2(HB, HA, HD, stp(sig * 1.732)); blur2(HD, HA, HF2, stp(sig * 2.236))
            let HE = HC; blur2(HS, HA, HE, stp(sig * 0.6))
            gpu.bind(0, HB.tex); gpu.bind(1, HD.tex); gpu.bind(2, HF2.tex); gpu.bind(3, HE.tex)
            _ = gpu.use("hmix", ["uA": .tex(0), "uB": .tex(1), "uC": .tex(2), "uD": .tex(3)]); gpu.draw(HA)
            // (5 Dec, Pulkit on halation: "looks blocky or smeared, not a soft glow") The red edge is worked out on a small
            // copy of the picture (a quarter of its width or less), where the edge is only a dot or two thick. Laid straight
            // back over the full picture, those dots showed as steps and blocks. It is now first carried up to twice that
            // size through a gentle blur, so it reaches the picture as a smooth glow. Two light passes; the look's
            // strength and colour are untouched.
            let HU1 = gpu.target("HU1", gpw, gph, true)
            blur(HA, HU1, [1 / Float(gpw), 0]); blur(HU1, HU2, [0, 1 / Float(gph)])
        } else {
            // (12 Dec 15:31, Pulkit: "as soon as I press sharp, it goes black") cleared once was not enough: a new picture
            // size (Sharp, a photo being developed) makes a new glow map, full of leftover memory, which turned the whole
            // picture black. It is cleared again whenever the glow map is a new one.
            if !haloClear || HU2.tex !== haloClearedTex { gpu.clear(HU2); haloClear = true; haloClearedTex = HU2.tex }
            hqN = 0                                               // the glow starts fresh when it is turned back on
            // the film's own eased exposure is also read by the 16mm light pass (dayNow): it keeps easing, exactly as in the block above
            if camGain > 0 && Self.realDay {
                let lc = log2(camGain), dtf = filmT > 0 ? min(1, (now - filmT) / 1000) : 1; filmT = now
                filmLog = filmLog == 0 ? lc : filmLog + (lc - filmLog) * (1 - exp(-dtf / 1.5))
            }
        }
        let HB2 = HU2
        // film movement, flare and damage that carry from frame to frame
        dyn.breath += (R() - 0.5) * 0.006; dyn.breath *= 0.94
        damage.roll(WebData.s8Dmg * s.dmgAmt); rollFilmFlare()
        let wv = WebData.s8Weave * s.weaveAmt * Self.camSteady().weave; weaveStep()   // (14 Dec) the camera's own steadiness at the slider's middle
        // aeStep: how bright the camera's picture is against what it has been lately (read back every third frame)
        if !s.ae { dyn.ae = 0; dyn.aeY = 0; dyn.aeX = 0; dyn.aeRef = 0; scanAim = 0; scanLift = 0; scanGainAim = SIMD3<Float>(1, 1, 1); scanGain = scanGainAim } else {
            if dyn.aeN % 3 == 0 {
                // Read what the chip measured three frames ago, then measure this frame for next time. The web reads it back at
                // once, but here waiting for the chip stalled every third frame (3 Dec lag); a sixth of a second later changes nothing
                // you can see, as the exposure eases over more than a second anyway.
                if aeReady {
                var px = [UInt8](repeating: 0, count: 16 * 16 * 4)
                aeTex.getBytes(&px, bytesPerRow: 64, from: MTLRegionMake2D(0, 0, 16, 16), mipmapLevel: 0)
                var sum: Double = 0
                for i in stride(from: 0, to: 1024, by: 4) { sum += pow((Double(px[i]) * 0.2126 + Double(px[i + 1]) * 0.7152 + Double(px[i + 2]) * 0.0722) / 255, 2.2) }
                let L = max(1e-4, sum / 256), dt = min(1, max(0.01, (now - dyn.aeT) / 1000)); dyn.aeT = now
                if dyn.aeRef == 0 { dyn.aeRef = Float(L) }
                let x = max(-2, min(2, log2(L / Double(dyn.aeRef))))
                dyn.aeRef *= Float(pow(L / Double(dyn.aeRef), 1 - exp(-dt / 4)))
                dyn.aeX = abs(x) < 0.15 ? 0 : Float(x)
                // (12 Dec, Pulkit: "yeah" to lab-scan brightness) a lab scanning an underexposed negative brightens the frame:
                // a dark scene (whole-frame light under 0.05) is lifted toward it, at most 2.5 stops. Daylight is untouched.
                scanAim = Float(min(2.5, max(0, log2(0.05 / L))))
                // (12 Dec 19:33) how bright the frame is, for the lab's balance (CameraModel.wbFollow): dark night frames keep
                // their warmth. The balance itself is no longer read from the frame (it changed with what was in the picture).
                var ym = 0.0
                for i in stride(from: 0, to: 1024, by: 4) {
                    ym += (pow(Double(px[i]) / 255, 2.2) * 0.2126 + pow(Double(px[i + 1]) / 255, 2.2) * 0.7152 + pow(Double(px[i + 2]) / 255, 2.2) * 0.0722)
                }
                Self.frameMean = ym / 256
                balanceStep(px, now: now)          // (16 Dec) the scene's neutral balance, a step a second when asked
                // (12 Dec 20:41, his store shot went blue: the lab took out bulb warmth the camera had already taken out) how warm
                // the camera's own picture is, along the warm-cool line, from its middle tones (lamps and black left out), with the
                // colour step this picture already got taken back off. Eased over about two seconds and only moved by a clear
                // change, so a lamp coming into the frame does not swing it.
                // (13 Dec, Pulkit: "yes", his son's red cot, yellow shirt and orange pillow read as a very warm room and the lab
                // turned the skin purple: red x0.59, blue x2.46) as a lab scanner does, the light is read from the things that
                // should be grey, not from every colour: starting where a grey object would sit (the colour step this picture
                // already got), only middle tones within 0.5 (log red/green, blue/green) of the current grey are kept, four
                // rounds. Strong colours fall out; a room's real cast is kept. If under 15% of the frame is near grey there is
                // nothing to balance by, and the lab leaves the film's own colour (as a lab with no grey in the frame would).
                var xs: [Double] = [], zs: [Double] = []
                xs.reserveCapacity(256); zs.reserveCapacity(256)
                for i in stride(from: 0, to: 1024, by: 4) {
                    let r = pow(Double(px[i]) / 255, 2.2), g = pow(Double(px[i + 1]) / 255, 2.2), b = pow(Double(px[i + 2]) / 255, 2.2)
                    let y = r * 0.2126 + g * 0.7152 + b * 0.0722
                    if y > 0.03 && y < 0.6 { xs.append(log((r + 1e-4) / (g + 1e-4))); zs.append(log((b + 1e-4) / (g + 1e-4))) }
                }
                if xs.count > 20 {
                    let w = wbMul * scanGain
                    var cx = Double(logf(w.x)), cz = Double(logf(w.z)), found = true
                    for _ in 0..<4 {
                        var sx = 0.0, sz = 0.0, n = 0.0
                        for j in 0..<xs.count where (xs[j] - cx) * (xs[j] - cx) + (zs[j] - cz) * (zs[j] - cz) < 0.25 { sx += xs[j]; sz += zs[j]; n += 1 }
                        if n < max(20, 0.15 * Double(xs.count)) { found = false; break }
                        cx = sx / n; cz = sz / n
                    }
                    Self.camGreyFound = found
                    if found {
                        let seen = cx * 0.507 - cz * 0.862 - (Double(logf(w.x)) * 0.507 - Double(logf(w.z)) * 0.862)
                        if Self.camWarm.isNaN { Self.camWarm = seen }
                        else if abs(seen - Self.camWarm) > 0.06 { Self.camWarm += (seen - Self.camWarm) * (1 - exp(-dt / 2)) }
                    }
                }
                scanGainAim = SIMD3<Float>(1, 1, 1)
                }
                gpu.bind(0, PB.tex); _ = gpu.use("blur", ["uTex": .tex(0), "uDir": .v([0, 0]), "uThr": .f(0)])
                gpu.draw(WebGPU.Target(tex: aeTex, w: 16, h: 16, half: false))
                aeReady = true
            }
            dyn.aeN += 1
            let dt = Float(min(0.25, max(0.005, (now - dyn.aeF) / 1000))); dyn.aeF = now
            scanLift += (scanAim - scanLift) * (1 - exp(-dt / 1.0))       // eased over about a second
            scanGain += (scanGainAim - scanGain) * (1 - exp(-dt / 1.5))
            let x = dyn.aeX, y = dyn.aeY
            if x > 0 {
                // (11 Dec, Pulkit: "point the camera to light > highlight rolls off" - it blew up first, then toned down)
                // the picture got brighter than it has been lately (a light came into view): it is held at the old
                // brightness at once, and eases up to the new one as the meter catches up (about four seconds), so a light
                // rolls off from the start instead of flashing white. Getting darker keeps the old slow settle.
                dyn.aeY = 0
                dyn.ae = max(-1.5, -x)
            } else {
                dyn.aeY = (x * y >= 0 && abs(x) > abs(y)) ? y + (x - y) * 0.6 : y * exp(-dt / 1.1)
                if abs(dyn.aeY) < 0.01 { dyn.aeY = 0 }
                dyn.ae = max(-1.5, min(1.5, dyn.aeY - x))
            }
        }
        // (timing, 3 Dec: everything before the film pass in its own batch, so the two can be measured apart)
        cb.addCompletedHandler { [weak self] c in self?.perfPre += (c.gpuEndTime - c.gpuStartTime) * 1000; FilmRenderer.addSpan(c) }
        cb.commit()
        guard let nb = queue.makeCommandBuffer() else { return }
        cb = nb; gpu.cb = nb
        // the film itself
        gpu.bind(0, PB.tex); gpu.bind(1, B.tex); gpu.bind(7, sfHalTex ?? HB2.tex); gpu.bind(2, noiseTex); gpu.bind(3, dustTex); gpu.bind(4, noiseTex)
        gpu.bind(11, filmTex ?? noiseTex)   // (14 Dec) the split film's film table
        gpu.bind(12, grainVTex ?? noiseTex)   // (14 Dec) the split film's grain table
        gpu.bind(5, lt ?? noiseTex); gpu.bind(6, grainTex); gpu.bind(8, gateTex ?? noiseTex); gpu.bind(9, starTex ?? noiseTex); gpu.bind(10, grain16Tex ?? noiseTex)
        let GM = Self.GM, gpx = Float(min(W, H)) / 1080
        let stG = st.grain * WebData.s8GrainMul
        let D = damage
        var U = [String: WebGPU.V]()
        U["uCon"] = .f(s.con)
        U["uP"] = .tex(0)
        U["uGlow"] = .tex(1)
        U["uHalo"] = .tex(7)
        U["uHalK"] = .f(H0["k"]!)
        U["uHalCore"] = .f(H0["core"]!)
        U["uHalNear"] = .f(H0["near"]!)
        U["uHalE"] = .f(1)
        U["uShoulder"] = .f(uShoulderNow)
        U["uNoise"] = .tex(2)
        U["uGate"] = .tex(8)
        U["uDustTex"] = .tex(3)
        U["uFlare"] = .tex(4)
        U["uFl"] = .f(0)
        U["uLk"] = .v(FLR.LK)
        U["uLk2"] = .v(FLR.LK2)
        U["uLkWb"] = .v(lt != nil ? f : st.wb)
        U["uFlash"] = .f(FLR.mul)
        U["uLut"] = .tex(5)
        U["uFilmT"] = .tex(11); U["uGrainV"] = .tex(12); U["uLab14"] = .v([splitNow.x, splitNow.y, splitNow.z, splitNow.w]); U["uLab16"] = .v([printShift[0], printShift[1], printShift[2], abFilm])   // (14 Dec) split film
        U["uLutOn"] = .f(lt != nil ? 1 : 0)
        U["uGrainTex"] = .tex(6)
        U["uGm"] = .f(2)
        U["uGk"] = .f(GM.k)
        U["uGrho"] = .f(GM.rho)
        U["uGskew"] = .f(GM.skew)
        U["uGrot"] = .v(Self.ROT[Int(R() * 8) & 7])
        // (4 Dec) the grain nudges where the picture is read, so edges are a hair ragged, as on film. It did so at full
        // strength even with the grain slider right down (Pulkit: "when i take the grain out, i get weird distorted edges"),
        // and on the Sharp frame the raggedness shows plainly. Now it follows the grain slider, and Sharp gets half of it.
        let jitK = min(1, s.grainAmt) * sharpK2
        U["uJit"] = .v([GM.jit * stG * 10.64 * gpx / Float(W) * jitK, GM.jit * stG * 10.64 * gpx / Float(H) * jitK])
        U["uDp"] = .v(D.dp)
        U["uDq"] = .v(D.dq)
        U["uSc"] = .v(D.sc)
        U["uSd"] = .v(D.sd)
        U["uHr"] = .v(D.hr)
        U["uHq"] = .v(D.hq)
        U["uHp"] = .v(D.hp)
        U["uDsz"] = .f(WebData.s8Dsz)
        U["uOut"] = .v([Float(W), Float(H)])
        U["uWeave"] = .v([WV.x * wv, WV.y * wv])
        U["uOff1"] = .v(off1)
        U["uOff2"] = .v(off2)
        U["uWb"] = .v(lt != nil ? f : [st.wb[0] * f[0], st.wb[1] * f[1], st.wb[2] * f[2]])
        U["uBlack"] = .v(st.black)
        U["uWhite"] = .v(st.white)
        U["uSeed"] = .f(seed)
        U["uEv"] = .f(s.ev + (calmNow < 0 ? min(dyn.ae, calmNow) : dyn.ae) + Self.evBase + labEvFrame)   // (12 Dec 21:39) the lab's night brightening goes with the lab: off. His favourite evening Portra shots were taken before it, dark and moody   // (11 Dec) the calm darkening and the slow exposure: the stronger, not both
        U["uSat"] = .f(st.sat)
        U["uK"] = .f(st.k)
        U["uGain"] = .f(st.gain)
        U["uOff"] = .f(st.off)
        U["uGam"] = .v(st.gam)
        U["uSh"] = .f(st.sh)
        U["uKc"] = .v(st.kc)
        U["uHd"] = .f(st.hd)
        U["uTone"] = .v(st.tone)
        U["uVexp"] = .f(WebData.s8Vexp)
        let lb = s.lab, stops = realPush ? 1 : lb.push * 2
        // (10 Dec, Pulkit: "16mm and 35 look alike") the same film enlarged 2.13 times as much shows stronger grain, not only
        // bigger: 1.5 times 35mm's here (the full 2.13 only where every speck is smaller than a dot of the picture)
        // (10 Dec, Pulkit: "read papers online and try and bring our 16mm and 35mm looks as close to real as possible")
        // Kodak's data sheet for Vision3 500T gives its grain as about 0.005 in density through a 48 micrometre round
        // window. Selwyn's law: seen through a smaller window, grain grows with one over the window's width. One dot of our
        // picture is 14 micrometres of a 35mm frame (22 mm across 1536 dots) and 6.7 of a 16mm frame. That makes 0.015 and
        // 0.032 on screen at mid grey: 0.7 and 1.5 of what this number gave before, and 16mm is 2.13 times 35mm, the
        // ratio of the two frames. Slower films are finer in the same proportion (each film's own grain number).
        // (10 Dec, Pulkit on 8mm: "its too intense, actually make the default 25%") 8mm's grain is a quarter of what it was.
        // (10 Dec, Pulkit: "revert the grain state pls") back to how it was before these numbers: 8mm and 35mm at the film's
        // full amount, 16mm at 1.5 (it was: 16mm 1.5, 35mm 0.7, 8mm 0.25)
        // (10 Dec, Pulkit: "first we make 16 mm as real as possible... every step has a clear metric") 16mm grain, step 1,
        // measured against spektrafilm's own render of Vision3 500T on 2383 print at a 16mm frame (10.26 mm across 1536 dots),
        // at mid grey: red 0.049, green 0.032, blue 0.050, brightness 0.029; red and green 32% alike; neighbouring dots 41%
        // alike. Ours now: 0.048, 0.032, 0.047, 0.029; 32%; 41% (worked out from the grain picture, not yet seen on the phone).
        // (step 4, third chart) 1.36: with the tones right, mid-tone grain read about 8% over
        // (10 Dec) each film's grain on 16mm against the reference's own render of the chart (mid grey: 500T 0.0286, 250D
        // 0.0288, 200T 0.0250, Verita 0.0235, Ektar 0.0253). The film kept as "50D" is shown as Vision3 250D and carried
        // 50D's fine grain: 0.0175 on the phone, so it is raised; 200T a touch.
        let grain16: Float = (ref8On ? 1.42 * 0.90 : ref35On ? 1.42 * 0.467 : (["16mm": 1.42][UserDefaults.standard.string(forKey: "cam") ?? ""] ?? 1)) * (ref16On ? (["V50D": 1.44, "50D": 1.65, "200T": 1.04, "P400": 0.76, "GOLD": 0.755, "400H": 0.755, "K64": 0.80, "100D": 0.82, "VELVIA": 0.63,
            // (11 Dec, four more films with their own 16mm tables) not yet read against their reference: set from Portra 400's
            // 0.76 by each film's own grain against Portra 400's (Films.grain), and Velvia's 0.63 for the slide film
            "C200": 0.72, "X400": 0.755, "P160": 0.55, "P800": 0.86, "PROVIA": 0.60, "ZEST": 0.80, "SAGE": 0.78][Films.pairB[s.stock] ?? s.stock] ?? 1) : 1)   // the six added films: mid-grey grain against their own reference (400H not yet read)
        U["uGrain"] = .f(stG * s.grainAmt * grain16 * max(0.4, 1 + 0.25 * stops) * (1 + 0.7 * lb.age))   // pushed film is grainier, pulled finer; old film grainier
        U["uLab"] = .v([realPush ? 0 : stops, lb.age, lb.cross, lb.bypass])
        U["uLab2"] = .v([lb.punch, lb.rolloff, lb.border && gateTex != nil ? 1 : 0, seed])        // the third is the film frame (4 Dec, rebuilt soft)
        // (4 Dec) on the Sharp frame the outline and the smear were measured in its smaller dots, so both came out about half
        // as wide as on Film. They now grow with the frame, and look the same on both.
        let labK = max(1, Float(min(pw, ph)) / 520)
        U["uLab4"] = .v([max(0, min(1, lb.edge)) * 3.5, 2.5 * labK, max(0, min(1, lb.smear)), labK])   // VHS edge outline and colour smear
        // (8 Dec) skin guard: in the two cool looks a face in shade may go cool, never violet (web_film.msl)
        // (8 Dec, 16mm measured: no grain left on white walls, and the gate's border as thick as Super 8's on a frame 1.8x as
        // wide) y: grain kept in the bright parts, z: the gate's border drawn thinner, both for 16mm only
        let is16 = UserDefaults.standard.string(forKey: "cam") == "16mm"
        // (8 Dec) star filter; rainbow streak: stays in one place (Pulkit: sliding across the screen looked weird) and
        // slowly brightens and dims over 12 s, never fully gone; a photo gets it at full strength
        let prism: Float = 0 * clamp01(s.lens.prism)      // (10 Dec, Pulkit: "remove the prism filter") never drawn now
        let prPh = Float((CACurrentMediaTime() / 12).truncatingRemainder(dividingBy: 1))
        lock.lock(); let forPhoto = photoWanted != nil; lock.unlock()
        let env: Float = forPhoto ? 1 : 0.65 + 0.35 * sin(2 * Float.pi * prPh)
        U["uStar"] = .tex(9)
        U["uLab6"] = .v([starAmt, prism * env, -0.35, -1.05])
        // (8 Dec) 16mm grain from real 16mm scans (tools/make_grain16.py): strength 0.405 x 0.210 as the scans at 50% grey,
        // x 0.88 for what a 1152-dot picture keeps of it; the grain slider and pushing scale it; the picture made for a
        // 1152-dot short side, so other sizes read it at their own scale
        // (10 Dec, Pulkit picked "Both") grain type: 0 the film's own, 1 fine (small, mostly grey), 2 chunky (big, coloured),
        // 3 the 16mm scan grain on any camera. Grain size: the slider, half as big ... twice as big, on top of the type.
        let gKind = Lab.grains.indices.contains(s.lab.grainKind) ? s.lab.grainKind : 0, gSize = exp2(max(-1, min(1, s.lab.grainSize))) * (gKind == 1 ? 0.65 : gKind == 2 ? 1.6 : 1)
        // (10 Dec, his second blind test) grain in the dark areas, on one of the screen's two letters (which one is drawn once
        // and kept, "grainDarkMap"): Super 8 gets the most, as its film was reversal film; the others a little over half.
        // Carried in uLab7.w's hundreds, in tenths (web_film.msl).
        let udG = UserDefaults.standard
        // (10 Dec, Pulkit, blind: "I am inclined towards b grain") B was the letter without the dark grain, so it stays off.
        // "grainDark" turns it on (nothing in the app sets it yet): kept for a shadow-grain setting, should he want one.
        let darkOn = udG.bool(forKey: "grainInside") && udG.bool(forKey: "grainDark")
        let darkGrain: Float = darkOn ? (UserDefaults.standard.string(forKey: "cam") == "super8" ? 1100 : 600) : 0
        // (10 Dec) the 16mm camera no longer uses the scan picture for its grain (see camGs below)
        let g16On = gKind == 3 && grain16Tex != nil
        U["uGrain16"] = .tex(10)
        // (8 Dec, Pulkit: "too strong, looks digital") the grain now lives on the film frame (900 dots on its short side),
        // so it is enlarged and softened with the picture rather than lying sharp on top; and at 0.55 of the scans' strength
        // (about half what showed on the phone), as graded 16mm reaches a screen
        U["uLab7"] = .v([g16On ? 1 : 0, 0.405 * 0.210 * 0.55 * s.grainAmt * max(0.4, 1 + 0.25 * stops),
                         Float(min(pw, ph)) / Float(max(1, min(W, H))) / gSize,
                         // (10 Dec, Pulkit's blind test) w: grain inside the film, 0 off; 5.08 gives the strength of the grain
                         // laid on top at mid grey. Which of the screen's A and B it is, is drawn once and kept ("grainABmap").
                         (UserDefaults.standard.bool(forKey: "grainInside") ? 5.08 : 0) + darkGrain])
        // (14 Dec, task #49) a split film with its own grain: the older grains (laid on the picture, and the scanned 16mm grain)
        // are off, so there is one grain, the negative's
        if splitNow.z > 0 { U["uGrain"] = .f(0); U["uLab7"] = .v([0, 0, 0, 0]) }
        // (8 Dec, Pulkit's 16mm references) w: 16mm's grade (muted colour, milky blacks, soft creamy whites, web_film.msl)
        // (10 Dec, 16mm step 2, from Pulkit's test chart off the phone against the reference) the 16mm grade (w) is switched
        // off: it lifted black to 0.12 where the film on cinema print gives 0.01, tinted the darks blue-green and muted the
        // colours (24 colour patches off by 0.155 on average). 16mm now shows the film and print as they are, as 35mm does.
        U["uLab5"] = .v([["200T", "NOCTAR"].contains(s.stock) ? 1 : 0, (is16 || ref8On || ref35On) ? 0.4 : 0, is16 ? 0.6 : 1, ref16On ? ((Self.slides16.contains(Films.pairB[s.stock] ?? s.stock) ? 4 : 3) + (Self.chartClean ? 0.5 : hdrIn ? 0.25 : 0)) : 0])   // 3 negative, 4 slide film; +0.5 on the self-test's chart   // (10 Dec, step 3) 2: the reference's own tones (web_film.msl); 1 was the old grade   // (8 Dec) the shipped looks keep their own colour
        // (8 Dec, Pulkit: "16mm has coloured grain?") 16mm's grain mostly grey (85% in brightness, against 15% for the rest)
        // and a third bigger and softer, as in his references
        // (10 Dec, Pulkit: "activate 16mm, but get the grains right. attached a 35mm grain") one grain for the three film
        // cameras, sized by the film's width. His 35mm clip measured: grey only, each speck about one dot of a 1080 picture
        // (neighbouring dots 21% alike). Ours reaches that at 0.35 of Super 8's size (25% alike). A 16mm frame is enlarged
        // 2.13 times as much as 35mm (10.3 mm against 21.95 mm wide), so its grain is 2.13 times 35mm's: 0.75 of Super 8's.
        // Super 8 stays as he chose it. 16mm and 35mm grain is mostly grey, as his clip and his 16mm references.
        let camGrain = UserDefaults.standard.string(forKey: "cam") ?? ""
        let camGs: Float = ref35On ? 0.54 : camGrain == "reel" ? 0.35 : (is16 || ref8On) ? 0.54 : 1      // (step 6: 44% at 0.68, the reference 41%) (10 Dec, step 3: at 0.80 it read 56%) (step 2) 16mm: on the phone's chart neighbouring dots were 19% alike at 0.52, against the reference's 40%
        U["uGrho"] = .f(gKind == 1 ? 0.85 : gKind == 2 ? GM.rho * 0.6 : (is16 || ref8On || ref35On) ? 0.30 : camGrain == "reel" ? 0.85 : GM.rho)
        U["uGs"] = .f(GM.gs * gpx * camGs * gSize)
        U["uLab11"] = .v([s.lab.hi, s.lab.sh, s.lab.wh, s.lab.bl]); U["uLab12"] = .v([s.lab.sat, s.lab.vib, s.lab.flash, 0])
        U["uLab13"] = .v([sfHalNow.x, sfHalNow.y, sfHalNow.z, sfHalNow.w])   // (15 Dec) halation (pass 3b)   // (13 Dec) the scan's tone and colour
        U["uLab9"] = .v([s.lab.shHue, s.lab.shAmt, s.lab.liHue, s.lab.liAmt])     // (11 Dec) shadow colour, light colour
        // (11 Dec) Kodak VISION3 (50D, 250D, 200T, 500T): less grain in the shadows, as Kodak's data sheets say
        U["uLab10"] = .v([["V50D", "50D", "200T", "500T"].contains(Films.pairB[s.stock] ?? s.stock) ? 1 : 0, 0, 0, 0])
        U["uLab8"] = .v([0, 0.14, 0.88, 0.8])      // (8 Dec, Pulkit: "one before") the Super 8 finish is off; set x to isS8 ? 1 : 0 to bring it back
        // (10 Dec) on a 16mm reference table the glow round lights is made as light before the film (the S16 pass above),
        // fitted to the reference; the older glow laid on top of it made it about four times too strong, so it rests there
        // (11 Dec, Pulkit: "on 16mm vision3 250d halation isn't turning on") on the real-film tables the Halation slider was
        // cut off here, so it did nothing. The tables' own soft glow stays as it is; the slider now adds the red edge (the
        // one Pulkit picked, "E") on top, from nothing at 0. By day it is the halation's own daylight strength, as on any film.
        U["uHal"] = .f(uHalNow)   // (11 Dec 19:15, Pulkit: 8mm highlights "blow to flat white", "colour drains") the slider glow is for 16mm; real films on 8mm and 35mm have none, as before
        U["uBloom"] = .f(st.bloom * WebData.lookBloom * s.bloomAmt)
        U["uLift"] = .f(ref16On ? 0 : st.bw > 0 ? WebData.lookLift * 0.6 : WebData.lookLift)
        U["uBw"] = .f(st.bw)
        // (11 Dec, Pulkit: "8mm - okay to all": frame flicker) a Super 8 camera's motor is not crystal-held, so each frame's
        // exposure differs a little: on 8mm each frame now varies by up to about 4% (was 1.5%, measured at 0.012 of a stop,
        // too steady to see). The Flicker slider still scales it; other cameras are as they were.
        let perFrame: Float = 0.03   // (11 Dec 19:15, Pulkit: 8mm bright parts "pulse or flicker") back to 0.03 on 8mm too
        U["uFlicker"] = .f(1 + ((R() - 0.5) * perFrame + dyn.breath) * s.breathAmt * Self.camSteady().flicker)
        // the film frame sits a hair differently on each frame, as film does in its gate; still while the wobble is right down
        let shake: Float = lb.border && s.weaveAmt > 0 ? 0.0012 : 0
        // x: the time, for the frame's hair and fluff to stir slowly; y: which way round the frame's picture sits
        U["uLab3"] = .v([Float(fmod(CACurrentMediaTime(), 600)), gateTurn, (R() - 0.5) * shake, (R() - 0.5) * shake])
        let gm = geo(s)
        U["uOver"] = .f(0)
        U["uSide"] = .f(0)
        U["uFmt"] = .f(0)
        U["uVig"] = .f(min(0.98, WebData.s8Vig * s.vigAmt))
        U["uCa"] = .f(Self.chartClean ? 0 : WebData.s8Ca)      // (10 Dec) the lens's red and blue edges (Super 8's amount on every camera) are held off the chart: they read as a red glow
        U["uCorner"] = .f(WebData.s8Corner)
        U["uT"] = .f(gm.t)
        U["uE"] = .f(gm.e)
        U["uM0"] = .v(ch.m0)
        U["uM1"] = .v(ch.m1)
        U["uM2"] = .v(ch.m2)
        U["uShT"] = .v(ch.shT)
        U["uHiT"] = .v(ch.hiT)
        U["uCh"] = .v(ch.ch)
        // (14 Dec, Pulkit: "yes please", task #44) DIR couplers across the picture, for a split film (tools/sf/mk_dir.py): the
        // inhibitor each spot releases (web_dirc.msl, from the same light the film step reads), spread as spektrafilm spreads it
        // (Gaussian 20 um; 6% of an exponential 200 um tail, two Gaussians, worked at an eighth of the size), less the spot's
        // own (web_dirx.msl). The film step takes it off the negative (web_film.msl, uLab15). Sizes are fixed on the film.
        var dirOn: Float = 0, dirK: Float = 0
        if Self.splitDir, abDir, splitNow.x > 0.5, let dd = Self.splitInfo[splitName], let d0T = table("s16d_\(splitName)"),
           let slT = table("s16k_\(splitName)"), gpu.has("dirc"), gpu.has("dirx") {
            func fv(_ k: String) -> [Float] { if case .f(let x)? = U[k] { return [x] }; if case .v(let a)? = U[k] { return a }; return [] }
            let ev = fv("uEv").first ?? 0, flk = fv("uFlicker").first ?? 1, fls = fv("uFlash").first ?? 1, wb = fv("uWb"), l5 = fv("uLab5"), l12 = fv("uLab12")
            let gk = exp2(ev) * flk * fls, wbv = wb.count >= 3 ? wb : [1, 1, 1]
            let ltTop: Float = (l5.count > 3 && (l5[3] - floor(l5[3])) > 0.2) ? 8 : 2
            let camD = UserDefaults.standard.string(forKey: "cam") ?? ""
            let frameD: Float = camD == "super8" ? 5.79 : (camD == "16mm" ? 10.26 : 21.95)
            let pxP = frameD * 1000 / Float(max(pw, ph))
            // (15 Dec, rebuild 4; Pulkit's blind test: "they both look the same") the couplers from Kodak's own sharpness
            // curves (kodakDir): each layer holds back only itself, by the edge gain the curve shows above 100%, over its reach
            let kd = Self.kodakDir[splitName.replacingOccurrences(of: "p1", with: "")]
            let M: [[Float]] = kd.map { k in [[k.m.x, 0, 0], [0, k.m.y, 0], [0, 0, k.m.z]] } ?? [[0, 0, 0], [0, 0, 0], [0, 0, 0]]
            let DC = gpu.target("DIRc", pw, ph, true), DT = gpu.target("DIRt", pw, ph, true), DG = gpu.target("DIRg", pw, ph, true)
            gpu.bind(0, PB.tex); gpu.bind(1, d0T)
            _ = gpu.use("dirc", ["uTex": .tex(0), "uD0": .tex(1), "uG": .v([gk * wbv[0], gk * wbv[1], gk * wbv[2], hdrIn && !Self.chartClean ? 1 : 0]),
                                 "uK": .v([ltTop, (l12.count > 2 ? l12[2] : 0) * 0.18, splitNow.y, dd.positive ? 1 : 0]),
                                 "uM0": .v([M[0][0], M[1][0], M[2][0], dd.dmaxC[0]]), "uM1": .v([M[0][1], M[1][1], M[2][1], dd.dmaxC[1]]), "uM2": .v([M[0][2], M[1][2], M[2][2], dd.dmaxC[2]])])
            gpu.draw(DC)
            if let k = kd {
                // the inhibitor's reach (40-100 micrometres: 5 to 12 dots of the live picture) is spread at a quarter of the
                // size, in steps no wider than the picture is already smooth; no long tail
                let w2 = max(8, pw / 2), h2 = max(8, ph / 2), w4 = max(8, pw / 4), h4 = max(8, ph / 4)
                let D2 = gpu.target("DIR2", w2, h2, true), D4 = gpu.target("DIR4", w4, h4, true), A4 = gpu.target("DIRa4", w4, h4, true), G4 = gpu.target("DIRg4", w4, h4, true)
                blur(DC, D2, [0, 0]); blur(D2, D4, [0, 0])
                let want = k.reach / (pxP * Float(pw) / Float(w4)); var cur: Float = 1.0, src = D4
                while cur < want * 0.97 {
                    let step = min((want * want - cur * cur).squareRoot() / 1.69, max(0.7, cur * 0.9)), sp = step * 1.69
                    blur(src, A4, [step / Float(w4), 0]); blur(A4, G4, [0, step / Float(h4)]); cur = (cur * cur + sp * sp).squareRoot(); src = G4
                }
                let DX = gpu.target("DIRx", pw, ph, true)
                gpu.bind(0, DC.tex); gpu.bind(1, src.tex); gpu.bind(2, src.tex); gpu.bind(3, src.tex)
                _ = gpu.use("dirx", ["uC": .tex(0), "uG": .tex(1), "uT1": .tex(2), "uT2": .tex(3), "uW": .f(0)])
                gpu.draw(DX)
                gpu.bind(13, DX.tex); gpu.bind(14, slT)
                dirOn = 1; dirK = dd.ss / splitNow.y * (dd.positive ? -1 : 1)
                gpu.bind(0, PB.tex); gpu.bind(1, B.tex); gpu.bind(2, noiseTex); gpu.bind(3, dustTex)
            } else { gpu.bind(13, noiseTex); gpu.bind(14, noiseTex) }
        } else { gpu.bind(13, noiseTex); gpu.bind(14, noiseTex) }
        U["uDirD"] = .tex(13); U["uSlope"] = .tex(14); U["uLab15"] = .v([dirOn, dirK, grainG, 0])
        #if DEBUG
        // (14 Dec, task #53, test) what each older effect is set to on this film now, to list them for Pulkit
        if Self.fxAudit, now - fxLogT > 3000 {
            fxLogT = now
            func fa(_ k: String) -> String { if case .f(let x)? = U[k] { return String(format: "%.3f", x) }; if case .v(let a)? = U[k] { return a.map { String(format: "%.3f", $0) }.joined(separator: "/") }; return "-" }
            print("Reel8 fxaudit \(s.stock) cam \(UserDefaults.standard.string(forKey: "cam") ?? "") | bloom \(fa("uBloom")) vig \(fa("uVig")) ca \(fa("uCa")) corner \(fa("uCorner")) weave \(fa("uWeave")) weaveAmt \(s.weaveAmt) flicker \(fa("uFlicker")) breath \(s.breathAmt) | dmg \(s.dmgAmt) diff \(s.diffAmt) smudge \(s.smAmt) lens bend \(s.lens.bend) fringe \(s.lens.fringe) soft \(s.lens.soft) purple \(s.lens.purple) glass \(s.lens.glass) star \(s.lens.star) | leak \(fa("uLk")) \(fa("uLk2")) flare \(fa("uFl")) gate \(fa("uLab2")) s8finish \(fa("uLab8")) shadowlight \(fa("uLab9")) | con \(fa("uCon")) lift \(fa("uLift")) shoulder \(fa("uShoulder")) hal \(fa("uHal")) m0 \(fa("uM0")) ch \(fa("uCh")) shT \(fa("uShT")) hiT \(fa("uHiT")) lab \(fa("uLab")) lab5 \(fa("uLab5")) sat \(fa("uSat")) | motionBlur \(Self.motionBlur) halAmt \(s.halAmt) grain \(fa("uGrain")) lab7 \(fa("uLab7")) lab14 \(fa("uLab14"))")
        }
        #endif
        // (7 Dec, Pulkit: new cameras) Instant's frame, a date stamp, VHS's tape lines: the film picture goes into a spare
        // picture first and the marks are laid over it on the way to the screen, so clips and photos carry them too
        let camNow = UserDefaults.standard.string(forKey: "cam") ?? ""
        let inst = camNow == "instant", tape = camNow == "vhs", dv = camNow == "minidv", stp = stamp(for: camNow)
        // (7 Dec) the user's own LUT, when one is chosen, takes the place of a look's grade: its strength, and "Flat" for LUTs
        // made for log footage
        let ud = UserDefaults.standard, lutID = (ContentView.lutsOn && !Self.chartClean) ? (ud.string(forKey: "lutNow") ?? "") : ""   // (11 Dec) the self-test's chart is read without the user's own LUT
        let lutTex = lutID.isEmpty ? nil : userLut(lutID)
        let gradeTex = (previewRecipe != nil ? nil : lutTex) ?? Vibes.grade(forRecipe: previewRecipe ?? ud.string(forKey: "recipeNow") ?? "").flatMap(grade)
        let gr: [Float] = (previewRecipe == nil && lutTex != nil) ? [1, Float(ud.object(forKey: "lutAmt") as? Double ?? 1), ud.bool(forKey: "lutFlat") ? 1 : 0, 0]
                        : gradeTex != nil ? [1, 1, 0, 0] : [0, 0, 0, 0]
        if (inst || tape || dv || stp != nil || gradeTex != nil), gpu.has("mark") {
            let mid = gpu.target("premark", W, H)
            _ = gpu.use("film", U); gpu.draw(mid)
            gpu.bind(0, mid.tex); gpu.bind(1, inst ? (paperTex ?? noiseTex) : (stp?.tex ?? noiseTex))   // instant: the paper's own texture
            gpu.bind(2, gradeTex ?? noiseTex)
            let fw = stp?.w ?? 0.4, aspect = stp?.aspect ?? 4
            let bw = Float(fw), bh = bw * Float(W) / (aspect * Float(H))
            let left = stp?.left ?? false
            // (7 Dec) where the real ones sit: film dates in the bottom right, camcorder letters bottom right (Sony) or left
            // (VHS), kept just inside the side buttons and the zoom so they show in the viewfinder too
            // (7 Dec, Pulkit's screenshot: the stamp's "7" hid behind the camera button) raised above the zoom row and the
            // corner buttons, which cover about the bottom eighth of the picture
            let box: [Float] = [left ? 0.19 : 0.83 - bw, 0.135, bw, bh]
            let now = Float(fmod(CACurrentMediaTime(), 600))
            if tape || dv {
                // (7 Dec) VHS is worked out at about the tape's own size (480 lines and a bit), then laid on the screen
                // softly: that is what tape looks like, and it keeps the ~60 looks-ups per dot cheap on the phone
                // (7 Dec, Pulkit: "minidv's quality is very high") MiniDV the same way, at its 480 lines; its letters were
                // laid over the picture by the camcorder, so they go on in the second pass, crisp
                let hv = min(H, dv ? 480 : 540), wv = max(1, W * hv / max(H, 1))
                let small = gpu.target(dv ? "dvtape" : "vhstape", wv, hv)
                _ = gpu.use("mark", ["uA": .tex(0), "uS": .tex(1), "uG": .tex(2), "uGrade": .v(gr),
                                     "uMark": .v([0, dv ? 0 : (stp?.kind ?? 0), dv ? 2 : 1, now]),
                                     "uBox": .v(box), "uRes": .v([Float(wv), Float(hv)])])
                gpu.draw(small)
                gpu.bind(0, small.tex)
                _ = gpu.use("mark", ["uA": .tex(0), "uS": .tex(1), "uG": .tex(2), "uGrade": .v([0, 0, 0, 0]),
                                     "uMark": .v([0, dv ? (stp?.kind ?? 0) : 0, 0, now]), "uBox": .v(box), "uRes": .v([Float(W), Float(H)])])
                gpu.draw(nil)
            } else {
                _ = gpu.use("mark", ["uA": .tex(0), "uS": .tex(1), "uG": .tex(2), "uGrade": .v(gr),
                                     "uMark": .v([inst ? 1 : 0, stp?.kind ?? 0, 0, now]),
                                     "uBox": .v(box), "uRes": .v([Float(W), Float(H)])])
                gpu.draw(nil)
            }
        } else {
            _ = gpu.use("film", U); gpu.draw(nil)
        }
        frames += 1
        finish(cb: cb, keep: keep, time: time)
    }

    // ---------------------------------------------------------------- the finished picture: screen, clip, photo
    /// Split and Echo, drawn on the finished picture before it goes to the screen, the clip and the photo.
    private func applyStyle(_ cb: MTLCommandBuffer) {
        let st = fxStyle
        defer { fxLast = st }
        guard st != 0, let pso = fxPSO else { return }
        let now0 = CACurrentMediaTime()
        fxLock.lock()
        if let b = burnAt, now0 - b > 2.3 { burnAt = nil }
        let burnT = burnAt.map { now0 - $0 }, burnNew = burnFresh, beatT = beatAt
        burnFresh = false
        fxLock.unlock()
        if st == 5 && burnT == nil { return }                                        // burn waits for the press: nothing to draw
        var fresh = st != fxLast
        if fxHold?.width != W || fxHold?.height != H || fxOut?.width != W || fxOut?.height != H || fxHold2?.width != W || fxHold2?.height != H {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            fxHold = device.makeTexture(descriptor: d); fxOut = device.makeTexture(descriptor: d); fxHold2 = device.makeTexture(descriptor: d); fresh = true
        }
        guard let hold = fxHold, let hold2 = fxHold2, let out = fxOut else { return }
        let now = now0
        let jump = st == 4 && (beatT > beatTaken || now - fxHoldT > 0.7)           // beat: on each kick, or now and then in quiet
        if jump { beatTaken = max(beatT, beatTaken) }
        if fresh || burnNew || jump, let b = cb.makeBlitCommandEncoder() {
            b.copy(from: screen, to: hold); if fresh { b.copy(from: screen, to: hold2) }; b.endEncoding(); fxHoldT = now
        }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = out; rp.colorAttachments[0].loadAction = .dontCare; rp.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        let kick = Float(max(0, 1 - (now - beatT) / 0.35))
        var p = SIMD4<Float>(Float(st), st == 6 ? Float(now.truncatingRemainder(dividingBy: 1000)) : Float(burnT ?? -1), kick, Float(H) / Float(max(W, 1)))
        enc.setRenderPipelineState(pso)
        enc.setFragmentTexture(screen, index: 0); enc.setFragmentTexture(hold, index: 1); enc.setFragmentTexture(hold2, index: 2)
        enc.setFragmentBytes(&p, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        guard let b = cb.makeBlitCommandEncoder() else { return }
        if st == 2 { b.copy(from: out, to: hold) }                                  // echo: the trails carry on
        else if st == 3 { if now - fxHoldT > 0.08 { b.copy(from: hold, to: hold2); b.copy(from: screen, to: hold); fxHoldT = now } }   // prism: two moments a beat apart
        else if st == 1 && now - fxHoldT > 1.2 { b.copy(from: screen, to: hold); fxHoldT = now } // split: a new moment every 1.2 s
        b.copy(from: out, to: screen)
        b.endEncoding()
    }

    /// (7 Dec) the date stamp each camera prints, drawn once a minute into a small picture: its words, colours and glow.
    /// w: its width as a part of the picture's; aspect: its width over height; left: in the bottom left, else bottom right.
    /// (7 Dec) the instant frame's paper: a real paper scan, Paper001 from ambientCG (CC0), turned into a grey
    /// detail map (paper_instant.png); the frame's cream colour stays ours
    private lazy var paperTex: MTLTexture? = {
        guard let url = Bundle.main.url(forResource: "paper_instant", withExtension: "png"),
              let t = try? MTKTextureLoader(device: device).newTexture(URL: url, options: [.SRGB: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue]) else { return nil }
        gpu.register(t, .clamp)
        return t
    }()

    /// a look's colour grade table, loaded once by name (7 Dec)
    private var grades: [String: MTLTexture] = [:]
    private var userLuts: [String: MTLTexture] = [:]
    private func userLut(_ id: String) -> MTLTexture? {
        if let t = userLuts[id] { return t }
        guard let t = try? MTKTextureLoader(device: device).newTexture(URL: LutStore.file(id), options: [.SRGB: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue]) else { return nil }
        gpu.register(t, .clamp)
        userLuts[id] = t
        return t
    }
    private func grade(_ name: String) -> MTLTexture? {
        if let t = grades[name] { return t }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let t = try? MTKTextureLoader(device: device).newTexture(URL: url, options: [.SRGB: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue]) else { return nil }
        gpu.register(t, .clamp)
        grades[name] = t
        return t
    }

    private var stampCache: (key: String, tex: MTLTexture, w: Double, aspect: Float, left: Bool, kind: Float)?

    /// (7 Dec, Pulkit: "ours look digital... i want hyper realism") Each date is made the way the real camera made it.
    ///  - Disposable / point-and-shoot: a little lit number panel (seven bars per digit, slightly slanted) shone onto the
    ///    film from behind, so on the print it is orange light with a hot core and a red glow, under the film's grain,
    ///    in the bottom right. Format as those cameras: '26 12  7 (a blank where a leading 0 would be).
    ///  - MiniDV / VHS: the camcorder's own on-screen letters, a coarse 5x7 dot font, white with a black edge, recorded
    ///    into the video, so on VHS they smear and wobble with the tape. Formats from camcorder manuals (DEC 7 2026, PM 7:22).
    ///  - Instant film has no date: real instant photos were dated by hand on the strip, if at all.
    /// kind: 1 light on film, 2 camcorder letters (clean, digital tape), 3 camcorder letters on VHS.
    private func stamp(for cam: String) -> (tex: MTLTexture, w: Double, aspect: Float, left: Bool, kind: Float)? {
        guard ["disposable", "minidv", "vhs"].contains(cam) else { return nil }
        guard UserDefaults.standard.object(forKey: "dateStamp") as? Bool ?? true else { return nil }   // (7 Dec) Settings > Lab > "Date stamp"
        let now = Date(), cal = Calendar(identifier: .gregorian)
        let d = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        let mon = months[max(0, min(11, (d.month ?? 1) - 1))], h24 = d.hour ?? 0, h12 = h24 % 12 == 0 ? 12 : h24 % 12
        let pm = h24 >= 12 ? "PM" : "AM", mm = String(format: "%02d", d.minute ?? 0), ss = String(format: "%02d", d.second ?? 0)
        let lines: [String], left: Bool, w: Double, kind: Float
        switch cam {
        case "disposable":
            let yy = String(format: "%02d", (d.year ?? 2026) % 100), m = d.month ?? 1, dd = d.day ?? 1
            lines = ["'" + yy + " " + (m < 10 ? " \(m)" : "\(m)") + " " + (dd < 10 ? " \(dd)" : "\(dd)")]
            left = false; w = 0.34; kind = 1
        case "minidv":
            lines = ["\(mon) \(d.day ?? 1) \(d.year ?? 2026)", "\(h12):\(mm):\(ss) \(pm)"]
            left = false; w = 0.36; kind = 2
        default:
            lines = ["\(pm) \(h12):\(mm)", "\(mon). \(d.day ?? 1) \(d.year ?? 2026)"]
            left = true; w = 0.40; kind = 3
        }
        let key = cam + lines.joined(separator: "|")
        if let c = stampCache, c.key == key { return (c.tex, c.w, c.aspect, c.left, c.kind) }
        // (7 Dec, seen in the Simulator: "Image decoding failed") drawn into a plain 8-bit RGBA picture of our own: the
        // system's drawing picks a grey or wide-colour picture for white-only drawings, which the texture loader refuses
        func paint(_ size: CGSize, _ body: (CGContext) -> Void) -> CGImage? {
            let w = Int(ceil(size.width)), h = Int(ceil(size.height))
            guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            g.translateBy(x: 0, y: CGFloat(h)); g.scaleBy(x: 1, y: -1)     // top row first, as the shader reads it
            body(g)
            return g.makeImage()
        }
        let cgOut: CGImage?
        if kind == 1 {
            // seven-bar digits: a top, b top right, c bottom right, d bottom, e bottom left, f top left, g middle
            let segs: [Character: String] = ["0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd",
                                             "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg"]
            let u: CGFloat = 3, cw = 10 * u, ch = 18 * u, th = 2.9 * u, adv = 14 * u, pad = 8 * u
            let text = lines[0]
            let canvas = CGSize(width: ceil(CGFloat(text.count) * adv + 2 * pad), height: ceil(ch + 2 * pad))
            cgOut = paint(canvas) { g in
                g.setFillColor(UIColor.white.cgColor)
                // a bar between two points, with pointed ends, as on the lit panels
                func bar(_ a: CGPoint, _ b: CGPoint) {
                    let dx = b.x - a.x, dy = b.y - a.y, l = max(hypot(dx, dy), 0.001), ux = dx / l, uy = dy / l, nx = -uy * th / 2, ny = ux * th / 2
                    let a2 = CGPoint(x: a.x + ux * th * 0.12, y: a.y + uy * th * 0.12), b2 = CGPoint(x: b.x - ux * th * 0.12, y: b.y - uy * th * 0.12)   // (7 Dec) bars nearly meet, as on the lit panels
                    g.beginPath(); g.move(to: a2); g.addLine(to: CGPoint(x: a2.x + nx + ux * th / 2, y: a2.y + ny + uy * th / 2))
                    g.addLine(to: CGPoint(x: b2.x + nx - ux * th / 2, y: b2.y + ny - uy * th / 2)); g.addLine(to: b2)
                    g.addLine(to: CGPoint(x: b2.x - nx - ux * th / 2, y: b2.y - ny - uy * th / 2))
                    g.addLine(to: CGPoint(x: a2.x - nx + ux * th / 2, y: a2.y - ny + uy * th / 2)); g.closePath(); g.fillPath()
                }
                let slant: CGFloat = 0.12
                for (k, chr) in text.enumerated() {
                    let x0 = pad + CGFloat(k) * adv, y0 = pad
                    func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x0 + x + (ch - y) * slant, y: y0 + y) }
                    if chr == "'" { bar(P(cw * 0.55, 0), P(cw * 0.45, ch * 0.28)); continue }
                    guard let on = segs[chr] else { continue }
                    let L: [Character: (CGPoint, CGPoint)] = [
                        "a": (P(0, 0), P(cw, 0)), "b": (P(cw, 0), P(cw, ch / 2)), "c": (P(cw, ch / 2), P(cw, ch)),
                        "d": (P(0, ch), P(cw, ch)), "e": (P(0, ch / 2), P(0, ch)), "f": (P(0, 0), P(0, ch / 2)), "g": (P(0, ch / 2), P(cw, ch / 2))]
                    for c in on { if let e = L[c] { bar(e.0, e.1) } }
                }
            }
        } else {
            let font: [Character: [String]] = [
                "0": ["01110","10001","10011","10101","11001","10001","01110"], "1": ["00100","01100","00100","00100","00100","00100","01110"],
                "2": ["01110","10001","00001","00010","00100","01000","11111"], "3": ["11111","00010","00100","00010","00001","10001","01110"],
                "4": ["00010","00110","01010","10010","11111","00010","00010"], "5": ["11111","10000","11110","00001","00001","10001","01110"],
                "6": ["00110","01000","10000","11110","10001","10001","01110"], "7": ["11111","00001","00010","00100","01000","01000","01000"],
                "8": ["01110","10001","10001","01110","10001","10001","01110"], "9": ["01110","10001","10001","01111","00001","00010","01100"],
                "A": ["01110","10001","10001","11111","10001","10001","10001"], "B": ["11110","10001","10001","11110","10001","10001","11110"],
                "C": ["01110","10001","10000","10000","10000","10001","01110"], "D": ["11100","10010","10001","10001","10001","10010","11100"],
                "E": ["11111","10000","10000","11110","10000","10000","11111"], "F": ["11111","10000","10000","11110","10000","10000","10000"],
                "G": ["01110","10001","10000","10111","10001","10001","01111"], "J": ["00111","00010","00010","00010","00010","10010","01100"],
                "L": ["10000","10000","10000","10000","10000","10000","11111"], "M": ["10001","11011","10101","10101","10001","10001","10001"],
                "N": ["10001","10001","11001","10101","10011","10001","10001"], "O": ["01110","10001","10001","10001","10001","10001","01110"],
                "P": ["11110","10001","10001","11110","10000","10000","10000"], "R": ["11110","10001","10001","11110","10100","10010","10001"],
                "S": ["01111","10000","10000","01110","00001","00001","11110"], "T": ["11111","00100","00100","00100","00100","00100","00100"],
                "U": ["10001","10001","10001","10001","10001","10001","01110"], "V": ["10001","10001","10001","10001","10001","01010","00100"],
                "Y": ["10001","10001","10001","01010","00100","00100","00100"], ".": ["00000","00000","00000","00000","00000","01100","01100"],
                ":": ["00000","01100","01100","00000","01100","01100","00000"]]
            let u: CGFloat = 6, adv = 6 * u, lineH = 10 * u, pad = 2 * u
            let cols = lines.map { $0.count }.max() ?? 1
            let canvas = CGSize(width: CGFloat(cols) * adv + 2 * pad, height: CGFloat(lines.count) * lineH - 3 * u + 2 * pad)
            cgOut = paint(canvas) { g in
                for pass in 0..<2 {        // the black edge first, then the white letters
                    g.setFillColor(pass == 0 ? UIColor(white: 0, alpha: 0.85).cgColor : UIColor.white.cgColor)
                    for (li, line) in lines.enumerated() {
                        let off = left ? 0 : CGFloat(cols - line.count) * adv       // right-aligned on MiniDV, as Sony's
                        for (k, chr) in line.enumerated() {
                            guard let rows = font[chr] else { continue }
                            for (ry, row) in rows.enumerated() {
                                for (rx, bit) in row.enumerated() where bit == "1" {
                                    let r = CGRect(x: pad + off + CGFloat(k) * adv + CGFloat(rx) * u, y: pad + CGFloat(li) * lineH + CGFloat(ry) * u, width: u, height: u)
                                    g.fill(pass == 0 ? r.insetBy(dx: -u * 0.7, dy: -u * 0.7) : r)
                                }
                            }
                        }
                    }
                }
            }
        }
        guard let cg = cgOut else { return nil }
        let tex: MTLTexture
        do { tex = try MTKTextureLoader(device: device).newTexture(cgImage: cg, options: [.SRGB: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue]) }
        catch { return nil }
        gpu.register(tex, .clamp)
        let aspect = Float(cg.width) / Float(max(cg.height, 1))
        stampCache = (key, tex, w, aspect, left, kind)
        return (tex, w, aspect, left, kind)
    }

    private func finish(cb: MTLCommandBuffer, keep: (CVMetalTexture?, CVMetalTexture?), time: CMTime) {
        applyStyle(cb)
        lock.lock(); let photo = screen === fullScreen ? photoWanted : nil; if photo != nil { photoWanted = nil }; lock.unlock()
        if !quiet, let layer, let drawable = layer.nextDrawable() {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = drawable.texture; rp.colorAttachments[0].loadAction = .dontCare; rp.colorAttachments[0].storeAction = .store
            let ds = layer.drawableSize
            let da = Float(ds.width / max(ds.height, 1)), ta = Float(W) / Float(H)
            let r = shotRect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            let fill: SIMD2<Float> = da > ta ? [1, ta / da] : [da / ta, 1]
            var pp = ScreenP(shot: [Float(r.minX), Float(r.minY), Float(max(r.width, 0.001)), Float(max(r.height, 0.001))],
                             fill: [fill.x, fill.y, 0, r.width >= 0.999 && r.height >= 0.999 ? 1 : 0],   // whole frame: picture fills it
                             frame: [da, Float(12 * layer.contentsScale / max(ds.height, 1)),                // 12 pt rounded corners
                                     UserDefaults.standard.bool(forKey: "zebraOn") ? 1 : 0, Float(fmod(CACurrentMediaTime(), 60))])   // (7 Dec) bright-spot warning
            if let enc = cb.makeRenderCommandEncoder(descriptor: rp) {
                enc.setRenderPipelineState(presentPSO)
                enc.setFragmentBytes(&pp, length: MemoryLayout<ScreenP>.stride, index: 0)
                enc.setFragmentTexture(screen, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                enc.endEncoding()
            }
            cb.present(drawable)
        }
        var target0: (CVPixelBuffer, CVMetalTexture)?
        if let rec = recorder, rec.isRecording, let target = rec.makeTarget(cache: cache),
           let t = CVMetalTextureGetTexture(target.1) {
            if t.width == screen.width, t.height == screen.height, let blit = cb.makeBlitCommandEncoder() {
                blit.copy(from: screen, to: t); blit.endEncoding(); target0 = target
            } else {
                // (11 Dec) the picture was made smaller than the clip (recSmall): it is enlarged into the clip's frame
                let rp = MTLRenderPassDescriptor()
                rp.colorAttachments[0].texture = t; rp.colorAttachments[0].loadAction = .dontCare; rp.colorAttachments[0].storeAction = .store
                var pp = ScreenP(shot: [0, 0, 1, 1], fill: [1, 1, 0, 1], frame: [Float(t.width) / Float(max(1, t.height)), 0, 0, 0])
                if let enc = cb.makeRenderCommandEncoder(descriptor: rp) {
                    enc.setRenderPipelineState(presentPSO)
                    enc.setFragmentBytes(&pp, length: MemoryLayout<ScreenP>.stride, index: 0)
                    enc.setFragmentTexture(screen, index: 0)
                    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                    enc.endEncoding(); target0 = target
                }
            }
        }
        var snap: MTLTexture?
        if photo != nil {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
            d.storageMode = .shared
            if let t = device.makeTexture(descriptor: d), let blit = cb.makeBlitCommandEncoder() { blit.copy(from: screen, to: t); blit.endEncoding(); snap = t }
        }
        let w = W, h = H, recTarget = target0
        let checks = gpu.checking ? gpu.checks : []
        if gpu.checking && !checks.isEmpty { gpu.checking = false; gpu.checks = [] }
        let t0 = CACurrentMediaTime()
        cb.addCompletedHandler { [weak self] c in
            if let self {
                self.perfGpu += (c.gpuEndTime - c.gpuStartTime) * 1000; self.perfN += 1; FilmRenderer.addSpan(c)
                if t0 - self.perfT > 2 {
                    if self.perfT > 0 && FilmRenderer.speedLog { let el = t0 - self.perfT, busy = (self.perfIn + self.perfPre + self.perfGpu) / (el * 10)
                    // (12 Dec, heat) the whole app's real use of the processor cores, in percent of one core (all threads)
                    var ru = rusage(); getrusage(RUSAGE_SELF, &ru)
                    let cpuNow = Double(ru.ru_utime.tv_sec + ru.ru_stime.tv_sec) + Double(ru.ru_utime.tv_usec + ru.ru_stime.tv_usec) / 1e6
                    let cpuPct = FilmRenderer.cpuWas > 0 ? (cpuNow - FilmRenderer.cpuWas) / el * 100 : 0; FilmRenderer.cpuWas = cpuNow
                    print(String(format: "Reel8 cores: the app used %.0f%% of one core (all its threads together)", cpuPct))
                    let trueBusy = FilmRenderer.takeTrueBusy(el)
                    print(String(format: "Reel8 chip truly busy %.0f%% of the time (each moment counted once)", trueBusy))
                    if FilmRenderer.speedAB {
                        let busy = trueBusy
                        // a part's first reading after the switch is mixed with the one before: only later ones count
                        let pn = FilmRenderer.abNow
                        if pn == FilmRenderer.abLast { let v = FilmRenderer.abSum[pn] ?? (0, 0); FilmRenderer.abSum[pn] = (v.0 + busy, v.1 + 1) }
                        FilmRenderer.abLast = pn
                        let line = FilmRenderer.abParts.compactMap { k in FilmRenderer.abSum[k].map { String(format: "%@ %.0f%%", k, $0.0 / Double(max($0.1, 1))) } }.joined(separator: " | ")
                        print("Reel8 AB SUMMARY " + line)
                    }
                    print(String(format: "Reel8 speed: camera %.0f/s, film %.1f/s | chip busy %.0f%% | per film frame: extra camera pictures %.1f ms (%ld), develop %.1f ms, film pass + screen %.1f ms | %ldx%ld | video thread %.1f ms per camera picture | heat %@ | last photo %@",
                                 Double(self.perfCam) / el, Double(self.perfN) / el, busy, self.perfIn / Double(max(1, self.perfN)), self.perfInN, self.perfPre / Double(max(1, self.perfN)), self.perfGpu / Double(max(1, self.perfN)), w, h, self.perfCpu / Double(max(1, self.perfCam)), ["normal", "warm", "hot (slowed)", "very hot (slowed a lot)"][ProcessInfo.processInfo.thermalState.rawValue] as NSString, CameraModel.lastPhotoTiming as NSString)) }
                    if self.perfT > 0 { let el2 = t0 - self.perfT, n2 = Double(max(1, self.perfN))      // (10 Dec) kept for the self-test to read
                        FilmRenderer.lastSpeed = String(format: "film %.1f/s busy %.0f%% develop %.1f pass %.1f", Double(self.perfN) / el2, (self.perfIn + self.perfPre + self.perfGpu) / (el2 * 10), self.perfPre / n2, self.perfGpu / n2) }
                    self.perfT = t0; self.perfGpu = 0; self.perfPre = 0; self.perfN = 0; self.perfIn = 0; self.perfInN = 0; self.perfCam = 0; self.perfCpu = 0
                }
            }
            if !checks.isEmpty {
                DispatchQueue.global(qos: .utility).async {
                    var worst = ("", 0.0), finalLine = ""
                    for (name, a, b) in checks {
                        let r = WebGPU.compare(a, b)
                        if name.hasSuffix("(final picture)") { finalLine = String(format: "final picture: biggest difference %.0f/255, %.3f%% of values differ", r.maxSteps, r.share * 100) }
                        else if r.maxSteps > worst.1 { worst = (name, r.maxSteps) }
                    }
                    print(String(format: "Reel8 maths check (%ld passes): %@ | worst step before it: %@ %.2f/255", checks.count, finalLine as NSString, worst.0 as NSString, worst.1))
                }
            }
            _ = keep                                            // keep the camera picture until the chip is done with it
            if let rt = recTarget { self?.recorder?.appendVideo(rt.0, time: time) }
            if let photo { photo(snap.flatMap { Self.image(from: $0, w, h) }) }
        }
        cb.commit()
    }

    private static func image(from t: MTLTexture, _ w: Int, _ h: Int) -> UIImage? {
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        t.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue),
              let cg = ctx.makeImage() else { return nil }
        return UIImage(cgImage: cg)
    }
}

import SwiftUI
import Combine
import AVKit
import Vision
import UniformTypeIdentifiers
import CoreMotion

/// Reel 8, laid out as Pulkit's design (3 Dec): film speed and torch on top, the picture, a strip of films,
/// one row for zoom, video or photo and the picture's shape, then shots, the shutter and the camera flip.
/// On the picture: slide up or down on the left for contrast, on the right for light; hold to see it without the film's effects;
/// swipe sideways for the next film; pinch to zoom.
struct ContentView: View {
    @StateObject private var cam = CameraModel()
    @StateObject private var shots = Shots()
    @Environment(\.scenePhase) private var phase

    // (8 Dec) the film is kept by its name now ("filmID"); before, only by its place in the list, which moves when films are
    // removed. An old place is read against the full list it was saved from, then followed to the film that replaced it.
    @State private var filmIndex: Int = {
        let ud = UserDefaults.standard
        if let id = ud.string(forKey: "filmID"), let i = Films.index(of: id) { return i }
        let old = min(max(0, ud.integer(forKey: "film")), Films.everything.count - 1)
        return Films.index(of: Films.everything[old].id) ?? 0
    }()
    @State private var look: Look = {
        if let d = UserDefaults.standard.data(forKey: "look2"), var l = try? JSONDecoder().decode(Look.self, from: d) { l.compare = false; return l }
        return Look()
    }()
    // (4 Dec) the "Full" shape was tried and taken out; a phone that was switched to it goes back to 4:3
    @State private var shape: String = {
        let s = UserDefaults.standard.string(forKey: "shape") ?? "4:3"
        if UserDefaults.standard.string(forKey: "cam") == "instant" { return "4:3" }     // (7 Dec) instant is always 4:3
        return s == "Full" ? "4:3" : s
    }()
    /// (7 Dec, Pulkit: "the zoom to have the 4:3 font style with same size... a bit smaller") one type for every label on
    /// the picture's side buttons and the zoom: condensed, semibold, 2 smaller than the 17 it was
    static let sideFont = Font.system(size: 15, weight: .semibold).width(.condensed)
    @Namespace private var sideNS                       // (7 Dec) the side buttons' glass morphs within this
    @State private var flashOpen = false                // (7 Dec) the flash button stretched into its three choices
    @State private var sideOpen = false                 // (7 Dec) the side buttons, open or folded into one
    @State private var sideTimer: DispatchWorkItem?
    @State private var waysOpen = false                 // (8 Dec, Pulkit: "only that slider should open") the right column folds on its own
    @State private var waysTimer: DispatchWorkItem?
    @AppStorage("fpsNow") private var fps = 18          // (5 Dec) kept between launches: each camera sets its own
    // (5 Dec) cameras: the one in use, the viewfinder's slide while swiping to the next, the shelf
    @AppStorage("cam") private var camID = "16mm"
    @AppStorage("sharpPicture") private var sharpPicture = false
    // (5 Dec, Pulkit: "the transition between two styles is laggy") the slide's distance lives in its own small object.
    // Kept here as plain state, every dot of a drag made the whole screen work itself out again; now only the three
    // sliding pieces listen to it.
    @State private var slide = CamSlide()
    @State private var coverCam: ReelCamera?           // the new camera's card, held over the picture while the camera changes under it
    @State private var coverShown = false
    @State private var switching = false
    @State private var showCameras = false
    // (5 Dec, Pulkit: "if the environment is dark the flash should turn on by itself... how it's there on the camera app")
    // 0 off, 1 auto, 2 on. Auto decides at the moment of shooting: the light comes on for that photo or that clip only.
    @AppStorage("flashMode") private var flashMode = 0
    // (5 Dec, Pulkit: his wife "wasn't quite sure what the middle mode is about") choosing a way of shooting says, at the
    // foot of the picture on the left, what it is called and what it does, for a few seconds
    @State private var focusLocked = false              // (8 Dec, QoL) focus and brightness held at focusAt
    @State private var focusAt: CGPoint?                 // (5 Dec) where the picture was tapped to focus, as a share of it
    @State private var modeNote: Int?
    @AppStorage("hdrPicture") private var hdrPicture = false     // (8 Dec) the HDR button on the side stack
    @AppStorage("devSession") private var devSession = false     // (8 Dec) the shutter runs the developer session
    @State private var devRunning = false
    @AppStorage("stressTest") private var stressTest = false     // (8 Dec) the shutter starts the stress test
    @AppStorage("realismCheck") private var realismCheck = false // (8 Dec) the shutter runs the realism check
    @AppStorage("testChart") private var testChart = false       // (10 Dec) the shutter opens the test chart
    @State private var stressRunning = false
    @AppStorage("whiteBalance") private var whiteBalance = 0     // 0 the phone decides, 1 sun, 2 cloud, 3 lamp
    @State private var shapeWord = false                        // "shape" beside the picture's shape, the same way
    @State private var fpsWord = false                          // "fps" beside the speed, for two seconds after a tap
    @State private var quickBump = [0, 0, 0, 0, 0, 0, 0, 0, 0]           // each quick control hops when it is tapped
    // (8 Dec, QoL round, Pulkit: "build 2": all behind one switch, Settings > "New features (test)")
    @AppStorage("qolOn") private var qolOn = true
    @AppStorage("steady") private var steady = false
    @AppStorage("graphOn") private var graphOn = false
    @AppStorage("rollLen") private var rollLen = 0                 // seconds in a roll; 0 = no roll counter
    @AppStorage("rollUsed") private var rollUsed = 0.0
    @AppStorage("screenFlash") private var screenFlash = true
    @State private var focusOpen = false                           // the Near ... Far ruler and the orange edges
    @State private var focusPos: Float = 0.5
    @State private var focusManual = false
    @State private var focusGlow: UIImage?
    @State private var graph: [Float] = []
    @State private var screenLocked = false
    @State private var lockHint = false
    @State private var screenFlashOn = false
    @State private var lookUndo: [UndoStep] = []                       // (8 Dec) Undo in settings: up to 30 earlier states
    @State private var lookRedo: [UndoStep] = []                       // (10 Dec, Pulkit: "undo + redo as well") what Undo took away, until a new change
    @State private var showAppSettings = false                         // (10 Dec) Settings, its own screen
    @State private var resetAsk = false                                // (10 Dec, Pulkit) Reset asks yes or no first
    @State private var undoing = false
    @State private var lastUndoMark = Date.distantPast
    @State private var testing = false                        // a test sheet is being made
    @State private var paused = false                        // (5 Dec) a clip is paused
    @State private var pausedTotal: TimeInterval = 0
    @State private var pauseBegan: Date?
    static let modeWords: [(String, String)] = [
        ("Video", "Press the button to start filming, press again to stop."),
        ("Step print", "Video with dreamy, stuttering movement that leaves trails."),
        ("Photo", "Press for one photo. Hold for a night burst."),
        ("Burst", "Press for eight quick frames, made into a little moving picture."),
        ("Split", "Two moments side by side: now, and a moment ago."),
        ("Echo", "Moving things and lights leave ghost trails."),
        ("Loop", "A short clip that plays forward, then back."),
        ("Prism", "Colours from three moments. Anything that moves leaves a rainbow edge."),
        ("Beat", "The picture jumps with the music, and a warm light pulses on each beat."),
        ("Burn", "While filming, hold the button: the frame sticks and melts, then runs on."),
        ("Crystal", "As if shot through cut crystal: bright points catch soft rainbows and glow."),
    ]
    /// (6 Dec) the ways of shooting in Easy, each with its sign: (id, its note in modeWords, name, icon)
    static let styles: [(id: String, note: Int, name: String, icon: String)] = [
        ("video", 0, "Video", "video"), ("photo", 2, "Photo", "camera"), ("step", 1, "Step", "square.on.square.dashed"),
        ("burst", 3, "Burst", "square.stack.3d.down.right"),   // (6 Dec, Pulkit) split taken off
        ("echo", 5, "Echo", "figure.walk.motion"), ("loop", 6, "Loop", "repeat"),
        // (6 Dec, Pulkit: "It's an effect not the camera, video and step") crystal kept off this strip; its drawing stays (style 6)
        // (6 Dec, Pulkit: "they look more like an effect and they aren't good") prism, beat and burn taken off the strip;
        // their drawing is kept in the renderer, unused
    ]
    @AppStorage("easyStyle") private var easyStyle = "video"
    @State private var coverMode: Bool?                      // the Easy or Pro card, while the picture slides from one to the other
    @State private var loopToken = 0
    @State private var autoLit = false                   // the light is on because Auto put it on, for the shot in hand
    @State private var vibesOpen = false                 // (6 Dec) the vibes, pulled out from the picture's left edge
    @State private var vibePull: CGFloat = 0             // how far the finger has pulled them, before letting go
    // (7 Dec, Pulkit: "all of them") quality of life
    @AppStorage("gridOn") private var gridOn = false
    @AppStorage("levelOn") private var levelOn = false
    /// (12 Dec, Pulkit: "an option to remove overlays", "yes") one quick-settings button hides every helper drawn over or
    /// above the picture: the C/E and live numbers, grid, level, roll counter, brightness graph, focus glow and ruler.
    /// Nothing recorded changes (the film frame is part of the picture and keeps its own button).
    @AppStorage("cleanScreen") private var cleanScreen = false
    @AppStorage("timerSecs") private var timerSecs = 0                 // 0 off, 3 or 10
    @AppStorage("lookFront") private var lookFront = ""                 // favourite looks, first in the row (ids, comma-separated)
    @State private var countdown: Int?
    @State private var darkTipShown = false
    /// (7 Dec, quality of life) once a session, a word when it's dark
    private func darkWatch() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if !darkTipShown && cam.isDark && !recording && !developing && !showMore && countdown == nil {
                darkTipShown = true
                say(flashMode == 0 && cam.hasLight ? "It's dark. Try the flash, or 24 fps." : "It's dark. 24 fps lets in more light.")
                return
            }
        }
    }
    @State private var countToken = 0
    @StateObject private var phoneTurn = PhoneTurn()
    private var turnAngle: Angle { .degrees(Double(phoneTurn.value)) }
    /// (7 Dec, Pulkit: "let's keep luts for next release") built and kept, switched off: no button, no LUTs in the row
    static let lutsOn = true          // (10 Dec, Pulkit: "both can be ways to add luts") your own .cube LUTs: added from the film row's end or from Settings
    @State private var lutImporting = false
    @State private var luts: [UserLut] = ContentView.lutsOn ? LutStore.all() : []
    @AppStorage("lutNow") private var lutNow = ""
    @AppStorage("lutAmt") private var lutAmt: Double = 1
    @AppStorage("lutFlat") private var lutFlat = false
    @AppStorage("lutRightsSeen") private var lutRightsSeen = false
    @State private var showTray = false                  // (5 Dec) the half-height film tray; the picture stays in view above it
    private var camera: ReelCamera { Cameras.named(camID) }
    static let camGap: CGFloat = 16                     // the space between two cameras' cards while one slides to the next
    private var canSwitchCamera: Bool { !recording && !bursting && !showMore && !switching && !developing }   // (audit E) not while developing a photo
    @State private var photoMode = false
    @State private var zoom: CGFloat = 1
    @State private var zoomStart: CGFloat?
    @State private var zoomGoal: CGFloat?                 // as the web app: the zoom glides toward this
    @State private var zoomDrag: (x: CGFloat, z: CGFloat, moved: Bool)?
    /// (12 Dec 13:31, Pulkit: "tactile motion... slight movement pertaining to the slide of the finger") how far the pill
    /// leans after the finger (points) and how much it stretches with the finger's speed; both spring back to 0 on release
    @State private var zoomLean: CGFloat = 0
    @State private var smoothToken = 0
    private static var zoomClickAt = Date.distantPast      // not @State: a click must not rebuild the screen
    @State private var zoomStretch: CGFloat = 0
    @State private var glideClock = GlideClock()           // not drawn, so no redraw each tick
    /// The zoom glide's clock (3 Dec): ticks with the screen only while the zoom is gliding, instead of a timer firing
    /// 60 times a second all the time.
    final class GlideClock: NSObject {
        var t = Date()
        var tick: ((Date) -> Void)?
        private var link: CADisplayLink?
        func start() {
            guard link == nil else { return }
            t = Date()
            let l = CADisplayLink(target: self, selector: #selector(step))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            l.add(to: .main, forMode: .common); link = l
        }
        func stop() { link?.invalidate(); link = nil }
        @objc private func step() { tick?(Date()) }
    }
    @State private var recording = false
    @State private var recStart = Date()
    @State private var readout: Readout?
    @State private var slideBase: Float = 0
    @State private var toast: String?
    @State private var flash = false
    // (4 Dec) developing a photo brought in from the library: it sits where the camera's picture was
    @State private var developing = false
    /// (10 Dec, Pulkit: "clicking tick saves, but it keeps saving if I keep pressing it") this version of the photo is
    /// already in Gallery; any change (film, camera, a slider, another photo) makes it saveable again
    @State private var developSaved = false
    /// (11 Dec, Pulkit: "there's a button called (your photo) that is a dead button") the photo as it came in, shown while
    /// that button is held
    @State private var developPhoto: UIImage? = nil
    @State private var showOriginal = false
    /// (13 Dec, Pulkit: "can't zoom into images") developing a photo, a pinch opens the film's picture large: pinch, drag,
    /// double tap to go back. The picture is taken from the film once, as it is now; changing the film closes it.
    @State private var dzImg: UIImage?
    @State private var dzBusy = false
    @State private var dzScale: CGFloat = 1
    @State private var dzBase: CGFloat = 1
    @State private var dzSeenBig = false
    /// (11 Dec, Pulkit: "all" the editing ideas; idea 2) the photo being developed, small, in each film of the row: made once
    /// when the photo comes in, while a still of the picture covers the screen so the films flicking past are not seen
    @State private var devThumbs: [String: UIImage] = [:]
    @State private var devThumbsBusy = false
    @State private var devFreeze: UIImage? = nil
    @State private var developSaving = false
    @State private var developRatio: CGFloat = 4.0 / 3.0
    @State private var showRecipes = false        // saved looks (4 Dec)
    @State private var gotRecipe: Recipe?         // a recipe that came in by link, waiting for a yes
    @State private var showFilms = false          // the film wall, opened from the picture's top right
    // (4 Dec) night burst: hold the shutter in photo
    @State private var bursting = false
    @State private var burstFired = false
    // (4 Dec) the shutter's small animations
    @AppStorage("stepPrint") private var stepPrint = 0
    @AppStorage("stepStrength") private var stepStrength = 2          // 1 soft, 2 hard: what the step print way of shooting uses
    @AppStorage("stepIntroSeen") private var stepIntroSeen = false
    @State private var showStepIntro = false
    @State private var fxBlink = 0
    @State private var fxPulse = 0
    @State private var burstCount = 0
    @State private var burstFlash = false
    @State private var burstSpin = false
    @State private var burstDone = false
    @State private var breathe = false
    // micro-interactions (3 Dec)
    @State private var shutterDip = false          // the shutter dips under the thumb for a photo
    @State private var turn = false                 // (5 Dec) the picture ducks away for a change of shape or of camera
    @State private var filmFade: Double = 0        // a soft dip as the picture changes to a new film
    @State private var launched = false            // the picture fades up and the controls rise in when the app opens
    @State private var flipTurns: Double = 0       // the flip icon turns round
    // extras (3 Dec)
    @AppStorage("favs") private var favs = ""
    @AppStorage("filmShow") private var filmShow = "all"
    @AppStorage("tipStep") private var tipStep = 0                    // the old tip card: 3 or more means its three tips were read
    @AppStorage("tipsSeen2") private var tipsSeen = ""                 // (4 Dec) the pointing tips already seen, by name
    @State private var tipNow: String? = nil
    @State private var tipGen = 0
    @State private var showShots = false
    @State private var showMore = false
    @State private var saveTask: Task<Void, Never>?
    private var dialShown: Bool { zoomStart != nil || zoomDrag?.moved == true }

    struct Readout: Equatable { let label: String; let value: String; var level: Double? = nil }     // level: -1...1, drawn as a bar that fills from its middle
    private var film: Film { Films.all[min(max(filmIndex, 0), Films.all.count - 1)] }
    private static let orange = R8.accent
    // (11 Dec, Pulkit: "do it") Super 16's own shape, 1.66 (its frame: 12.52 x 7.41 mm)
    private static let shapes: [(String, CGFloat)] = [("1:1", 1), ("4:3", 4.0 / 3.0), ("1.66", 1.66), ("16:9", 16.0 / 9.0), ("Free", 0)]   // (12 Dec 13:55) Free: the whole viewfinder, as before   // height over width, upright
    /// Where a picture of shape r (height over width) sits inside the camera screen, as parts of it, when all of it must show.
    private func fitRect(_ r: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect? {
        guard w > 0, h > 0, abs(r - h / w) > 0.01 else { return nil }
        if r < h / w { let fh = w * r / h; return CGRect(x: 0, y: (1 - fh) / 2, width: 1, height: fh) }
        let fw = (h / r) / w; return CGRect(x: (1 - fw) / 2, y: 0, width: fw, height: 1)
    }
    /// (12 Dec 13:55) the viewfinder in the chosen shape, as large as fits the room; Free (and a photo being developed) take the whole room
    private func vfFit(_ bw: CGFloat, _ bh: CGFloat) -> CGSize {
        let r: CGFloat = (shape == "Free" || developing) ? bh / max(bw, 1) : ratio(shape)
        return CGSize(width: min(bw, bh / r), height: min(bh, bw * r))
    }
    /// the whole room's shape is what a Free clip takes
    private func freeFrom(_ sz: CGSize) {
        guard sz.width > 10, sz.height > 10 else { return }   // (14 Dec 22:38 freeze) a squeezed room gave a Free shape of zero height
        let fr: CGFloat = sz.height / sz.width
        guard abs(fr - FilmRenderer.freeRatio) > 0.01 else { return }
        FilmRenderer.freeRatio = fr
        if shape == "Free" { cam.setShape("Free") }
    }
    private func ratio(_ s: String) -> CGFloat { s == "Free" ? FilmRenderer.freeRatio : Self.shapes.first { $0.0 == s }?.1 ?? 4.0 / 3.0 }

    var body: some View {
        let _ = ScreenMeter.main += 1
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            // Pulkit's Figma (3 Dec): 8 around and between; top 54, the picture, then the footer (strip 44, row 44, shutter row 76, 8 apart)
            // Spacing (Pulkit, 3 Dec 14:06): 12 at the sides, 0 top and bottom, 12 picture to controls, 16 to the shutter row, 12 inside the picture
            VStack(spacing: 12) {
                VStack(spacing: showMore ? 0 : 10) { if !showMore { numbersRow }; viewfinder.frame(height: snugPicture ? snugSizes.pic : nil) }   // (14 Dec 23:01) settings open: the empty top row gives its room to the picture   // (12 Dec 09:20, Pulkit: "some breathing room") was 4
                // (10 Dec, Pulkit's second layout) the live numbers in one row under the picture, off the picture itself
                // (10 Dec, Pulkit: "the text on screen and both the camera and filter rows can be closer... bring the camera and
                // filter rows closer to the shutter") the numbers, the cameras, the films and the shutter sit closer together;
                // the room saved (about 37 points) goes to the picture
                // (12 Dec, Pulkit: "move the text on screen ... on the right side of the viewfinder vertically", "turned sideways but on
                // the viewfinder") the live numbers now sit on the picture's top row between C and E; this row is gone
                Group {
                    if showMore {
                        // settings take the place of the buttons; the picture moves up and stays whole (3 Dec, Pulkit's idea)
                        moreSheet
                            .fixedSize(horizontal: false, vertical: true)    // settings take what they need; the picture takes the rest
                            // (14 Dec 22:48, Pulkit: "remove the top and down black space") on a fixed shape every height is worked out
                            // here, none left to the layout: the picture its shape's height, the card the rest, reaching into the
                            // home-bar strip at the foot of the screen
                            .padding(.bottom, -MoreSheet.homeBar)            // (23:01) every shape: the card reaches the screen's foot
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        Group {
                        if easy && Self.oneMode && Self.pagedCard && !developing && !showTweak {
                            pagedCard                            // (7 Dec, "still janky") outside the glass group: moving glass in a group is costly
                        } else {
                        GlassGroup(spacing: 0) {                 // one group, as Apple asks, so the glass is drawn together
                            VStack(spacing: 16) {
                                // (8 Dec, Pulkit: "importing photos if you're on 8mm only lets you develop on 8mm") a photo
                                // being developed gets the same card: any camera, its films, or a look
                                // (8 Dec, "yes, let's do that too") Edit works on a photo being developed: the same panel
                                if developing && easy && Self.oneMode && Self.pagedCard && showTweak { tweakPanel }
                                else if developing && easy && Self.oneMode && Self.pagedCard { StackBreak { cardPager }; devThumbRow; developRow }
                                else if developing { devThumbRow; developRow }   // (13 Dec, Pulkit: "no point a pill and a thumbnail here") the film pill left this screen: the thumbnails pick the film, and carry its full name and light icon   // (11 Dec) the hint line gave its place to your photo in each film
                                else if easy && showTweak { tweakPanel }
                                // (6 Dec, Pulkit: "easy mode and pro mode have crazy layout diff") one layout for both: the styles,
                                // the circles round the shutter (looks in Easy, films in Pro), the name pill. unified = false: as before
                                else if Self.unified && Self.lookRing { styleRow; lookRingRow; lookPillRow }
                                // (7 Dec, Pulkit's 2B) the ways to shoot, then one row: gallery, the looks, flip; the look's name under the ring
                                else if easy && Self.oneMode && Self.pagedCard { pagedCard }   // (7 Dec, Pulkit's drawing) one card, two pages: camera + film, the looks
                                else if easy && Self.oneMode && Self.plainShutter { easyControlRow.padding(.top, 6); unifiedRow; bottomRow.padding(.bottom, 4) }   // (7 Dec) Pro's calm: one strip, then gallery, shutter, flip
                                else if easy && Self.oneMode { easyControlRow.padding(.top, 6); lookFramesRow; lookPillRow.padding(.bottom, 8) }   // the pill layout, kept (Pulkit: "keep the existing layout backed up")   // (7 Dec) looks or camera + film, then a plain shutter   // (7 Dec, Pulkit: "keep it like this for now") the pill row under the looks
                                else if easy { easyControlRow; if Self.wideFrames { lookFramesRow } else { lookRingRow }; lookPillRow }   // (6 Dec, Pulkit's Figma, left) styles + zoom in one row, as Pro's
                                else if Self.lookRing { filmRow; easyControlRow; bottomRow }      // (6 Dec) Pro: the same snapping strip as Easy
                                else { filmRow; controlRow; bottomRow }
                            }
                        }
                        }
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .opacity(launched ? 1 : 0)
                .offset(y: launched ? 0 : 24)
            }
            .padding(.horizontal, 12)
            if let toast {
                ToastPill(toast: toast)
                    .padding(.top, 120).transition(.opacity.combined(with: .scale(scale: 0.94))).allowsHitTesting(false)
            }
            vibeDrawer
            if cam.denied { deniedCard.frame(maxHeight: .infinity) }
        }
        .preferredColorScheme(.dark)
        // (11 Dec, test builds only) a picture the self-test made, laid over the screen dot for dot, so it can be looked at from Xcode
        .overlay { if let shown = testShown { ZStack { Color.black.ignoresSafeArea(); Image(uiImage: shown).interpolation(.none).resizable().frame(width: CGFloat(shown.size.width * shown.scale) / UIScreen.main.scale, height: CGFloat(shown.size.height * shown.scale) / UIScreen.main.scale) } } }
        .onAppear {
            phoneTurn.start()
            for k in 0..<30 { DispatchQueue.main.asyncAfter(deadline: .now() + 5 + Double(k) * 4) { runSelfTest(); runFingerprint() } }      // (10 Dec) only when launched from Xcode; (11 Dec) tried again for two minutes if the phone was locked or a photo open
            // (7 Dec, quality of life) the zoom as it was left
            let z = UserDefaults.standard.double(forKey: "zoomLast")
            if z > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { let c = min(zoomMax, max(zoomMin, CGFloat(z))); zoom = c; cam.setZoom(c) } }
        }
        .onChange(of: zoom) { _, z in UserDefaults.standard.set(Double(z), forKey: "zoomLast") }
        .background(qolWatch)                                  // (7 Dec) Undo, battery saver, location: their watchers in one small view
        .task { await darkWatch() }
        // (7 Dec, sideways shooting) the way the phone is held is noted for the next photo or clip; a clip keeps the way it started
        .onChange(of: phoneTurn.value) { _, v in if !recording { UserDefaults.standard.set(v, forKey: "shootTurn") } }
        .modifier(CaptureButton { shutterTap() })            // the volume buttons and Camera Control's press take the shot
        .overlay { if screenLocked { lockLayer } }            // (8 Dec, QoL) touches ignored; the volume buttons still shoot
        .overlay { if screenFlashOn { Color.white.ignoresSafeArea().allowsHitTesting(false) } }   // (8 Dec, QoL) the screen lights a night selfie
        .onChange(of: recording) { _, on in rollTrack(on) }
        .onChange(of: look) { old, _ in recordUndo(old) }
        .onChange(of: qolOn) { _, on in
            if !on { focusOpen = false; focusManual = false; cam.setManualFocus(nil); screenLocked = false }
            if !recording { cam.reconfigure() }               // Steady follows the switch
        }
        .onChange(of: camID) { _, _ in focusManual = false; developSaved = false; if developing { makeDevThumbs() } }        // a new camera focuses by itself again
        .onChange(of: developing) { _, d in devZoomClose(); developSaved = false; developSaving = false; showOriginal = false; if !d { FilmRenderer.chartClean = false; developPhoto = nil; devThumbs = [:]; devFreeze = nil } else { makeDevThumbs() } }
        .onChange(of: cam.front) { _, _ in focusManual = false }
        // (5 Dec, Pulkit: "go back by swiping... or the shots can open as a card") Shots is a card now: pull it down to close
        .sheet(isPresented: $showShots) {
            ShotsGallery(shots: shots, say: say, filmName: film.name, importPhoto: { photo, done in
                // (4 Dec) bring in your own photo: it takes the camera's place, to be developed with any film and every slider
                guard !recording, let r = cam.beginDevelop(photo) else { done(false); return }
                developRatio = r
                let again = developing
                developPhoto = photo
                developSaved = false
                if again { makeDevThumbs() }       // another photo while one is open: its own small pictures
                done(true)
                showShots = false
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { developing = true }
            }, useLook: { code in
                // (8 Dec, QoL) a shot's look comes back: its camera, film and every slider
                guard !recording, !developing, let r = RecipeCode.read(code) else { say("Could not bring that look back."); return }
                showShots = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if useRecipe(r) { say("Using the look from that shot.") } }
            }, developMany: qolOn ? { ims in developMany(ims) } : nil)
        }
        .sheet(isPresented: $showFilms) { FilmPicker(cam: cam, current: film, recording: recording) }
        .sheet(isPresented: $showTray) {
            FilmTray(filmIndex: $filmIndex, cam: cam, recording: recording, seeAll: {
                showTray = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showFilms = true }      // one card goes before the next comes
            }, importLut: Self.lutsOn ? {
                showTray = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { lutImporting = true }
            } : nil)
        }
        // (7 Dec, Pulkit: LUTs) a .cube from the Files app, read and kept on the phone; it goes on at once
        .fileImporter(isPresented: $lutImporting, allowedContentTypes: [.item])   /* (10 Dec, Pulkit: "it's not identifying .cube files") every file can be picked now; the reader decides if it is a LUT */ { res in
            guard case .success(let url) = res else { return }
            do {
                let l = try LutStore.importCube(url)
                luts = LutStore.all(); lutNow = l.id; lutAmt = 1; lutFlat = false
                say(lutRightsSeen ? "LUT added: \(l.name)" : "LUT added. Use LUTs you have the rights to.")
                lutRightsSeen = true
            } catch { say(error.localizedDescription) }
        }
        .sheet(isPresented: $showAppSettings) {
            AppSettingsSheet(cam: cam, recording: recording, looksOn: Self.looksOn, onTestSheet: testSheetAction, onChartSheet: { makeChartSheet() },
                             onLiveTest: { showAppSettings = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { runLiveTest() } },
                             onCompareTest: { showAppSettings = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { runCompareTest() } },
                             onColourCheck: { makeColourCheck() }, onLookPhotos: Self.looksOn ? { makeLookPhotos($0) } : nil,
                             luts: luts,
                             onAddLut: { showAppSettings = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { lutImporting = true } },
                             onDeleteLut: { id in LutStore.delete(id); luts = LutStore.all(); if lutNow == id { lutNow = "" } })
                .presentationDragIndicator(.visible)            // (10 Dec) the Gallery's own handle
        }
        .sheet(isPresented: $showCameras) { CameraShelf(current: camID) { c in switchTo(c) } }
        .sheet(isPresented: $showRecipes) { RecipesSheet(look: look, film: film, use: useRecipe) }
        // (4 Dec) a recipe link opened the app: ask first, then add it to the list and put it on the camera
        // (8 Dec, QoL) the app icon's quick actions and App Shortcuts: video, photo, step print, or the shots
        .onReceive(NotificationCenter.default.publisher(for: QuickAction.note)) { _ in quickAction() }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { quickAction() } }
        .onOpenURL { url in
            guard let r = RecipeCode.read(url.absoluteString) else { say("That link has no recipe in it."); return }
            showRecipes = false; showFilms = false; showTray = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { gotRecipe = r }
        }
        .alert("Add this recipe?", isPresented: Binding(get: { gotRecipe != nil }, set: { if !$0 { gotRecipe = nil } })) {
            Button("Add and use") {
                if var r = gotRecipe {
                    var all = RecipeBox.load()
                    if all.count >= RecipeBox.most { say("That is \(RecipeBox.most) recipes. Delete one first.") }
                    else {
                        r.id = UUID()
                        if RecipeBox.filmName(r.film) == nil { r.film = film.id }
                        all.insert(r, at: 0); RecipeBox.save(all)
                        if useRecipe(r) { say("Added \(r.name)") }
                    }
                }
                gotRecipe = nil
            }
            Button("Cancel", role: .cancel) { gotRecipe = nil }
        } message: {
            Text(gotRecipe.map { RecipesSheet.about($0) } ?? "")
        }
        .background(tipWatch)
        .overlayPreferenceValue(TipAnchorKey.self) { anchors in tipLayer(anchors) }
        .overlay {
            if showStepIntro {
                StepIntro { stepIntroSeen = true; withAnimation(.easeOut(duration: 0.25)) { showStepIntro = false } }
                    .transition(.opacity)
            }
        }
        .onAppear {
            print("Reel8 glass: " + (R8.realGlass ? "Apple Liquid Glass" : "drawn stand-in (needs Xcode 26 + iOS 26)")); ScreenMeter.shared.start(); Haptics.prepare(); HitchWatch.shared.tag = "opening: camera start"; cam.start()
            // (12 Dec) a hidden warm-up clip 3 s after opening was tried: it made the screen choppy for 3 s on opening. Off.
            // (12 Dec, Pulkit: "can't you build a ... simulation?") the first-recording test runs by itself: 5 s after opening
            // the app records 3 s on its own, throws the clip away, and says on the screen how long the recorder took to be
            // ready and how long the picture stopped, so it can be read without Xcode too
            if Self.autoRecTest { DispatchQueue.main.asyncAfter(deadline: .now() + 5) { runAutoRecTest() } }
            withAnimation(.easeOut(duration: 0.9).delay(0.25)) { launched = true }   // like a projector warming up
            cam.onInterrupted = {                                         // (8 Dec, QoL) a call or another app took the camera: keep the clip so far
                guard recording else { return }
                stopIfRecording(); Haptics.recStop(); say("Recording stopped. The clip so far is saved.")
            }
            cam.onFilmPicked = { i in                                     // Camera Control: slide along the side button for films
                guard !recording, Films.all.indices.contains(i), i != filmIndex else { return }
                swapFilmLook(to: Films.all[i].id)
                withAnimation(.snappy) { filmIndex = i }; tick()
            }
            cam.showFilm(filmIndex)
            cam.setWhiteBalance(UserDefaults.standard.integer(forKey: "whiteBalance")); cam.renderer?.step = UserDefaults.standard.integer(forKey: "stepPrint")
            if stylesOn { applyStyle(easyStyle) }                 // (6 Dec, audit) Split or Echo comes back on at launch too
            // "My films" (4 Dec): a starter ten the first time; an older, longer list of stars is cut to ten
            let mine = MoreSheet.favList(favs).filter { id in Films.all.contains { $0.id == id } }
            if mine.isEmpty { favs = MoreSheet.starter.joined(separator: ",") }
            else if mine.count > MoreSheet.stackMax || mine.count != MoreSheet.favList(favs).count { favs = mine.prefix(MoreSheet.stackMax).joined(separator: ",") }
            // (14 Dec, Pulkit: 35mm hidden) whoever was on it moves to 16mm; 35mm's own settings are put away, not lost
            if Cameras.hiddenIDs.contains(camID) { setCamera(Cameras.named("16mm")) }
            // (5 Dec) the camera in use, if it was set up with older starting numbers, takes the new ones (films stay)
            if camera.vals != nil && !CameraStore.isCurrent(camID) {
                let k = CameraStore.fresh(camera, base: look, films: favs, film: film.id)
                look = k.look; fps = k.fps; sharpPicture = k.sharp
            }
            if flashMode == 2 { flashMode = 0 }          // the light is never left on from the last time the app was open
            push(); cam.setAutoExposure(look.autoExposure); cam.setShape(shape); cam.setFPS(fps); Recorder.checkRoom()
            // (8 Dec) mina's colour moved into the film itself: the sliders Pulkit set by hand go back to 0, once, so it is not doubled
            moveMinaColour()
            if !Self.looksOn && !recipeNow.isEmpty { recipeNow = "" }     // (8 Dec) looks hidden: no look is "on"; your settings stay as they are
            print("Reel8 now: camera \(camID), film \(film.id) (\(film.name)), look \(lookRecipeNow?.name ?? "none"), values \(RecipeCode.values(look).sorted { $0.key < $1.key })")   // (8 Dec) what is on, for turning Pulkit's changes into defaults
        }
        .onChange(of: look) { _, l in
            push(); developSaved = false
            // saved once the change settles, not on every slider step (that was making the app stutter)
            saveTask?.cancel()
            saveTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled else { return }
                var keep = l; keep.compare = false
                if let d = try? JSONEncoder().encode(keep) { UserDefaults.standard.set(d, forKey: "look2") }
            }
        }
        .onChange(of: look.autoExposure) { _, on in cam.setAutoExposure(on) }
        .onChange(of: filmIndex) { was, i in
            if dzImg != nil { devZoomClose() }             // (13 Dec) a zoomed picture of another film would be wrong
            if Films.all.indices.contains(was) { recordFilmUndo(Films.all[was].id) }
            HitchWatch.shared.tag = "film change to " + Films.all[i].id
            developSaved = false
            moveMinaColour()
            push(); UserDefaults.standard.set(i, forKey: "film"); UserDefaults.standard.set(Films.all[i].id, forKey: "filmID"); cam.showFilm(i)
            filmFade = 0.4; withAnimation(.easeOut(duration: 0.35)) { filmFade = 0 }     // the new film's look fades in
        }
        .onChange(of: shape) { _, s in cam.setShape(s); UserDefaults.standard.set(s, forKey: "shape") }
        // another side or phone has other lenses: the zoom comes back inside what this one offers
        .onChange(of: shotTag, initial: true) { _, t in Shots.nowTag = t }
        .onChange(of: shotRecipe, initial: true) { _, r in Shots.nowRecipe = r }
        .onChange(of: cam.zoomStops) { _, st in fitZoom(st) }
        .onChange(of: zoomGoal) { _, g in
            // (6 Dec, night audit) a tapped zoom used to glide by changing `zoom` on every screen refresh, which rebuilt the
            // whole camera screen up to 120 times a second and locked the camera for each step. Now the camera glides by
            // itself (its own smooth ramp) and the pill springs there in one animation: one rebuild instead of about sixty.
            guard let g else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { zoom = g }
            cam.rampZoom(g)
            zoomGoal = nil
        }
        .onAppear {
            // (16 Dec, Pulkit: "can we run it without having to click on the phone?") a test asked for from the Mac: a file
            // autotest.txt put in the app ("compare ..." or "live ...", with a time) starts that test 5 seconds after launch,
            // once per request. Pressing Run in Xcode is then enough; the phone only has to be held still.
            if let u = Bundle.main.url(forResource: "autotest", withExtension: "txt"), let req = try? String(contentsOf: u, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines), !req.isEmpty, UserDefaults.standard.string(forKey: "autotestDone") != req {
                // waits for the camera and the film to be up (up to 30 seconds), then starts the test once
                Task { @MainActor in
                    for _ in 0..<60 { try? await Task.sleep(nanoseconds: 500_000_000); if cam.renderer != nil && !testing && !recording && !developing { break } }
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    UserDefaults.standard.set(req, forKey: "autotestDone")
                    print("Reel8 autotest: starting \(req) (camera \(cam.renderer != nil ? "ready" : "not ready"), testing \(testing))")
                    if req.hasPrefix("compare") { runCompareTest() } else if req.hasPrefix("live") { runLiveTest() }
                }
            } else { print("Reel8 autotest: none asked (\(Bundle.main.url(forResource: "autotest", withExtension: "txt") == nil ? "no file in the app" : "already done"))") }
            // (16 Dec) the last live colour test's lines, printed in Xcode for 3 minutes after launch
            if let lines = UserDefaults.standard.stringArray(forKey: "liveTestLines"), !lines.isEmpty {
                Task { for _ in 0..<36 { for l in lines { print(l) }; try? await Task.sleep(nanoseconds: 5_000_000_000) } }
            }
            HitchWatch.shared.start(); HitchWatch.show = { line in withAnimation { toast = line }; DispatchQueue.main.asyncAfter(deadline: .now() + 6) { withAnimation { if toast == line { toast = nil } } } }
            if camID == "super8" { sharpPicture = false }       // (9 Dec, Pulkit) Super 8 opens on Film, not Sharp
            // (5 Dec, audit 2) space nearly gone mid-clip: stop while the clip can still be kept
            cam.recorder.onLowSpace = { if recording { stopIfRecording(); Haptics.recStop(); say("Storage nearly full. Clip saved.") } }
            cam.recorder.onFail = {
                guard recording else { return }
                recording = false; cam.stopRecording { _ in }
                say("Recording stopped. The clip could not be kept.")
            }
        }
        .onChange(of: phase) { _, p in
            if p == .active { cam.start(); Recorder.checkRoom() } else if p == .background { stopIfRecording(); cam.stop() }
        }
        // (8 Dec, Pulkit: "open only when I tap them") a touch elsewhere on the screen no longer opens the folded side
        // buttons; only a tap on the folded button itself does (TouchWatcher kept for later)
        .overlay { if gearAsk { gearAskPanel } }
    }

    private func push() {
        var l = look; l.halation = look.glow
        cam.renderer?.look = l; cam.renderer?.film = film
    }

    // MARK: - on the picture: film speed, (recording time), torch, as glass buttons floating over it
    private var finderControls: some View {
        Group {
            HStack(alignment: .top) {
                if developing && !showMore {
                    // (11 Dec) it was only a label: now held, it shows the photo as it came in
                    HStack(spacing: 6) {
                        Image(systemName: showOriginal ? "eye.fill" : "eye").font(.subheadline.weight(.medium))
                        Text("Original").font(.subheadline.weight(.medium))   // (11 Dec, Pulkit picked "Original")
                    }
                    .foregroundStyle(showOriginal ? R8.accent : R8.text)
                    .padding(.horizontal, 14).frame(height: R8.round).barGlass(Capsule())
                    .contentShape(Capsule())
                    .onLongPressGesture(minimumDuration: 0.05, maximumDistance: 60, pressing: { on in
                        guard developPhoto != nil, on != showOriginal else { return }
                        showOriginal = on; Haptics.compare()
                    }, perform: {})
                    .accessibilityLabel("Original. Hold to see your photo without the film")
                    .accessibilityAddTraits(.isButton)
                // (5 Dec) the settings button moved down to the film row, beside the films it changes
                } else { Color.clear.frame(width: 44, height: 44) }      // keeps the timer centred
                Spacer()
                if recording { recBadge.padding(.top, 12).transition(.move(edge: .top).combined(with: .opacity)) }
                Spacer()
                // (5 Dec) the Films button became the plus on the film row, and the film speed moved to settings: only the light is here
                // (10 Dec, Pulkit: "this acts as a quick setting and deeper turns into a deeper setting icon") Settings has no
                // button of its own up here: the camera-settings button at the picture's foot opens the quick ones, and turns
                // into the Settings button while they are open
                Color.clear.frame(width: 44, height: 44)        // keeps the timer centred
            }
        }
    }

    /// (5 Dec) one row at the thumb, under the picture: the camera, its films, and a plus to add more films to it
    private var filmRow: some View {
        HStack(spacing: 8) {                       // the same gap as the zoom row under it
            if !developing && !Self.lookRing {                 // (6 Dec, Pulkit) with the camera's name on the picture, this button went
                CameraButton(camera: camera) {
                    guard !recording else { say("Stop recording to change camera."); return }
                    showCameras = true; tick()
                }
                .tipAnchor("camera")
            }
            // (5 Dec, Pulkit agreed) the row reads left to right as one thought: the camera, its films (with the plus that adds
            // to them inside the same capsule), then the button that fine-tunes the film you picked
            HStack(spacing: 0) {
                if Self.vibeRow { vibeStrip.tipAnchor("strip") } else { filmStrip.tipAnchor("strip") }   // it fades its own ends, and only where more wait
                // (8 Dec, Pulkit: "lay all of them here") every film is already in the row: no plus beside the films
                if !recording && !developing && Self.vibeRow {
                    Rectangle().fill(R8.text.opacity(0.18)).frame(width: 1, height: 20)
                    AddFilmButton(inCapsule: true) { showRecipes = true; tick() }.tipAnchor("films")
                }
            }
            .padding(.horizontal, 4)
            .frame(height: R8.round)
            .containerGlass(Capsule())             // the films sit in a glass capsule, as the zoom numbers do
            if !recording && !developing {
                Button { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showMore = true }; tick() } label: {
                    Image(systemName: "slider.horizontal.3").font(R8.iconFont).foregroundStyle(R8.text)
                        .frame(width: R8.round, height: R8.round)
                        .barGlass(Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Settings")
                .tipAnchor("settings")
            }
        }
        .frame(height: R8.round)
    }

    // MARK: - the picture
    /// (14 Dec 22:48) settings open on a fixed shape: the picture is sized to its shape, right under the top row, and the card
    /// takes exactly the rest of the screen. Every number is worked out here, so nothing is ever squeezed to nothing.
    private var snugPicture: Bool { showMore && !developing && shape != "Free" }
    private var snugSizes: (pic: CGFloat, card: CGFloat) {
        let scr = UIScreen.main.bounds
        let top = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first?.safeAreaInsets.top ?? 59
        let room = scr.height - top - 12                              // (23:01) the top row is gone while settings are open; the gap above the card
        let pic = max(200, min(((scr.width - 24) * ratio(shape)).rounded(.down), room - MoreSheet.inlineMinH))
        return (pic, room - pic)
    }
    private var viewfinder: some View {
        GeometryReader { g in
            // (12 Dec 13:55, Pulkit: "view finder aspect ratio should change while shooting + free form shooting what we have
            // now") the viewfinder takes the chosen shape, as large as fits the room (what you see is what the clip gets);
            // "Free" is the whole room, as the viewfinder always was, and its clip takes that same shape
            let boxW: CGFloat = g.size.width, boxH: CGFloat = g.size.height
            let fit: CGSize = vfFit(boxW, boxH)
            // (14:03, Pulkit: "setting pills are getting hidden in square") the buttons and settings keep the whole room, as
            // before; only the picture itself takes the chosen shape, in the middle, with black around it
            let w: CGFloat = boxW, h: CGFloat = boxH
            let full: CGFloat = w
            ZStack {
                Group {                                            // (6 Dec) the swipe goes to Pro on the right, Easy on the left
                    if Self.modeSwipe { ModeCard(pro: true) } else { CameraCard(camera: Cameras.next(after: camID, by: 1)) }
                }.frame(width: w, height: h)
                    .modifier(SlideX(slide: slide, base: w + Self.camGap, hideAtRest: true)).frame(width: full, height: h, alignment: .leading)
                Group {
                    if Self.modeSwipe { ModeCard(pro: false) } else { CameraCard(camera: Cameras.next(after: camID, by: -1)) }
                }.frame(width: w, height: h)
                    .modifier(SlideX(slide: slide, base: -(w + Self.camGap), hideAtRest: true)).frame(width: full, height: h, alignment: .leading)
                PreviewView(renderer: cam.renderer,
                            onSlideBegin: { s in slideBase = s == .contrast ? look.contrast : look.ev },
                            onSlide: slid,
                            onSlideEnd: hideReadout,
                            onSwipe: { d in if Self.modeSwipe { swipeMode(d) } else { stepLook(d) } },   // (6 Dec, Pulkit) a swipe is the next look, as in every camera app   // (6 Dec, Pulkit) the swipe is Easy / Pro now                      // (5 Dec) a sideways swipe is the next camera; films change on their row
                            onHold: { on in
                                if on && recording { return }             // (5 Dec, audit 3) a resting finger no longer films "without the effects" into the clip
                                look.compare = on; Haptics.compare(); readout = on ? Readout(label: "Without the effects", value: "Before") : nil },
                            onZoom: { s, end in
                                if developing { devPinch(s, end); return }
                                if zoomStart == nil { zoomStart = zoom; zoomGoal = nil; smoothZoom(true) }
                                if end { smoothZoom(false) }
                                let was = zoom
                                zoom = min(zoomMax, max(zoomMin, (zoomStart ?? 1) * s)); zoomHaptic(was, zoom); cam.setZoom(zoom)
                                if end { withAnimation(.easeOut(duration: 0.25).delay(0.5)) { zoomStart = nil } }
                            },
                            onTap: { p in focusTap(p) },
                            onDoubleTap: doubleTapped,
                            onHDrag: { dx, ended in camDragged(dx, ended) },
                            onEdge: recording || developing || showMore || easy ? nil : { dx, ended in
                                if ended {
                                    let open = dx > 70
                                    withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { vibesOpen = open; vibePull = 0 }
                                    if open { tick() }
                                } else { vibePull = dx }
                            })
                    .modifier(PictureFit(size: fit, room: CGSize(width: w, height: h)))
                    // developing a photo: all of it shows, at its own shape, black around it
                    .onChange(of: "\(developing) \(Int(w)) \(Int(h)) \(developRatio)") { _, _ in
                        cam.renderer?.shotRect = developing ? fitRect(developRatio, w, h) : nil
                    }
                    .overlay {
                        // (11 Dec) "Your photo" held: the photo as it came in, at the same place and shape
                        if developing, !showOriginal, let f = devFreeze {
                            // (11 Dec) while the small pictures are made, the picture holds still
                            ZStack { Color.black; Image(uiImage: f).resizable().scaledToFit() }
                                .frame(width: w, height: h).clipped().allowsHitTesting(false)
                        }
                        if developing && showOriginal, let p = developPhoto {
                            ZStack { Color.black; Image(uiImage: p).resizable().scaledToFit() }
                                .frame(width: w, height: h).clipped().allowsHitTesting(false)
                        }
                        if developing, let z = dzImg { devZoomView(z, w: w, h: h) }
                    }
                    .overlay(alignment: .bottom) {
                        // the half-circle zoom dial is gone (3 Dec); the pill shows the zoom
                    }
                    .animation(.easeOut(duration: 0.2), value: dialShown)
                    .overlay(alignment: .top) { finderControls.padding(12) }         // 18 fps and the torch in the top corners
                    // (10 Dec, Pulkit: "remove the text from top that says reel 8 - filter name") the name is no longer on the picture;
                    // the film and camera rows under it already say both
                    // (10 Dec) the first blind grain test's A/B switch stood here; he picked B (grain inside the film)
                    // (10 Dec) the second blind test (grain in the dark areas) stood here too: he chose the one without it
                    // (15 Dec) the blind halation test's A/B switch stood here; he picked B (halation from the film's own optics)
                    // (15 Dec) the blind sharpness test's A/B switch stood here: a tie; Kodak's curves kept (rebuild 2)
                    // (15 Dec) the blind grain test's A/B switch stood here: a tie; Kodak's grain kept (rebuild 3)
                    // (15 Dec) the blind coupler test's A/B switch stood here: a tie; Kodak's couplers kept (rebuild 4)
                    // (7 Dec, Pulkit: "brightness and contrast nos ... on the screen all the time, faded on top left and right. c20, e-1")
                    // contrast on the left (its slide's side), light on the right, quiet white numbers
                    // (12 Dec 09:03, Pulkit) C, the live numbers and E moved off the picture: they sit in their own row above it (numbersRow)
                    // (5 Dec, Pulkit) the camera and film row left the picture: it sits under it now, above the zoom row,
                    // and the dark fade that stood behind it went with it. The picture is clear to its foot.
                    // (4 Dec) where the two finger tips point: the right side for light, the middle for holding
                    .overlay(alignment: .trailing) { Color.clear.frame(width: 96, height: 200).tipAnchor("light").padding(.trailing, 12) }
                    .overlay { Color.clear.frame(width: 120, height: 120).tipAnchor("hold") }
                    .overlay {                                   // a square where you tapped, for a moment: the camera focuses there
                        if let f = focusAt {
                            RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(R8.accent, lineWidth: focusLocked ? 2 : 1.5)
                                .frame(width: focusLocked ? 64 : 72, height: focusLocked ? 64 : 72)
                                .overlay(alignment: .bottom) {                // (8 Dec) the lock says so, just under the square
                                    if focusLocked {
                                        Text("Locked").font(R8.small.weight(.semibold)).foregroundStyle(R8.accent)
                                            .padding(.horizontal, 8).padding(.vertical, 3)
                                            .background(Capsule().fill(.black.opacity(0.45)))
                                            .fixedSize().offset(y: 24)
                                            .transition(.opacity)
                                    }
                                }
                                .position(x: f.x * w, y: f.y * h)
                                .transition(.scale(scale: 1.35).combined(with: .opacity))
                                .allowsHitTesting(false)
                        }
                    }
                    // (7 Dec, Pulkit: "move the vertical stack to the left") one mode: the buttons go down the left, the zoom the right
                    .overlay(alignment: Self.sideAlign) { sideStack }   // (5 Dec, Pulkit) the flash, at the picture's bottom (7 Dec: left in one mode)
                    .overlay(alignment: .topLeading) {                  // (5 Dec, Pulkit) "small film type text written on top left. bit faded."
                        if !showMore && !developing && !recording {
                            // (6 Dec) one layout: in Pro the camera takes the label's place, a glass pill level with easy/pro
                            if Self.unified && Self.lookRing && !easy { camButton.padding(12).transition(.opacity) }
                            else if readoutOn { EmptyView() }      // (10 Dec, Pulkit's second layout) the readout left this corner: the name is centred at the top, the numbers are in a row under the picture
                            else if !(Self.lookRing && easy) { filmLabel.padding(.leading, 16).padding(.top, 6).transition(.opacity) }   // (6 Dec, Pulkit) not in Easy
                        }
                    }

                    .overlay(alignment: .bottomLeading) {
                        if !showMore && !developing {
                            if !Self.lookRing { shapeButton.padding(12).transition(.opacity) }
                            else if camOn { camButton.padding(12).transition(.opacity) }   // Pro only: the camera, by its full name
                        }
                    }
                    // (7 Dec, Pulkit's screenshot: the echo note sat on the buttons, now down the left) one mode: at the top left
                    .overlay(alignment: Self.noteAlign) {
                        if let m = modeNote, !showMore, Self.modeWords.indices.contains(m) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(Self.modeWords[m].0).font(.headline)
                                Text(Self.modeWords[m].1).font(.footnote).foregroundStyle(.white.opacity(0.85))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.7), radius: 6, y: 1)        // readable on any picture, with nothing behind it
                            .frame(maxWidth: 240, alignment: .leading)
                            .padding(16).padding(.bottom, Self.oneMode ? 0 : 52)       // above the shape button (one mode: at the top)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .overlay { pictureHelpers }                          // (7 Dec, quality of life) grid, level, the timer's count
                    .overlay {                                           // (7 Dec, creative director) a new look says its name, like a title card
                        if Self.looksOn, let n = lookTitle { lookTitleCard(n) }
                    }
                    .overlay(alignment: .bottom) {                       // (7 Dec, Pulkit's drawing) the ways to shoot, on frosted glass
                        if pagedOn {                                     // (7 Dec, Pulkit: "zoom in centre") the zoom lies flat in the middle of the foot
                            // (7 Dec, Pulkit: "looks hideous this wide. keep it how it was") back to 52 a stop
                            let zf = zoomFit(CGFloat(max(cam.zoomStops.count, 2)) * 52 + 8, w)   // (13:45) the row's width no longer changes mid-slide
                            zoomPills.frame(width: zf.w)
                                .offset(x: zf.x)
                                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: zoomShown.count)
                                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: sideOpen)
                                .padding(.bottom, 12).transition(.opacity)
                        }
                    }
                    .overlay(alignment: .top) {                          // (4 Dec, Pulkit) the film's name on the picture while settings are open
                        // (14 Dec 21:50, Pulkit's drawing: arrows swapping them) the name moved to the top left; the presets took its place at the foot
                        if showMore {
                            FilmHeader(film: film, camera: camera.name, roomRight: 18, lut: lutInUse?.name)
                                .shadow(color: .black.opacity(0.35), radius: 6)
                                .padding(.top, 16)
                                .padding(.bottom, 56)
                                .background(                                // (4 Dec) one gentle, eased fade: no visible band where it starts (now from the top)
                                    LinearGradient(stops: [.init(color: .black.opacity(0), location: 0), .init(color: .black.opacity(0.04), location: 0.2),
                                                           .init(color: .black.opacity(0.14), location: 0.45), .init(color: .black.opacity(0.3), location: 0.7),
                                                           .init(color: .black.opacity(0.48), location: 1)],
                                                   startPoint: .bottom, endPoint: .top)
                                        .allowsHitTesting(false))
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .bottom) {                       // (6 Dec, Pulkit: "the extended zoom looks very weird") in Easy the
                        if !Self.oneMode && Self.unified && Self.lookRing && !showMore && !developing && !showTweak {   // zoom is a small pill on the foot of the picture, as in Apple's Camera (6 Dec: B)
                            let zf = zoomFit(CGFloat(cam.zoomStops.count) * 56 + 8, w)
                            zoomPills.frame(width: zf.w).offset(x: zf.x).padding(.bottom, 12).transition(.opacity)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) { zoomStack }   // (7 Dec, Pulkit's sketch) the zoom back in the bottom right corner, the ways beside it  // (7 Dec, Pulkit: "move the zoom to right side", "all the way to 4x")
                    .overlay(alignment: .bottom) {                       // (6 Dec) just saved: Share for a few seconds, without opening Gallery
                        if Self.sharePill, let u = shareURL, !recording, !showMore, !developing {   // (6 Dec, Pulkit) off
                            ShareLink(item: u) {
                                HStack(spacing: 8) {
                                    Image(systemName: "square.and.arrow.up").font(R8.iconSmall).foregroundStyle(R8.accent)
                                    Text("share").font(R8.body).foregroundStyle(R8.text)
                                }
                                .padding(.horizontal, 16).frame(height: R8.round).containerGlass(Capsule())
                            }
                            .buttonStyle(GlassPress())
                            .simultaneousGesture(TapGesture().onEnded { shareToken += 1 })
                            .padding(.bottom, 14)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                            .accessibilityLabel("Share what you just shot")
                        }
                    }
                    .overlay(alignment: .bottom) {                       // (6 Dec, Pulkit) once, until the first shot: where the button is
                        if Self.shootHint && Self.lookRing && easy && welcomeDone && !shootHintSeen && !recording && !showMore && !developing && !showTweak {
                            Text("Tap the middle to shoot").font(R8.body).kerning(R8.bodyKern).foregroundStyle(R8.text)
                                .padding(.horizontal, 16).frame(height: 36).containerGlass(Capsule())
                                .padding(.bottom, 14).allowsHitTesting(false)
                                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        }
                    }
                    .overlay(alignment: .topTrailing) {                  // (6 Dec, Pulkit) Easy / Pro on the picture's top right
                        if Self.modeSwipe && !showMore && !developing && !recording { modeSwitch.tipAnchor("wpro").padding(12).transition(.opacity) }
                    }
                    .overlay(alignment: .topTrailing) {                  // favourite in the top-right corner (4 Dec)
                        if showMore {
                            HStack(spacing: 10) {
                                if Self.looksOn { FinderRecipes { showRecipes = true; tick() } }
                                // with vibes on the main row, the films are reached from here (5 Dec)
                                if Self.vibeRow {
                                    Button { showTray = true; tick() } label: {
                                        Image(systemName: "film").foregroundStyle(R8.text).modifier(RoundAction(fill: RoundAction.grey, glyph: 15))
                                    }
                                    .buttonStyle(GlassPress()).accessibilityLabel("Films")
                                }
                                if Self.starOn { FinderStar(film: film, say: say) }      // (10 Dec, Pulkit: "Hide the star for now") until favourites have a job
                            }
                            .padding(12).transition(.opacity)
                        }
                    }
                    .overlay(alignment: .bottomLeading) {                // (14 Dec 21:50, Pulkit's drawing) the presets at the foot, on the left
                        if showMore && lookRecipeNow == nil {
                            PresetPill(look: $look, presetKey: "\(camID).\(film.id)",
                                       freshLook: { camera.vals == nil ? look.resetEffects() : CameraStore.fresh(camera, base: look, films: favs, film: film.id).look },
                                       say: { say($0) })
                                .padding(.leading, 18).padding(.bottom, 16)       // (14 Dec) 18 in, as the name above it
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {               // favourite, reset, done up the right side (4 Dec)
                        if showMore {
                            FinderActions(look: $look,
                                          fresh: { camera.vals == nil ? look.resetEffects() : CameraStore.fresh(camera, base: look, films: favs, film: film.id).look },
                                          onReset: { developSaved = false; say("Settings reset") },
                                          onDone: { withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { showMore = false } },
                                          showReset: lookRecipeNow != nil,
                                          canUndo: !lookUndo.isEmpty, onUndo: { undoSetting() },
                                          canRedo: !lookRedo.isEmpty, onRedo: { redoSetting() })
                                .padding(.trailing, 18).padding(.bottom, 16)      // (14 Dec) 18 in, the same margin on every side
                                .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomTrailing)))
                        }
                    }
                    .overlay(Color.black.opacity(launched ? filmFade : 1).allowsHitTesting(false))
                    .overlay(Color.black.opacity(turn ? 1 : 0).allowsHitTesting(false))
                    .scaleEffect(turn ? 0.94 : 1)   // fades up on opening, dips on a film change
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    // (5 Dec, Pulkit: "glass outline treatment to the vf... similar outline we have universally") the rim of
                    // light that the glass capsules have, drawn as a hairline on the picture's edge: bright at the top left and
                    // the bottom right, gone in between. On screen only: it is never in a photo or a clip.
                    // (later, Pulkit: "the outline should be of liquid glass, there's still some diff that i can eyeball") the
                    // real thing now: the same glass as the capsules, laid over the picture and cut down to its outer 2 points,
                    // so only its rim of light is left
                    // (12 Dec 09:06, Pulkit: "remove the outline glass effect from the viewfinder") the rim on the picture's edge is gone
                    .overlay(Color.white.opacity(flash ? 0.7 : 0).allowsHitTesting(false))
                    .overlay {                   // the new camera's card stays where it landed, then clears to show the live picture
                        if let c = coverCam { CameraCard(camera: c).opacity(coverShown ? 1 : 0).allowsHitTesting(false) }
                        if let m = coverMode { ModeCard(pro: m).opacity(coverShown ? 1 : 0).allowsHitTesting(false) }
                    }
                    .modifier(SlideX(slide: slide))
                    .frame(width: full, height: h, alignment: .leading)
                if let r = readout, let v = r.level {
                    // (5 Dec, Pulkit: "i'd like the brightness and contrast sliders to be actual vertical sliders") an upright
                    // slider at the side being dragged: contrast on the left, light on the right. It fills from its middle,
                    // up for more and down for less, follows the finger, and fades away a moment after letting go.
                    let k = CGFloat(max(-1, min(1, v))), th: CGFloat = 168, left = r.label == "Contrast"
                    VStack(spacing: 10) {
                        Image(systemName: left ? "circle.lefthalf.filled" : "sun.max").font(R8.iconRow).foregroundStyle(.white.opacity(0.85))
                        ZStack(alignment: .top) {
                            Capsule().fill(Color.white.opacity(0.22)).frame(width: 4, height: th)
                            Capsule().fill(R8.accent).frame(width: 4, height: max(4, abs(k) * th / 2))
                                .offset(y: k >= 0 ? th / 2 - abs(k) * th / 2 : th / 2)
                            Capsule().fill(Color.white.opacity(0.7)).frame(width: 10, height: 2).offset(y: th / 2 - 1)
                            Circle().fill(Color.white).frame(width: 14, height: 14).offset(y: th / 2 - k * th / 2 - 7)
                        }
                        .frame(width: 14, height: th)
                        .animation(.interactiveSpring(response: 0.18, dampingFraction: 0.9), value: k)
                        Text(r.value).font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .contentTransition(.numericText()).frame(width: 40)
                    }
                    .foregroundStyle(.white).padding(.vertical, 14).frame(width: 48)
                    .background { R8GlassBase(shape: Capsule()) }
                    // (audit 4) on the right it stands clear of the column of buttons there, which it used to overlap
                    .padding(.leading, 12).padding(.trailing, 12 + R8.round + 10).padding(.bottom, 96)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: left ? .leading : .trailing)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: left ? .leading : .trailing)))
                    .allowsHitTesting(false)
                    .accessibilityElement().accessibilityLabel(r.label).accessibilityValue(r.value)
                } else if let r = readout {
                    VStack(spacing: 1) {
                        Text(r.label).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                        Text(r.value).font(.system(size: 17, weight: .semibold).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 8)
                    .background { R8GlassBase(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                    .allowsHitTesting(false)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .animation(.spring(response: 0.4, dampingFraction: 0.86), value: shape)
            .onChange(of: g.size, initial: true) { _, sz in freeFrom(sz) }
        }
        .frame(maxHeight: .infinity)
    }

    /// (8 Dec) one corner number: quiet white, a generous tap area; a tap sends it back to 0 with a notch
    /// (12 Dec 09:03, Pulkit: "put the C0, E0 and the numbers on the screen, live numbers above the viewfinder, and move the
    /// viewfinder a bit below that") one row above the picture, on the black; its room is kept even when it is empty, so the
    /// picture never jumps
    private var numbersRow: some View {
        ZStack {
            if !showMore && !developing && !cleanScreen {
                HStack(alignment: .firstTextBaseline) {      // (12 Dec, Pulkit: "is the c0 live text and e0 aligned well?") one text line
                    cornerNumber(Self.contrastWord(look.contrast), on: look.contrast != 0, what: "Contrast") {
                        look.contrast = 0
                    }
                    // (12 Dec, Pulkit: "put the live numbers in between c0 and e0") the live numbers on the top row of
                    // the picture, between the two corner numbers
                    if readoutOn && !showMore && !developing && !devSession {
                        readoutNumbers(pad: 4)
                            .frame(maxWidth: .infinity).allowsHitTesting(false).transition(.opacity)
                    } else {
                        Spacer()
                    }
                    if devSession {                               // (8 Dec) so it is never left on by accident
                        Text(devRunning ? "Dev session running" : "Dev session").font(R8.small.weight(.semibold))
                            .foregroundStyle(R8.accent).padding(.top, 12).allowsHitTesting(false)
                        Spacer()
                    }
                    cornerNumber(Self.lightWord(look.ev), on: look.ev != 0, what: "Light") {
                        look.ev = 0
                    }
                }

            }
        }
        .padding(.horizontal, 6)                  // the numbers stand where they stood on the picture, just higher
        .frame(maxWidth: .infinity).frame(height: 22)
    }

    private func cornerNumber(_ word: String, on: Bool, what: String, reset: @escaping () -> Void) -> some View {
        Text(word)
            .font(.system(size: 10, weight: .semibold, design: .monospaced)).kerning(0.6)   // (12 Dec) the same type as the live numbers beside it, so the top row reads as one strip
            .foregroundStyle(.white.opacity(0.45))
            .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
            .contentTransition(.numericText())
            .padding(.horizontal, 12).padding(.vertical, 12)
            .contentShape(Rectangle())
            .onTapGesture {
                guard on else { return }
                Haptics.notch()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { reset() }
                say("\(what) back to 0.")
            }
            .accessibilityLabel(what + " " + word.dropFirst())
            .accessibilityHint(on ? "Double tap to set it back to 0" : "")
            .accessibilityAddTraits(.isButton)
    }
    /// (7 Dec) the corner numbers: "C20", "C−15", "E−1", "E0.5"
    static func contrastWord(_ c: Float) -> String {
        let n = Int((c * 100).rounded()); return n < 0 ? "C−\(-n)" : "C\(n)"
    }
    static func lightWord(_ e: Float) -> String {
        let t = (abs(e) * 10).rounded() / 10
        let v = t == t.rounded() ? String(Int(t)) : String(format: "%.1f", t)
        return e < -0.04 ? "E−" + v : "E" + v
    }
    private func slid(_ s: PreviewUIView.Slide, _ d: Float) {
        let before = s == .contrast ? look.contrast : look.ev
        defer { slideHaptic(s, before, s == .contrast ? look.contrast : look.ev) }
        if s == .contrast {
            look.contrast = (max(-1, min(1, slideBase + d * 2)) * 20).rounded() / 20
            let n = Int((look.contrast * 100).rounded())
            readout = Readout(label: "Contrast", value: n > 0 ? "+\(n)" : n < 0 ? "−\(-n)" : "0", level: Double(look.contrast))
        } else {
            look.ev = (max(-2, min(2, slideBase + d * 4)) * 10).rounded() / 10
            readout = Readout(label: "Light", value: look.ev > 0 ? String(format: "+%.1f", look.ev) : look.ev < 0 ? String(format: "−%.1f", -look.ev) : "0.0", level: Double(look.ev) / 2)
        }
    }
    /// light: a tick every half stop; contrast: every 0.1; a firmer notch through zero; a soft bump at the ends
    private func slideHaptic(_ s: PreviewUIView.Slide, _ a: Float, _ b: Float) {
        guard a != b else { return }
        let lim: Float = s == .contrast ? 1 : 2, step: Float = s == .contrast ? 0.1 : 0.5
        if (b == 0 && a != 0) || a * b < 0 { Haptics.notch() }                    // back through zero
        else if abs(b) >= lim && abs(a) < lim { Haptics.edge() }                  // the end
        else if Int(floor(a / step + 0.001)) != Int(floor(b / step + 0.001)) { Haptics.tick() }   // every half stop
    }
    private func show(_ a: String, _ b: String) { readout = Readout(label: a, value: b); hideReadout() }
    private func hideReadout() {
        let r = readout
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { if readout == r && !look.compare { withAnimation(.easeOut(duration: 0.45)) { readout = nil } } }
    }

    // MARK: - the films
    /// the films the strip shows: "My films" (4 Dec), the starred ones, ten at most; the one in use is always there
    /// (9 Dec, Pulkit: "I don't think Instax should have all these filters, they aren't applicable unless (+) is clicked.
    /// Same applies with other camera modes") Reel 8 has every film. Every other camera shows only its own films, then
    /// "More films" at the row's end; picking that lays all the rest after them, for that camera, until the app is closed.
    @State private var allFilmsFor: Set<String> = []
    private var showsAllFilms: Bool { camID == "reel" || Cameras.named(camID).films.isEmpty || allFilmsFor.contains(camID) }
    /// how many films "More films" would add to this camera's row
    private var moreFilmsCount: Int {
        let own = Set(Cameras.named(camID).films.map { Films.replacedBy[$0] ?? $0 }).union([film.id])
        return Films.all.filter { !own.contains($0.id) }.count
    }
    private var visibleFilms: [Int] {
        // (8 Dec, Pulkit: "remove the 10 filter capping, navigating and unlocking the filters is painful") every film is on
        // every camera's row: the camera's own films first, in its order, then all the rest in the grid's order
        // (12 Dec, Pulkit: "there are duplicates of portra") several hidden films now stand in for the same film: each once
        var seenOwn = Set<String>()
        let own = Cameras.named(camID).films.map { Films.replacedBy[$0] ?? $0 }.filter { seenOwn.insert($0).inserted }
        if !showsAllFilms {
            var v = own.compactMap { id in Films.all.firstIndex { $0.id == id } }
            if !v.contains(filmIndex) { v.append(filmIndex) }        // a film picked from "More films" stays on the row
            return v
        }
        let first = Dictionary(own.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return Films.all.indices.sorted { a, b in
            let fa = first[Films.all[a].id], fb = first[Films.all[b].id]
            if let fa, let fb { return fa < fb }
            if fa != nil || fb != nil { return fa != nil }
            return Films.rank(Films.all[a].id) < Films.rank(Films.all[b].id)
        }
    }
    // (5 Dec, Pulkit picked A: "we should be selling vibe") the row under the picture shows vibes, not films. Films are
    // still there, inside the settings. Pulkit: "let's keep the existing state as a backup, just in case if we want to
    // revert": the film row is kept whole below; set vibeRow to false and the app is as it was.
    static let vibeRow = false          // (6 Dec, Pulkit: "let's revert to the previous filters") the films are back on the row; vibes come out from the left edge
    @AppStorage("recipeNow") private var recipeNow = ""
    /// the row's first place: whatever was set by hand (camera, film, sliders), kept when a vibe is picked so it can come back
    private static let mineID = UUID(uuidString: "5EE18000-0000-4000-8000-0000000000FF") ?? UUID()
    private var vibeIndex: Int {                         // 0 is "Mine"; then the vibes in order
        if let i = Vibes.all.firstIndex(where: { $0.id.uuidString == recipeNow }) { return i + 1 }
        return 0
    }
    private var vibeStrip: some View {
        FilmScrubber(names: ["Mine"] + Vibes.all.map { $0.recipe.name },
                     icons: ["slider.horizontal.3"] + Vibes.all.map { $0.icon },
                     index: Binding(get: { vibeIndex }, set: { i in pickVibe(i) }),
                     locked: recording,
                     onLocked: { say("Stop recording to change vibe.") },
                     onTapCurrent: { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showMore = true } })
    }
    private func pickVibe(_ i: Int) {
        guard i != vibeIndex, !recording else { return }
        if vibeIndex == 0 {                              // leaving your own settings: keep them for the way back
            let mine = Recipe(id: Self.mineID, name: "Mine", film: film.id, vals: RecipeCode.values(look), cam: camID)
            if let d = try? JSONEncoder().encode(mine) { UserDefaults.standard.set(d, forKey: "mineLook") }
        }
        if i == 0 {
            if let d = UserDefaults.standard.data(forKey: "mineLook"), let r = try? JSONDecoder().decode(Recipe.self, from: d) { useRecipe(r) }
            recipeNow = ""
        } else if Vibes.all.indices.contains(i - 1) {
            useRecipe(Vibes.all[i - 1].recipe)
        }
    }
    // MARK: - the vibes drawer (6 Dec)
    // Pulkit: "once you swipe, the quick vibes appear on the left side", as the list of chats comes out in the Claude app.
    // Drag right from the picture's left edge and the vibes follow the finger; let go past a little way and they stay.
    // Tap one: the camera, film and every slider are set at once and the drawer goes back. Tap the dark side, or drag the
    // drawer left, to close it. "Mine" brings back whatever you had set by hand before picking a vibe.
    private static let drawerW: CGFloat = 288
    private var drawerShown: CGFloat { vibesOpen ? 1 : min(1, vibePull / Self.drawerW) }
    @ViewBuilder private var vibeDrawer: some View {
        let shown = drawerShown
        if shown > 0 {
            ZStack(alignment: .leading) {
                Color.black.opacity(0.45 * shown).ignoresSafeArea()
                    .onTapGesture { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { vibesOpen = false; vibePull = 0 } }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Vibes").font(.title2.weight(.semibold))
                    Text("One tap sets the whole look").font(.footnote).foregroundStyle(R8.text.opacity(0.55)).padding(.bottom, 18)
                    ScrollView {
                        VStack(spacing: 6) {
                            drawerRow(name: "Mine", about: "What you set by hand", colours: [Color(white: 0.28), Color(white: 0.5)], on: vibeIndex == 0) { pickVibe(0) }
                            ForEach(Array(Vibes.all.enumerated()), id: \.offset) { i, v in
                                drawerRow(name: v.recipe.name, about: v.about, colours: v.colours, on: vibeIndex == i + 1) { pickVibe(i + 1) }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { vibesOpen = false }; showRecipes = true; tick() } label: {
                        Label("Your recipes", systemImage: "bookmark").font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity).frame(height: R8.round)
                            .containerGlass(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
                    }
                    .buttonStyle(GlassPress()).padding(.top, 10)
                }
                .foregroundStyle(R8.text)
                .padding(.horizontal, 18).padding(.top, 64).padding(.bottom, 34)
                .frame(width: Self.drawerW).frame(maxHeight: .infinity, alignment: .top)
                .background(Color(white: 0.07).ignoresSafeArea())
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 28, topTrailingRadius: 28, style: .continuous))
                .offset(x: -Self.drawerW * (1 - shown))
                .gesture(DragGesture(minimumDistance: 12).onChanged { v in
                    if vibesOpen, v.translation.width < 0 { vibePull = Self.drawerW + v.translation.width; vibesOpen = false }
                    else if !vibesOpen { vibePull = max(0, Self.drawerW + v.translation.width) }
                }.onEnded { v in
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { vibesOpen = v.translation.width > -70; vibePull = 0 }
                })
            }
            .transition(.identity)
        }
    }
    private func drawerRow(name: String, about: String, colours: [Color], on: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            action(); tick()
            withAnimation(.spring(response: 0.38, dampingFraction: 0.9).delay(0.12)) { vibesOpen = false; vibePull = 0 }
        } label: {
            HStack(spacing: 12) {
                HStack(spacing: 0) { colours[0]; colours[1] }
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? R8.accent : Color.white.opacity(0.1), lineWidth: on ? 2 : 1))
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(on ? R8.accent : R8.text)
                    Text(about).font(.caption).foregroundStyle(R8.text.opacity(0.55)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(R8.iconRow).foregroundStyle(R8.accent) }
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? Color.white.opacity(0.06) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("\(name). \(about)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The strip, as the Camera app's modes: drag it and let go, it settles on the film in the middle. Tap the film in use for its settings.
    private var filmStrip: some View {
        let vis = visibleFilms
        // (5 Dec, Pulkit: "the auto button automatically changes the filter by itself... people won't like it") the "Auto"
        // name that changed the film by the light is gone. The wand in the film tray fills the row with ten films instead.
        // (7 Dec, Pulkit: LUTs) the user's own LUTs follow the films; one goes over the film in use, a film picked takes it off
        let ls = Self.lutsOn ? luts : []
        // (14 Dec, Pulkit: "it just doesn't show which films have loaded") "More films" only where it really adds films
        let more = showsAllFilms || moreFilmsCount == 0 ? [String]() : ["More films"]
        let add = [String]()          // (12 Dec, Pulkit: "remove add luts from the main screen filter section") LUTs are added in All settings; the ones added still sit on the row
        return FilmScrubber(names: vis.map { Films.all[$0].name } + ls.map { $0.name } + more + add,
                     icons: vis.map { Films.all[$0].icon } + ls.map { _ in "camera.filters" } + more.map { _ in "plus" } + add.map { _ in "square.and.arrow.down" },
                     index: Binding(get: { if let j = ls.firstIndex(where: { $0.id == lutNow }) { return vis.count + j }; return vis.firstIndex(of: filmIndex) ?? 0 },
                                    set: { i in
                                        if vis.indices.contains(i) {
                                            // (8 Dec, Pulkit picked A) a film picked inside a look changes what is underneath; the look stays
                                            // on ("Umbra · edited"). A black and white look keeps to black and white films.
                                            if let r = lookRecipeNow, Films.all.first(where: { $0.id == r.film })?.family == "bw", Films.all[vis[i]].family != "bw" {
                                                say("\(lookNowName) stays black and white"); return
                                            }
                                            if vis[i] != filmIndex { swapFilmLook(to: Films.all[vis[i]].id) }
                                            filmIndex = vis[i]; lutNow = ""; if lookRecipeNow == nil { recipeNow = "" }; noteGearChange()
                                        }
                                        else if ls.indices.contains(i - vis.count) { lutNow = ls[i - vis.count].id; recipeNow = "" }
                                        else if !more.isEmpty, i == vis.count + ls.count {
                                            // "More films": the rest join the row after this camera's own; the film stays as it was
                                            let added = moreFilmsCount
                                            withAnimation(.easeOut(duration: 0.25)) { _ = allFilmsFor.insert(camID) }
                                            say(added == 1 ? "1 more film added to the row" : "\(added) more films added to the row")
                                        }
                                        else if !add.isEmpty, i == vis.count + ls.count + more.count {
                                            // "Add a LUT": the Files picker; the film stays as it was
                                            guard !recording else { say("Stop recording to add a LUT."); return }
                                            tick(); lutImporting = true
                                        }
                                    }),
                     locked: recording,
                     onLocked: { say("Stop recording to change film.") }, onTapCurrent: { openEdit() },
                     editIcon: showTweak ? nil : "slider.horizontal.3",
                     onPastEnd: showTweak ? nil : { d in cardPastEnd(d) })   // (7 Dec) rows slide again; past the end the card turns   // (7 Dec) not inside Edit itself: it would only open Edit again
    }

    /// (5 Dec, Pulkit: "aspect ratio selector on the left - flash on right") The picture's shape, on the picture's bottom
    /// left: it shows the shape in use, and a tap goes to the next (1:1, 4:3, 16:9).
    private var shapeButton: some View {
        Button {
            guard !recording else { say("Stop recording to change the shape."); return }
            // (7 Dec, Pulkit: "restrict the polaroid to 4:3... the image clips on 16:9") the instant print has one shape
            guard camID != "instant" else { say("Instant photos are always 4:3."); return }
            let all = Self.shapes.map { $0.0 }
            let i = all.firstIndex(of: shape) ?? 1
            let next = all[(i + 1) % all.count]
            turnPicture(wait: 0.12) { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { shape = next } }
            tick()
            // (5 Dec, Pulkit: "same treatment to 1:1") as the film-speed button: the numbers roll to the next shape and the
            // button stretches into a pill that says "shape" for two seconds, then draws back to a circle
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { shapeWord = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if shape == next { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { shapeWord = false } }
            }
        } label: {
            HStack(spacing: 5) {
                Text(shape).font(Self.sideFont)
                    .contentTransition(.numericText())
                // (14:05, Pulkit: "Free Shape with diff fonts look weird") "shape" in the same type as the shape's own name
                if shapeWord { Text("shape").font(Self.sideFont).transition(.opacity) }
            }
            .foregroundStyle(R8.text)
            .padding(.horizontal, shapeWord ? 14 : 0)
            .frame(minWidth: R8.round).frame(height: R8.round)   // (12 Dec) round, beside the film frame (was as wide as two)
            .barGlass(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Picture shape")
        .accessibilityValue(shape)
    }

    /// every film on the picture the camera sees now, as one image in Shots and in Photos (see TestSheet)
    /// another side or phone has other lenses: the zoom comes back inside what this one offers (a function of its own,
    /// so the camera screen's long list of reactions stays quick for the compiler)
    private func fitZoom(_ st: [CGFloat]) {
        let hi: CGFloat = st.last ?? 4, lo: CGFloat = st.first ?? 1
        let z: CGFloat = min(hi, max(lo, zoom))
        if z != zoom { zoomGoal = nil; zoom = z; cam.setZoom(z) }
    }
    /// (8 Dec) the colour check: one sheet per camera, every film on the same known picture, saved to Gallery and Photos
    private func makeColourCheck() {
        guard !recording, !developing, !testing else { return }
        testing = true
        Haptics.compare()
        say("Colour check: about a minute. Keep the app open.")
        Task {
            let sheets = await TestSheet.makeColourCheck(cam: cam, current: film, look: look) { say($0) }
            await MainActor.run {
                testing = false
                cam.renderer?.film = film; cam.renderer?.look = look
                guard !sheets.isEmpty else { say("Could not make the colour check."); return }
                for sh in sheets { shots.addPhoto(sh, film: "test sheet") }
                for (k, sh) in sheets.enumerated() {
                    Recorder.saveToPhotos(image: sh) { ok in
                        if k == sheets.count - 1 { DispatchQueue.main.async { say(ok ? "Colour check: \(sheets.count) sheets saved to Gallery and Photos" : "Colour check saved to Gallery") } }
                    }
                }
            }
        }
    }
    /// (10 Dec, Pulkit: yes) the 16mm self-test. Started only when the app was launched from Xcode: the test chart goes
    /// through 16mm once for each real film, is measured on the phone (ChartMeter) and the numbers are printed in Xcode,
    /// then said again in turn for a few minutes so they can be read. Camera, film and look come back as they were.
    @State private var selfTestRan = false
    @State private var testShown: UIImage?
    /// (11 Dec, Pulkit: "you do it") the test chart through Super 8 and then 16mm (film alone, Vision3 500T), each then held
    /// on the screen for two minutes so it can be captured from Xcode. Only in a build where ChartMeter.showMode is true.
    private func runShowTest() {
        guard !recording, !developing, !testing, cam.renderer != nil else { return }
        selfTestRan = true; testing = true
        let wasCam = camera, wasRecipe = recipeNow
        Task { @MainActor in
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            recipeNow = ""; FilmRenderer.chartClean = true; FilmRenderer.quietLog = true
            let chart = TestChart.image()
            var got: [(String, UIImage)] = []
            var liveLines: [String] = []
            for (c, film) in ChartMeter.showList {
                if camID != c { setCamera(Cameras.named(c)); await wait(1.8) }
                let wasFilm = filmIndex
                // (11 Dec) "500T@live" / "500T@hdr": not the chart but what the camera sees now, plain and with the HDR picture
                let live = film.hasSuffix("@live") || film.contains("@hdr") || film.contains("@wb") || film.hasSuffix("@split") || film.contains("@blur"), fid = film.components(separatedBy: "@")[0]
                if let i = Films.index(of: fid) { filmIndex = i }
                await wait(1.0)
                // (11 Dec, Pulkit away from home: "you render it there in the footage and check") "@photo": a frame of his own
                // iPhone video (a tube light on a wall, test_lamp.jpg) is developed as if in a dark room, and the share of
                // the picture blown to white is counted; "@lamp16" for the old lamp strength
                if film.contains("@photo") {
                    guard let url = Bundle.main.url(forResource: "test_lamp", withExtension: "jpg"), let im = UIImage(contentsOfFile: url.path),
                          let r = cam.beginDevelop(im) else { print("PHOTO \(film): could not open"); continue }
                    developRatio = r
                    FilmRenderer.testNight = true; FilmRenderer.testNoAE = true
                    if film.contains("@lamp16") { FilmRenderer.lampMax = 16 }
                    if let r = film.range(of: "@off") { FilmRenderer.testOff = String(film[r.upperBound...].prefix { $0.isLetter }) }   // "@offgbo": those held off
                    await wait(2.5)
                    var line = "PHOTO \(c) \(film): no picture"
                    if let g = await cam.renderer?.grab(), let cg = g.cgImage {
                        let W = 180, H = 320
                        var buf = [UInt8](repeating: 0, count: W * H * 4)
                        if let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
                            var b235 = 0, b200 = 0, top = 0.0, nTop = 0
                            for y in 0..<H { for x in 0..<W {
                                let o = (y * W + x) * 4, l = (Int(buf[o]) * 2126 + Int(buf[o + 1]) * 7152 + Int(buf[o + 2]) * 722) / 10000
                                if l > 235 { b235 += 1 }; if l > 200 { b200 += 1 }
                                if y < H / 3 { top += Double(l); nTop += 1 }      // CGContext rows start at the bottom: this is the lower part
                            } }
                            line = String(format: "PHOTO %@ %@: blown %.1f%%  bright %.1f%%", c, film, Double(b235) / Double(W * H) * 100, Double(b200) / Double(W * H) * 100)
                            _ = top; _ = nTop
                            // (11 Dec) round the lamp: the near ring (up to 6 dots out at this size) and the far ring (6-25), with
                            // test_ring.png marking them; the photo itself reads near 132, far 99, lamp 248
                            if let ru = Bundle.main.url(forResource: "test_ring", withExtension: "png"), let ri = UIImage(contentsOfFile: ru.path)?.cgImage {
                                let RW = 360, RH = 640
                                var o = [UInt8](repeating: 0, count: RW * RH * 4), m = [UInt8](repeating: 0, count: RW * RH * 4)
                                let cs = CGColorSpaceCreateDeviceRGB(), bi = CGImageAlphaInfo.premultipliedLast.rawValue
                                CGContext(data: &o, width: RW, height: RH, bitsPerComponent: 8, bytesPerRow: RW * 4, space: cs, bitmapInfo: bi)?.draw(cg, in: CGRect(x: 0, y: 0, width: RW, height: RH))
                                CGContext(data: &m, width: RW, height: RH, bitsPerComponent: 8, bytesPerRow: RW * 4, space: cs, bitmapInfo: bi)?.draw(ri, in: CGRect(x: 0, y: 0, width: RW, height: RH))
                                var sn = 0.0, nn = 0.0, sf = 0.0, nf = 0.0, sc = 0.0, nc = 0.0
                                for k in 0..<(RW * RH) {
                                    let q = k * 4, l = (Double(o[q]) * 0.2126 + Double(o[q + 1]) * 0.7152 + Double(o[q + 2]) * 0.0722)
                                    if m[q] > 128 { sn += l; nn += 1 }; if m[q + 1] > 128 { sf += l; nf += 1 }; if m[q + 2] > 128 { sc += l; nc += 1 }
                                }
                                line += String(format: " | lamp %.0f  near ring %.0f  far ring %.0f   (photo: 248 / 132 / 99)", sc / max(1, nc), sn / max(1, nn), sf / max(1, nf))
                            }
                        }
                    }
                    liveLines.append(line); print(line)
                    FilmRenderer.testNight = false; FilmRenderer.testNoAE = false; FilmRenderer.lampMax = 4; FilmRenderer.testOff = ""
                    cam.endDevelop()
                    continue
                }
                if live {
                    let wasHDR = hdrPicture
                    FilmRenderer.chartClean = false
                    hdrPicture = film.contains("@hdr"); cam.reconfigure()
                    // (11 Dec, Pulkit: "is wb working?") "@wb1" sun, "@wb2" cloud, "@wb3" lamp, "@wb0" auto: the camera's own colour read
                    if let r = film.range(of: "@wb"), let m = Int(film[r.upperBound...]) { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { cam.setWhiteBalance(m) } }
                    // (11 Dec) the app's slow old-camera exposure held off, and a longer wait: at 6 s it was still easing after
                    // the switch, so plain and HDR were not read on equal terms
                    FilmRenderer.testNoAE = true
                    // (11 Dec) "@split": the same view with green in the dark parts and cream in the bright parts
                    let wasLook = look
                    if film.hasSuffix("@split") { look.lab.shHue = 0; look.lab.shAmt = 0.8; look.lab.liHue = -0.6; look.lab.liAmt = 0.8 }
                    if film.contains("@no85") { look.lab.no85 = true } else if film.contains("@w85") { look.lab.no85 = false }   // (11 Dec) a lamp film without / with the 85 filter
                    FilmRenderer.testNoDarkSmooth = film.contains("@nosm")    // (11 Dec) HDR dark smoothing off, to compare
                    if let r = film.range(of: "@off") { FilmRenderer.testOff = String(film[r.upperBound...].prefix { $0.isLetter }) }   // (11 Dec) "@offgbo..": held off
                    defer { FilmRenderer.testOff = "" }
                    if film.contains("@lamp16") { FilmRenderer.lampMax = 16 }        // (11 Dec) the old lamp, to compare
                    defer { FilmRenderer.lampMax = 4 }
                    defer { FilmRenderer.testNoDarkSmooth = false }
                    defer { look = wasLook }
                    // (11 Dec) "@blur0" / "@blur1": while Pulkit pans the phone, how much fine detail is left, blur off and on
                    if film.contains("@blur") {
                        let wasBlur = FilmRenderer.motionBlur
                        FilmRenderer.motionBlur = film.hasSuffix("@blur1"); FilmRenderer.testNoAE = true
                        await wait(3)
                        var hfs: [Double] = []
                        for _ in 0..<16 {
                            if let g = await cam.renderer?.grab(), let p = ChartMeter.pixels(g) {
                                var hf = 0.0, n = 0.0
                                for y in stride(from: 0, to: 1536, by: 8) { for x in stride(from: 0, to: 1148, by: 4) {
                                    let o = (y * 1152 + x) * 4
                                    hf += abs(Double(p[o + 1]) - Double(p[o + 5])); n += 1
                                } }
                                hfs.append(hf / n)
                            }
                            await wait(0.4)
                        }
                        hfs.sort()
                        liveLines.append(String(format: "PAN %@ fine detail: least %.2f middle %.2f most %.2f | %@", film, hfs.first ?? 0, hfs.isEmpty ? 0 : hfs[hfs.count / 2], hfs.last ?? 0, FilmRenderer.lastBlur))
                        print(liveLines.last!)
                        FilmRenderer.motionBlur = wasBlur; FilmRenderer.testNoAE = false
                        if hdrPicture != wasHDR { hdrPicture = wasHDR; cam.reconfigure() }
                        FilmRenderer.chartClean = true
                        filmIndex = wasFilm; await wait(0.4)
                        continue
                    }
                    FilmRenderer.lastRaw = ""; FilmRenderer.rawProbe = true
                    await wait(12)
                    let r0 = cam.readout
                    if !FilmRenderer.lastRaw.isEmpty { liveLines.append("RAW \(film) \(film.contains("@wb") ? CameraModel.lastWB : "") match \(FilmRenderer.lastHdrMatch) space \(CameraModel.lastSpace) iso \(r0?.iso ?? 0) 1/\(r0.map { $0.shutter > 0 ? Int((1 / $0.shutter).rounded()) : 0 } ?? 0) \(FilmRenderer.lastRaw)"); print(liveLines.last!) }
                    FilmRenderer.rawProbe = false
                    if let g = await cam.renderer?.grab() {
                        got.append((c + " " + film, g))
                        if let px = ChartMeter.pixels(g) {
                            var ls: [Int] = []; ls.reserveCapacity(1152 * 1536 / 16)
                            var mx = 0
                            for y in stride(from: 0, to: 1536, by: 4) { for x in stride(from: 0, to: 1152, by: 4) {
                                let o = (y * 1152 + x) * 4, l = (Int(px[o]) * 2126 + Int(px[o + 1]) * 7152 + Int(px[o + 2]) * 722) / 10000
                                ls.append(l); mx = max(mx, max(Int(px[o]), max(Int(px[o + 1]), Int(px[o + 2]))))
                            } }
                            // (11 Dec) the finished picture's colour in its darkest tenth and in the 10-30% band (R,G,B of 255)
                            var bands = [[Int]](repeating: [0, 0, 0, 0], count: 3)
                            let s10 = ls.sorted()[ls.count / 10], s30 = ls.sorted()[ls.count * 3 / 10], s90 = ls.sorted()[ls.count * 9 / 10]
                            for y in stride(from: 0, to: 1536, by: 4) { for x in stride(from: 0, to: 1152, by: 4) {
                                let o = (y * 1152 + x) * 4, l = (Int(px[o]) * 2126 + Int(px[o + 1]) * 7152 + Int(px[o + 2]) * 722) / 10000
                                let b = l <= s10 ? 0 : (l <= s30 ? 1 : (l > s90 ? 2 : -1))
                                if b >= 0 { bands[b][0] += Int(px[o]); bands[b][1] += Int(px[o + 1]); bands[b][2] += Int(px[o + 2]); bands[b][3] += 1 }
                            } }
                            let shade = bands.map { b in b[3] > 0 ? "\(b[0] / b[3]),\(b[1] / b[3]),\(b[2] / b[3])" : "-" }.joined(separator: " ")
                            // (11 Dec) blotches in the dark: 8x8 patch averages (grain averages out), how far each dark patch is from
                            // its right and lower neighbours
                            var bm = [Int](repeating: 0, count: 144 * 192)
                            for by in 0..<192 { for bx in 0..<144 {
                                var t = 0
                                for y in stride(from: by * 8, to: by * 8 + 8, by: 2) { for x in stride(from: bx * 8, to: bx * 8 + 8, by: 2) {
                                    let o = (y * 1152 + x) * 4; t += (Int(px[o]) * 2126 + Int(px[o + 1]) * 7152 + Int(px[o + 2]) * 722) / 10000 } }
                                bm[by * 144 + bx] = t / 16 } }
                            let s20 = ls.sorted()[ls.count / 5]
                            var bd = 0, bn = 0
                            for by in 0..<191 { for bx in 0..<143 where bm[by * 144 + bx] <= s20 {
                                bd += abs(bm[by * 144 + bx] - bm[by * 144 + bx + 1]) + abs(bm[by * 144 + bx] - bm[(by + 1) * 144 + bx]); bn += 2 } }
                            let blotch = bn > 0 ? String(format: "%.2f", Double(bd) / Double(bn)) : "-"
                            // (11 Dec, red blotches in the dark with HDR) dark dots that are strongly red, per 1000
                            var redN = 0
                            for k in stride(from: 0, to: 1152 * 1536, by: 4) {
                                let o = k * 4, r = Int(px[o]), g = Int(px[o + 1]), b = Int(px[o + 2])
                                if r > 35 && r > g * 2 && r > b * 2 && r < 160 { redN += 1 }
                            }
                            let redDark = String(format: "%.1f", Double(redN) / Double(1152 * 1536 / 4) * 1000)
                            ls.sort()
                            let r = cam.readout
                            liveLines.append("LIVE \(c) \(film) hdr \(cam.hdr ? 1 : 0) iso \(r?.iso ?? 0) shutter 1/\(r.map { $0.shutter > 0 ? Int((1 / $0.shutter).rounded()) : 0 } ?? 0) | brightness of 255: 5% \(ls[ls.count / 20]) half \(ls[ls.count / 2]) 95% \(ls[ls.count * 19 / 20]) 99.5% \(ls[ls.count * 199 / 200]) top \(mx) | over 215: \(ls.filter { $0 > 215 }.count * 1000 / ls.count) per 1000 | rgb 0-10% 10-30% top10%: \(shade) | dark blotch \(blotch) | red dots \(redDark) per 1000 | SPEED \(FilmRenderer.lastSpeed) heat \(ProcessInfo.processInfo.thermalState.rawValue)")
                            print(liveLines.last!)
                        }
                    }
                    if film.contains("@wb") { cam.setWhiteBalance(whiteBalance) }
                    hdrPicture = wasHDR; FilmRenderer.testNoAE = false; FilmRenderer.testOff = ""; cam.reconfigure(); await wait(1.5)
                    FilmRenderer.chartClean = true
                } else if cam.beginDevelop(chart) != nil {
                    await wait(4)
                    if let g = await cam.renderer?.grab() { got.append((c + " " + film, g)) }
                    cam.endDevelop()
                }
                filmIndex = wasFilm
                await wait(0.4)
            }
            FilmRenderer.chartClean = false; recipeNow = wasRecipe
            if camID != wasCam.id { setCamera(wasCam) }
            for round in 0..<2 { for (c, g) in got {
                testShown = g
                for k in 0..<9 { if !liveLines.isEmpty { let n = k % liveLines.count; print("\(n + 1)/\(liveLines.count) " + liveLines[n]) } else { print("SHOW \(c) round \(round)") }; await wait(5) }
            } }
            testShown = nil; testing = false; FilmRenderer.quietLog = false
            print("SHOW over")
        }
    }
    /// (11 Dec) films a short clip on each camera and film in ChartMeter.speedList (thrown away afterwards) and prints the
    /// speed it really got against the speed it should have; then 8mm B once more without the crash-safe pieces
    private func runSpeedTest() {
        guard !recording, !developing, !testing, cam.renderer != nil else { return }
        selfTestRan = true; testing = true
        let wasCam = camera, wasFilm = filmIndex
        Task { @MainActor in
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            var lines: [String] = []
            var runs = ChartMeter.speedList.map { ($0.0, $0.1, true) }
            if !ChartMeter.speedBlur { runs.append(("super8", "500T_B", false)) }
            let wasBlur = FilmRenderer.motionBlur
            if ChartMeter.speedBlur { FilmRenderer.motionBlur = true }        // (11 Dec) the film shutter's smear on, to see its cost
            for (c, film, frag) in runs {
                if camID != c { setCamera(Cameras.named(c)); await wait(2) }
                if let i = Films.index(of: film) { filmIndex = i }
                await wait(2.5)
                Recorder.fragments = frag
                var began = false
                cam.startRecording(fps: fps) { ok in began = ok }
                await wait(9); let sp = FilmRenderer.lastSpeed
                var gone = false
                cam.stopRecording { url in if let url { try? FileManager.default.removeItem(at: url) }; DispatchQueue.main.async { gone = true } }
                for _ in 0..<50 where !gone { await wait(0.1) }
                lines.append("SPEED \(c) \(film) wants \(fps)/s | \(sp) | clip: \(Recorder.lastStats)" + (FilmRenderer.motionBlur ? " | " + FilmRenderer.lastBlur : ""))
                print(lines.last!)
                await wait(1.5)
            }
            Recorder.fragments = true; FilmRenderer.motionBlur = wasBlur
            if camID != wasCam.id { setCamera(wasCam) }
            filmIndex = wasFilm
            testing = false
            for turn in 0..<60 { await wait(5); print("\(turn % lines.count + 1)/\(lines.count) " + lines[turn % lines.count]) }
        }
    }
    /// (11 Dec, Pulkit: "random things breaking or not functioning as they are supposed to"; white balance had never worked
    /// and no audit saw it) Every camera control is switched on the phone and what it should change is measured: the
    /// finished picture (brightness, spread, colour, fine detail, a small thumbnail to compare) and what the camera itself
    /// reports. Each prints PASS or FAIL with its numbers; everything is put back as it was.
    /// (16 Dec, Pulkit: "build a test for you so that I can point my camera at the sky ... and you can do the testing by
    /// yourself") one tap, then hold the phone still on a grey sky or wall: every film in turn, the look reset to plain, the
    /// finished picture's colour measured in its dark, middle and bright parts, and for 8 seconds how much its warmth and
    /// green swing (the viewfinder drift). The lines are printed in Xcode, then again every 5 seconds for 2 minutes.
    /// Film and look come back as they were. Nothing is saved.
    private func runLiveTest() {
        guard !recording, !developing, !testing, cam.renderer != nil else { return }
        testing = true
        // (16 Dec, the first unattended run: the phone's screen locked part-way and the camera stopped, so the last films measured
        // one frozen picture twice) the screen is kept awake while a test runs
        UIApplication.shared.isIdleTimerDisabled = true
        let wasLook = look, wasFilm = filmIndex
        Task { @MainActor in
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            struct B { var r = 0.0, g = 0.0, b = 0.0, n = 0.0 }
            func bands() async -> [B]? {
                guard let im = await cam.renderer?.grab(), let p = ChartMeter.pixels(im) else { return nil }
                var out = [B](repeating: B(), count: 3)
                for y in stride(from: 0, to: 1536, by: 4) { for x in stride(from: 0, to: 1152, by: 4) {
                    let o = (y * 1152 + x) * 4
                    let r = Double(p[o]), g = Double(p[o + 1]), b = Double(p[o + 2]), l = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    let k = l < 8 ? -1 : l < 60 ? 0 : l < 150 ? 1 : l < 245 ? 2 : -1
                    if k >= 0 { out[k].r += r; out[k].g += g; out[k].b += b; out[k].n += 1 }
                } }
                return out
            }
            func m(_ b: B) -> String { b.n < 50 ? "-" : String(format: "%.0f %.0f %.0f", b.r / b.n, b.g / b.n, b.b / b.n) }
            // (16 Dec, Pulkit: "it did not show me a progress screen") the progress stays on screen the whole time
            withAnimation { toast = "Colour test: hold still on the sky or a grey wall" }
            await wait(3)
            look = Look(); await wait(1)
            var lines: [String] = []
            let ids = ["P400", "VELVIA", "50D", "500T", "200T", "X400"]
            for (n, id) in ids.enumerated() {
                guard let i = Films.index(of: id) else { continue }
                withAnimation { toast = "Colour test \(n + 1) of \(ids.count): \(FilmRenderer.r16Name(id)). Hold still" }
                filmIndex = i; await wait(4.5)
                var acc = [B](repeating: B(), count: 3)
                var wLo = 1e9, wHi = -1e9, gLo = 1e9, gHi = -1e9
                for _ in 0..<16 {
                    if let b = await bands() {
                        for j in 0..<3 { acc[j].r += b[j].r; acc[j].g += b[j].g; acc[j].b += b[j].b; acc[j].n += b[j].n }
                        let n = b[1].n + b[2].n
                        if n > 50 {
                            let r = (b[1].r + b[2].r) / n, g = (b[1].g + b[2].g) / n, bl = (b[1].b + b[2].b) / n
                            let w = r - bl, gr = g - (r + bl) / 2
                            wLo = min(wLo, w); wHi = max(wHi, w); gLo = min(gLo, gr); gHi = max(gHi, gr)
                        }
                    }
                    await wait(0.5)
                }
                let l = String(format: "LIVE %@: dark %@ | mid %@ | bright %@ | swing warm %.1f green %.1f | %@", id, m(acc[0]), m(acc[1]), m(acc[2]),
                               wHi - wLo, gHi - gLo, CameraModel.lastDiag)
                lines.append(l); print(l)
            }
            filmIndex = wasFilm; await wait(1); look = wasLook
            testing = false
            UIApplication.shared.isIdleTimerDisabled = false
            UserDefaults.standard.set(lines, forKey: "liveTestLines")   // printed again at every launch, so they can be read in Xcode
            withAnimation { toast = "Colour test done. You can move the phone" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { withAnimation { if toast?.hasPrefix("Colour test done") == true { toast = nil } } }
            for _ in 0..<120 { for l in lines { print(l) }; await wait(5) }
        }
    }
    /// (16 Dec, Pulkit: "build a testing system that you can run that compares yesterday's result vs today's") one tap, hold
    /// still: every film, your own look as it is, shown with yesterday's colour handling and today's in turn (twice each,
    /// alternating, so a change in the light falls on both), each measured over 3 seconds: colour strength, contrast, the
    /// darkest and brightest tones, and the colour of the middle tones. Printed in Xcode and kept for the next launch.
    private func runCompareTest() {
        guard !recording, !developing, !testing, cam.renderer != nil else { return }
        testing = true
        // (16 Dec, the first unattended run: the phone's screen locked part-way and the camera stopped, so the last films measured
        // one frozen picture twice) the screen is kept awake while a test runs
        UIApplication.shared.isIdleTimerDisabled = true
        let wasFilm = filmIndex
        Task { @MainActor in
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            struct M { var sat = 0.0, con = 0.0, lo = 0.0, hi = 0.0, r = 0.0, g = 0.0, b = 0.0, n = 0.0 }
            func measure() async -> M? {
                guard let im = await cam.renderer?.grab(), let p = ChartMeter.pixels(im) else { return nil }
                var m = M(); var ls: [Double] = []; ls.reserveCapacity(30000); var sq = 0.0, mid = 0.0
                for y in stride(from: 40, to: 1496, by: 5) { for x in stride(from: 30, to: 1122, by: 5) {
                    let o = (y * 1152 + x) * 4
                    let r = Double(p[o]), g = Double(p[o + 1]), b = Double(p[o + 2]), l = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    ls.append(l); sq += l * l
                    if l > 40 && l < 215 { m.sat += max(r, g, b) - min(r, g, b); mid += 1; m.r += r; m.g += g; m.b += b }
                } }
                ls.sort(); let n = Double(ls.count), mean = ls.reduce(0, +) / n
                m.con = (sq / n - mean * mean).squareRoot(); m.lo = ls[Int(n * 0.02)]; m.hi = ls[Int(n * 0.98)]
                if mid > 0 { m.sat /= mid; m.r /= mid; m.g /= mid; m.b /= mid }
                m.n = 1; return m
            }
            func avg(_ k: Int) async -> M {
                var t = M()
                for _ in 0..<k { if let m = await measure() { t.sat += m.sat; t.con += m.con; t.lo += m.lo; t.hi += m.hi; t.r += m.r; t.g += m.g; t.b += m.b; t.n += 1 }; await wait(0.4) }
                let n = max(1, t.n); return M(sat: t.sat / n, con: t.con / n, lo: t.lo / n, hi: t.hi / n, r: t.r / n, g: t.g / n, b: t.b / n, n: n)
            }
            func f(_ m: M) -> String { String(format: "colour %.1f contrast %.1f dark %.0f bright %.0f mid %.0f %.0f %.0f", m.sat, m.con, m.lo, m.hi, m.r, m.g, m.b) }
            withAnimation { toast = "Yesterday vs today: hold still on any scene" }
            await wait(3)
            let ids = ["P400", "VELVIA", "50D", "500T", "200T", "X400"]
            var lines: [String] = []
            for (n, id) in ids.enumerated() {
                guard let i = Films.index(of: id) else { continue }
                filmIndex = i
                var ys: [M] = [], ts: [M] = []
                for rep in 0..<2 {
                    for yesterday in [true, false] {
                        withAnimation { toast = "Yesterday vs today \(n + 1) of \(ids.count): \(FilmRenderer.r16Name(id)), \(rep * 2 + (yesterday ? 1 : 2)) of 4. Hold still" }
                        FilmRenderer.yesterdayColour = yesterday
                        await wait(3)
                        let m = await avg(6)
                        if yesterday { ys.append(m) } else { ts.append(m) }
                    }
                }
                func mean(_ a: [M]) -> M { let k = Double(a.count); return M(sat: a.map(\.sat).reduce(0, +) / k, con: a.map(\.con).reduce(0, +) / k, lo: a.map(\.lo).reduce(0, +) / k, hi: a.map(\.hi).reduce(0, +) / k, r: a.map(\.r).reduce(0, +) / k, g: a.map(\.g).reduce(0, +) / k, b: a.map(\.b).reduce(0, +) / k, n: k) }
                let y = mean(ys), t = mean(ts)
                let l = String(format: "CMP %@: yesterday %@ | today %@ | change colour %+.1f%% contrast %+.1f%%", id, f(y), f(t),
                               (t.sat / max(y.sat, 0.1) - 1) * 100, (t.con / max(y.con, 0.1) - 1) * 100)
                lines.append(l); print(l)
            }
            FilmRenderer.yesterdayColour = false
            filmIndex = wasFilm
            testing = false
            UIApplication.shared.isIdleTimerDisabled = false
            UserDefaults.standard.set(lines, forKey: "liveTestLines")
            withAnimation { toast = "Yesterday vs today done. You can move the phone" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { withAnimation { if toast?.hasPrefix("Yesterday vs today done") == true { toast = nil } } }
            for _ in 0..<120 { for l in lines { print(l) }; await wait(5) }
        }
    }
    private func runButtonCheck() {
        guard !recording, !developing, !testing, cam.renderer != nil else { return }
        // (14 Dec, Pulkit: "repair 8mm ... check everything") the camera this build's button check runs on
        if camID != ChartMeter.buttonCam { setCamera(Cameras.named(ChartMeter.buttonCam)) }
        selfTestRan = true; testing = true
        let wasLook = look, wasFilm = filmIndex, wasFps = fps, wasWB = whiteBalance, wasSteady = steady, wasHDR = hdrPicture, wasZoom = zoom
        Task { @MainActor in
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            struct St { var l = 0.0, r = 0.0, g = 0.0, b = 0.0, sd = 0.0, hf = 0.0; var px: [UInt8] = [] }
            func stats() async -> St? {
                guard let im = await cam.renderer?.grab(), let p = ChartMeter.pixels(im) else { return nil }
                var s = St(); var n = 0.0, sq = 0.0
                for y in stride(from: 0, to: 1536, by: 6) { for x in stride(from: 0, to: 1150, by: 6) {
                    let o = (y * 1152 + x) * 4
                    let r = Double(p[o]), g = Double(p[o + 1]), b = Double(p[o + 2]), l = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    let o2 = o + 4, l2 = 0.2126 * Double(p[o2]) + 0.7152 * Double(p[o2 + 1]) + 0.0722 * Double(p[o2 + 2])
                    s.r += r; s.g += g; s.b += b; s.l += l; sq += l * l; s.hf += abs(l - l2); n += 1
                } }
                s.r /= n; s.g /= n; s.b /= n; s.l /= n; s.hf /= n; s.sd = (max(0, sq / n - s.l * s.l)).squareRoot()
                for y in stride(from: 24, to: 1536, by: 48) { for x in stride(from: 24, to: 1152, by: 48) { s.px.append(p[(y * 1152 + x) * 4 + 1]) } }
                return s
            }
            func diff(_ a: St, _ b: St) -> Double { zip(a.px, b.px).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(max(1, a.px.count)) }
            var out: [String] = []
            func rep(_ name: String, _ ok: Bool, _ detail: String) { let l = "BTN \(ok ? "PASS" : "FAIL") \(name): \(detail)"; out.append(l); print(l) }
            func f(_ v: Double) -> String { String(format: "%.1f", v) }
            await wait(2)
            // (14 Dec) after the switch to the check's camera the first pictures can take a moment: tried for up to 10 seconds
            var first: St? = nil
            for _ in 0..<10 { first = await stats(); if first != nil { break }; await wait(1) }
            guard let base = first else { testing = false; print("BTN could not read the picture (app open and phone unlocked?)"); return }
            // the sliders
            look.ev = 1; await wait(1.8)
            if let s = await stats() { rep("Brightness slider", s.l > base.l * 1.08, "middle \(f(base.l)) -> \(f(s.l))") }
            look = wasLook; await wait(1.5)
            // (14 Dec) measured against a fresh picture just before: the first run's base was taken while the camera was still
            // settling (colour 4747 K -> 3202 K), and the scene's own change read as the slider failing
            let cBase = await stats() ?? base
            look.contrast = 1; await wait(1.5)
            if let s = await stats() { rep("Contrast slider", s.sd > cBase.sd * 1.06, "spread \(f(cBase.sd)) -> \(f(s.sd))") }
            look = wasLook; await wait(1.2)
            look.filter = 1; await wait(1.5)
            if let s = await stats() { rep("Warmth slider", (s.r - s.b) > (base.r - base.b) + 4, "red-blue \(f(base.r - base.b)) -> \(f(s.r - s.b))") }
            look = wasLook; await wait(1.2)
            look.grain = 1; await wait(1.5)
            if let s = await stats() { rep("Grain slider", s.hf > base.hf * 1.08, "fine detail \(f(base.hf)) -> \(f(s.hf))") }
            look = wasLook; await wait(1.2)
            // white balance (Lamp against Auto)
            cam.setWhiteBalance(3); await wait(2.5)
            if let s = await stats() { rep("Colour of the light (Lamp)", (s.b - s.r) > (base.b - base.r) + 4, "blue-red \(f(base.b - base.r)) -> \(f(s.b - s.r))") }
            cam.setWhiteBalance(1); await wait(2.5)
            if let s = await stats() { let l = "BTN INFO Colour of the light (Sun): blue-red \(f(base.b - base.r)) -> \(f(s.b - s.r)) (moves only where the light is not daylight)"; out.append(l); print(l) }
            cam.setWhiteBalance(wasWB); await wait(1.5)
            // exposure lock
            look.autoExposure = false; await wait(1.5)
            let iso0 = cam.testState["iso"] ?? 0; await wait(2)
            let st = cam.testState
            rep("Exposure lock", st["locked"] == 1 && abs((st["iso"] ?? 0) - iso0) < 1, "camera locked \(Int(st["locked"] ?? -1)), ISO \(Int(iso0)) -> \(Int(st["iso"] ?? 0))")
            look = wasLook; await wait(1.5)
            // tap to focus (the camera's own point; the back camera's grid lies on its side)
            cam.focus(at: CGPoint(x: 0.2, y: 0.3)); await wait(1)
            let fs = cam.testState
            rep("Tap to focus", abs((fs["fx"] ?? 0) - 0.3) < 0.05 && abs((fs["fy"] ?? 0) - 0.8) < 0.05, "focus point \(f((fs["fx"] ?? 0) * 100))%, \(f((fs["fy"] ?? 0) * 100))%")
            cam.centreMetering(); await wait(1)
            // zoom steps
            let base1 = await stats()
            for z in cam.zoomStops where z != 1 {
                cam.setZoom(z); await wait(2.2)
                let zs = cam.testState
                if let s = await stats(), let b1 = base1 {
                    let want = Double(z) * (zs["zoomBase"] ?? 1)
                    rep("Zoom \(z)x", abs((zs["zoom"] ?? 0) - want) < 0.15 && diff(s, b1) > 6, "camera zoom \(f(zs["zoom"] ?? 0)) (want \(f(want))), picture changed \(f(diff(s, b1)))")
                }
            }
            cam.setZoom(wasZoom); await wait(1.5)
            // film change
            if let other = Films.index(of: film.id == "VELVIA" ? "P400" : "VELVIA") {
                filmIndex = other; await wait(2)
                if let s = await stats() { let d = abs(s.r - base.r) + abs(s.g - base.g) + abs(s.b - base.b); rep("Film change", d > 4 || diff(s, base) > 4, "colour moved \(f(d))") }
                filmIndex = wasFilm; await wait(1.5)
            }
            // (14 Dec, task #54) every real negative film runs as a split film (its film, print, grain and edge tables), push 1
            // switches to its pushed tables, and another print changes the picture
            // (14 Dec) from the plain film (no push, Original print): his own look had push 1 and the Deep print on
            look.lab.push = 0; look.lab.print = 0; await wait(1.2)
            for id in ["500T", "50D", "200T", "P400", "X400"] {
                guard let i = Films.index(of: id) else { rep("Real film \(id)", false, "not in the film list"); continue }
                filmIndex = i; await wait(2)
                let want = FilmRenderer.r16Name(id), got = FilmRenderer.lastSplit
                rep("Real film \(id)", got == want + "@", "split tables \(got.isEmpty ? "none" : got)")
            }
            if let i = Films.index(of: "500T") {
                filmIndex = i; await wait(1.5)
                let p0 = await stats()
                look.lab.push = 1; await wait(2)
                rep("Push 1 (500T)", FilmRenderer.lastSplit.hasPrefix("500Tp1@"), "split tables \(FilmRenderer.lastSplit)")
                look.lab.push = 0; await wait(1.2)
                if let pi = Lab.prints.firstIndex(where: { $0.tag == "ue" }) {
                    look.lab.print = pi; await wait(2)
                    if let s = await stats(), let b = p0 { rep("Print Deep (500T)", FilmRenderer.lastSplit == "500T@ue" && diff(s, b) > 1.5, "split tables \(FilmRenderer.lastSplit), picture changed \(f(diff(s, b)))") }
                    look = wasLook; await wait(1.2)
                }
                filmIndex = wasFilm; await wait(1.5)
            }
            // frame speed
            let otherFps = fps == 24 ? 18 : 24
            fps = otherFps; cam.setFPS(otherFps); await wait(6.5)
            let sp = FilmRenderer.lastSpeed
            let got = Double(sp.split(separator: " ").dropFirst().first?.split(separator: "/").first ?? "") ?? 0
            rep("Frame speed \(otherFps)", abs(got - Double(otherFps)) < 1.5, "film \(f(got)) a second")
            fps = wasFps; cam.setFPS(wasFps); await wait(2)
            // light (torch)
            if cam.hasLight {
                cam.setTorch(true); await wait(1.5)
                rep("Light", cam.testState["torch"] == 1, "torch on \(Int(cam.testState["torch"] ?? -1))")
                cam.setTorch(false); await wait(1)
            }
            // steady
            steady = true; cam.reconfigure(); await wait(3)
            rep("Steady", cam.testState["steady"] == 1, "stabilising \(Int(cam.testState["steady"] ?? -1))")
            steady = wasSteady; cam.reconfigure(); await wait(3)
            // HDR (test switch)
            hdrPicture = true; cam.reconfigure(); await wait(3.5)
            rep("HDR switch", cam.hdr, "HDR picture \(cam.hdr ? 1 : 0)")
            hdrPicture = wasHDR; cam.reconfigure(); await wait(3)
            // front camera
            let b2 = await stats()
            cam.flip(); await wait(3.5)
            if let s = await stats(), let b = b2 { rep("Front camera", cam.testState["front"] == 1 && diff(s, b) > 8, "front \(Int(cam.testState["front"] ?? -1)), picture changed \(f(diff(s, b)))") }
            cam.flip(); await wait(3.5)
            rep("Back camera again", cam.testState["front"] == 0, "front \(Int(cam.testState["front"] ?? -1))")
            // a short clip
            var began = false
            cam.startRecording(fps: fps) { ok in began = ok }
            await wait(3.5)
            var gone = false
            cam.stopRecording { url in if let url { try? FileManager.default.removeItem(at: url) }; DispatchQueue.main.async { gone = true } }
            for _ in 0..<40 where !gone { await wait(0.1) }
            rep("Record a clip", began && Recorder.lastStats.contains("written") && !Recorder.lastStats.contains("written 0 "), Recorder.lastStats)
            look = wasLook; filmIndex = wasFilm
            testing = false
            let fails = out.filter { $0.contains(" FAIL ") }
            let sum = "BTN SUMMARY \(out.count - fails.count) pass, \(fails.count) fail" + (fails.isEmpty ? "" : ": " + fails.map { $0.components(separatedBy: ":")[0].replacingOccurrences(of: "BTN FAIL ", with: "") }.joined(separator: ", "))
            FilmRenderer.quietLog = true     // only the results from here, so they can be read
            print(sum)
            for turn in 0..<80 { await wait(4); print(sum); print("\(turn % out.count + 1)/\(out.count) " + out[turn % out.count]) }   // (14 Dec) the summary every turn, so it can always be read
        }
    }
    /// (12 Dec 14:30) the film fingerprint measurement (FingerprintTest), once, when launched from Xcode
    private func runFingerprint() {
        guard FingerprintTest.on, !FingerprintTest.ran, ChartMeter.debugged, !recording, !developing, cam.renderer != nil else { return }
        FingerprintTest.run(cam: cam) { }
    }
    private func runSelfTest() {
        guard ChartMeter.runOnLaunch, !selfTestRan, ChartMeter.debugged, UserDefaults.standard.object(forKey: "selfTest") as? Bool ?? true else { return }
        print("Reel8 self-test: try (recording \(recording) developing \(developing) testing \(testing) renderer \(cam.renderer != nil))")
        if ChartMeter.showMode { runShowTest(); return }
        if ChartMeter.speedMode { runSpeedTest(); return }
        if ChartMeter.buttonMode { runButtonCheck(); return }
        guard !recording, !developing, !testing, cam.renderer != nil else { return }
        selfTestRan = true; testing = true
        let wasCam = camera, wasRecipe = recipeNow
        let tc = ChartMeter.testCam                                // (11 Dec) which camera this build tests
        say("Self-test: \(tc) chart")
        Task { @MainActor in
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            if camID != tc { setCamera(Cameras.named(tc)); await wait(1.5) }
            // (11 Dec, Pulkit: magenta skin; every chart read cool) the sliders this camera's look carries into the chart
            if let lk = cam.renderer?.look { for _ in 0..<3 { print(String(format: "LOOK warmth %.2f cyan %.2f magenta %.2f yellow %.2f ev %.2f contrast %.2f punch %.2f", lk.filter, lk.cyan, lk.magenta, lk.yellow, lk.ev, lk.contrast, lk.lab.punch)) } }
            let was16Film = filmIndex
            recipeNow = ""
            FilmRenderer.chartClean = true; FilmRenderer.quietLog = true
            let chart = TestChart.image()
            var out: [[String]] = []
            if cam.beginDevelop(chart) != nil { await wait(3); cam.endDevelop(); await wait(0.5) }   // a first pass nobody reads: the first film once came out a stop dark
            for id in ChartMeter.stocksFor(tc) {
                if recording { break }                                 // filming has started: the test steps aside
                guard camID == tc, let i = Films.index(of: id), Films.all[i].id == id else { out.append(["R8T \(id) not in the film list"]); continue }
                filmIndex = i
                await wait(0.9)
                guard cam.beginDevelop(chart) != nil else { out.append(["R8T \(id) could not open the chart"]); continue }
                await wait(2.5)                                   // long enough for everything that eases in to settle
                let ref = cam.renderer?.ref16Now ?? false
                if let g = await cam.renderer?.grab() { out.append(ChartMeter.lines(g, stock: id, ref: ref)) } else { out.append(["R8T \(id) no picture came back"]) }
                cam.endDevelop()
                for l in out.last ?? [] { print(l) }
            }
            // the glow round lights on 500T: the white block taken as a light 4 times white (day), then 16 times (dark room)
            if !recording, !ChartMeter.quick, tc == "16mm", camID == tc, let i = Films.index(of: "500T") {
                filmIndex = i
                await wait(0.9)
                if cam.beginDevelop(chart) != nil {
                    for (name, over) in [("glow4", Float(3)), ("glow16", Float(15))] {
                        FilmRenderer.chartGlow = over
                        await wait(2.5)
                        if let g = await cam.renderer?.grab(), let h = ChartMeter.lines(g, stock: "500T", ref: true).first(where: { $0.hasPrefix("R8T 500T h") }) {
                            out.append([h.replacingOccurrences(of: "R8T 500T h", with: "R8T 500T \(name) h")]); print(out.last![0])
                        }
                    }
                    cam.endDevelop()
                }
                FilmRenderer.chartGlow = 0
            }
            FilmRenderer.chartClean = false
            // (10 Dec, lens and camera steps) the camera card on 500T with everything the camera does left on: 16 frames
            if !recording, !ChartMeter.quick, camID == tc, let i = Films.index(of: tc == "16mm" ? "500T" : "500T_B") {
                filmIndex = i
                await wait(0.9)
                FilmRenderer.testNoAE = true
                if cam.beginDevelop(ChartMeter.cameraCard()) != nil {
                    await wait(3)
                    var frames: [[Float]] = []
                    for _ in 0..<16 {
                        if let g = await cam.renderer?.grab(), let px = ChartMeter.pixels(g) { frames.append(ChartMeter.cameraFrame(px)) }
                        await wait(0.2)
                    }
                    out.append(ChartMeter.cameraLines(frames)); print(out.last![0])
                    // what lifts the grey: the card's centre with one thing held off at a time
                    var lift = "R8C lift"
                    for off in ["", "v", "d", "b", "m", "w", "vdbmw"] {
                        FilmRenderer.testOff = off
                        await wait(1.2)
                        var c: Float = 0, n: Float = 0
                        for _ in 0..<4 { if let g = await cam.renderer?.grab(), let px = ChartMeter.pixels(g) { c += ChartMeter.cameraFrame(px)[0]; n += 1 }; await wait(0.15) }
                        lift += " \(off.isEmpty ? "all" : off) \(Int((c / max(1, n) * 1000).rounded()))"
                    }
                    FilmRenderer.testOff = ""
                    out.append([lift]); print(lift)
                    cam.endDevelop()
                }
                FilmRenderer.testNoAE = false
            }
            // speed on the live camera: with the 16mm light pass, then without it
            if !recording, !ChartMeter.quick, camID == tc {
                await wait(6.5); let on = FilmRenderer.lastSpeed
                FilmRenderer.testOff = "s"; await wait(6.5); let off = FilmRenderer.lastSpeed
                FilmRenderer.testOff = ""
                out.append(["R8S with \(on) | without \(off)"]); print(out.last![0])
                // (11 Dec) and as it is while filming: full size, camera pictures mixed
                FilmRenderer.testFull = true
                await wait(6.5); let f1 = FilmRenderer.lastSpeed
                FilmRenderer.testOff = "s"; await wait(6.5); let f2 = FilmRenderer.lastSpeed
                FilmRenderer.testOff = "e"; await wait(6.5); let f3 = FilmRenderer.lastSpeed
                FilmRenderer.testOff = "es"; await wait(6.5); let f4 = FilmRenderer.lastSpeed
                FilmRenderer.testOff = ""; FilmRenderer.testFull = false
                out.append(["R8F filming \(f1)", "R8F no light pass \(f2)", "R8F one camera picture \(f3)", "R8F both \(f4)"]); for l in out.last! { print(l) }
                // (11 Dec) and two real clips, thrown away afterwards: made at full size, then at the screen's size
                var recLines: [String] = []
                for small in [false, true] {
                    FilmRenderer.recSmall = small
                    var began = false
                    cam.startRecording(fps: fps) { ok in began = ok }
                    await wait(8); let sp = FilmRenderer.lastSpeed
                    var gone = false
                    cam.stopRecording { url in if let url { try? FileManager.default.removeItem(at: url) }; DispatchQueue.main.async { gone = true } }
                    for _ in 0..<40 where !gone { await wait(0.1) }
                    recLines.append("R8R clip \(small ? "screen size" : "full size") began \(began ? 1 : 0) \(sp)")
                    await wait(1)
                }
                FilmRenderer.recSmall = true
                out.append(recLines); for l in recLines { print(l) }
            }
            filmIndex = was16Film; recipeNow = wasRecipe
            await wait(0.3)
            if camID != wasCam.id { setCamera(wasCam) }
            testing = false
            say("Self-test done")
            // said again in turn so it can be read: the films' short lines four at a time, then the other lines four at a time
            var short: [String] = [], rest: [String] = []
            for group in out { for l in group {
                if l.hasPrefix("CK ") { short.append(l) }      // (11 Dec, clean-up) only the compare lines are said again
            } }
            var pages: [[String]] = []
            for list in [short, rest] { var i = 0; while i < list.count { pages.append(Array(list[i..<min(i + 4, list.count)])); i += 4 } }
            for turn in 0..<(ChartMeter.liveAfter ? 2 : 120) where !pages.isEmpty {
                await wait(5)
                for l in pages[turn % pages.count] { print(l) }
            }
            if ChartMeter.liveAfter { runShowTest() }       // (11 Dec) then the camera's own view, plain and HDR
            FilmRenderer.quietLog = false
        }
    }
    private func makeChartSheet() {
        guard !recording, !developing, !testing else { return }
        testing = true
        Haptics.compare()
        say("Making the colour chart sheet")
        let title = "\(camera.name), chart"
        Task {
            let sheet = await TestSheet.makeChart(cam: cam, current: film, look: look, title: title)
            await MainActor.run {
                testing = false
                cam.renderer?.film = film; cam.renderer?.look = look
                guard let sheet else { say("Could not make the chart sheet."); return }
                shots.addPhoto(sheet, film: "test sheet")
                Recorder.saveToPhotos(image: sheet) { ok in DispatchQueue.main.async { say(ok ? "Chart sheet saved to Gallery and Photos" : "Chart sheet saved to Gallery") } }
            }
        }
    }
    /// (8 Dec, Pulkit: pick the 12 hero looks from true renders) each photo goes through every look, the way a person
    /// would use it: the look's camera, film and sliders. Every picture is kept in the app's Documents/looks folder
    /// (taken off the phone from the Mac), and one sheet per photo lands in Gallery and Photos. Everything comes back after.
    private func makeLookPhotos(_ photos: [UIImage]) {
        guard !recording, !developing, !testing, !photos.isEmpty else { return }
        testing = true
        let ud = UserDefaults.standard
        let wasCam = camera, wasLook = look, wasFilm = filmIndex
        let wasRecipe = ud.string(forKey: "recipeNow"), wasStamp = ud.object(forKey: "dateStamp")
        ud.set(false, forKey: "dateStamp")
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("looks", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Haptics.compare()
        say("Making every look on \(photos.count) photo\(photos.count == 1 ? "" : "s"). Leave the app open")
        Task { @MainActor in
            for (pi, im) in photos.enumerated() {
                var cells: [(Film, UIImage)] = []
                for (vi, v) in Vibes.all.enumerated() {
                    _ = useRecipe(v.recipe)
                    try? await Task.sleep(nanoseconds: 700_000_000)          // the camera and film settle
                    guard cam.beginDevelop(im) != nil else { continue }
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    if let g = await cam.renderer?.grab() {
                        let num = Int(v.recipe.id.uuidString.suffix(12)) ?? (vi + 1)
                        if let d = g.jpegData(compressionQuality: 0.9) {
                            try? d.write(to: dir.appendingPathComponent(String(format: "p%d_%02d.jpg", pi + 1, num)))
                        }
                        if let small = await g.byPreparingThumbnail(ofSize: CGSize(width: 330, height: 440)) {
                            cells.append((Film(id: "#\(num)", name: v.recipe.name, about: "", family: "classic"), small))
                        }
                    }
                    cam.endDevelop()
                }
                if !cells.isEmpty {
                    let sheet = TestSheet.draw(cells, title: "Every look, photo \(pi + 1)")
                    shots.addPhoto(sheet, film: "test sheet")
                    Recorder.saveToPhotos(image: sheet) { _ in }
                }
                say("Photo \(pi + 1) of \(photos.count) done")
            }
            if camID != wasCam.id { setCamera(wasCam) }
            look = wasLook; filmIndex = wasFilm
            if let wasRecipe { ud.set(wasRecipe, forKey: "recipeNow") }
            if let wasStamp { ud.set(wasStamp, forKey: "dateStamp") } else { ud.removeObject(forKey: "dateStamp") }
            testing = false
            Haptics.notch()
            say("Every look done: sheets in Gallery and Photos")
        }
    }
    /// (8 Dec, QoL) many photos through the camera, film and sliders you are on; each is kept as a new shot, with its
    /// untouched picture beside it (so it can be compared and given another look later)
    private func developMany(_ photos: [UIImage]) {
        guard !recording, !developing, !testing, !photos.isEmpty else { return }
        testing = true
        let name = film.name
        say("Developing \(photos.count) photo\(photos.count == 1 ? "" : "s") in \(name). Leave the app open")
        Task { @MainActor in
            var done = 0
            for im in photos {
                guard cam.beginDevelop(im) != nil else { continue }
                try? await Task.sleep(nanoseconds: 600_000_000)
                if let g = await cam.renderer?.grab() {
                    let turn = UserDefaults.standard.integer(forKey: "shootTurn")
                    UserDefaults.standard.set(0, forKey: "shootTurn")             // a photo from the library is already upright
                    shots.addPhoto(g, film: name, original: im); done += 1
                    UserDefaults.standard.set(turn, forKey: "shootTurn")
                }
                cam.endDevelop()
                if done % 5 == 0 && done < photos.count { say("\(done) of \(photos.count) developed") }
            }
            testing = false
            Haptics.notch()
            say(done == photos.count ? "All \(done) developed in \(name)" : "\(done) of \(photos.count) developed")
        }
    }
    private func makeTestSheet() {
        guard !recording, !developing, !testing else { return }
        testing = true
        Haptics.compare()
        say("Making the test sheet. Hold still")
        let title = "\(camera.name), \(photoMode ? "photo" : "video"), \(shape)"
        Task {
            let sheet = await TestSheet.make(cam: cam, current: film, title: title)
            await MainActor.run {
                testing = false
                cam.renderer?.film = film
                guard let sheet else { say("Could not make the test sheet."); return }
                shots.addPhoto(sheet, film: "test sheet")
                Recorder.saveToPhotos(image: sheet) { ok in DispatchQueue.main.async { say(ok ? "Test sheet saved to Gallery and Photos" : "Test sheet saved to Gallery") } }
            }
        }
    }
    /// (8 Dec, Pulkit: "once i press the shutter, you can start shooting by yourself in your sequence") with the phone
    /// on a stand: HDR off, every film on what the camera sees (a test sheet); HDR on, the same; then HDR as it was.
    /// Each sheet lands in Gallery and Photos, titled with its HDR state.
    private func runDevSession() {
        guard !devRunning, !testing else { return }
        devRunning = true; testing = true
        let was = hdrPicture
        Haptics.compare()
        say("Developer session: hold still, about 40 seconds")
        Task {
            for on in [false, true] {
                await MainActor.run { hdrPicture = on; cam.reconfigure() }
                try? await Task.sleep(nanoseconds: 3_000_000_000)        // the camera restarts and settles its exposure
                let real = await MainActor.run { cam.hdr }
                let r = await MainActor.run { cam.readout }
                let shot = r.map { " · ISO \($0.iso) · \($0.shutter > 0 ? "1/\(Int((1 / $0.shutter).rounded()))" : "")" } ?? ""
                let title = "Dev session, HDR \(on ? (real ? "on" : "asked, not available") : "off"), \(camera.name)\(shot)"
                let sheet = await TestSheet.make(cam: cam, current: film, title: title)
                await MainActor.run {
                    cam.renderer?.film = film
                    if let sheet {
                        shots.addPhoto(sheet, film: "test sheet")
                        Recorder.saveToPhotos(image: sheet) { _ in }
                    }
                    say("HDR \(on ? "on" : "off") sheet done")
                }
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
            await MainActor.run {
                hdrPicture = was; cam.reconfigure()
                testing = false; devRunning = false
                Haptics.notch()
                say("Developer session done: 2 sheets in Gallery and Photos")
            }
        }
    }
    /// (8 Dec) The stress test: round after round, the heavy things a person does, picked at random, for as long as it is
    /// left on. With the phone on the Mac and Xcode running it, a crash stops on its line. Each step is written to Xcode's
    /// log ("Reel8 stress"), so the last one before a crash is known. Shots it makes are deleted for good as it goes, and
    /// nothing goes to Photos while it runs.
    private func runStress() {
        guard !stressRunning, !recording, !devRunning else { return }
        stressRunning = true
        let keep = Set(shots.list.map { $0.id }), auto = UserDefaults.standard.bool(forKey: "autoPhotos")
        UserDefaults.standard.set(false, forKey: "autoPhotos")
        say("Stress test running. Press the shutter to stop.")
        func log(_ n: Int, _ t: String) { print("Reel8 stress \(n): \(t)") }
        func clean() {                                       // only what the test made; the person's own shots are never touched
            let mine = shots.list.filter { !keep.contains($0.id) }
            let files = Set(mine.map { $0.url.lastPathComponent })
            for sh in mine { shots.delete(sh) }
            for g in shots.gone where files.contains(g.file) { shots.deleteForGood(g) }
        }
        Task { @MainActor in
            var n = 0
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            while stressRunning && stressTest {
                n += 1
                switch Int.random(in: 0..<9) {
                case 0:
                    let c = Cameras.usable.randomElement()!
                    log(n, "camera \(c.id)"); setCamera(c); await wait(1.2)
                case 1:
                    let i = Int.random(in: 0..<Films.all.count)
                    log(n, "film \(Films.all[i].id)"); withAnimation(.snappy) { filmIndex = i }; await wait(0.6)
                case 2:
                    if let v = Vibes.all.randomElement() { log(n, "look \(v.recipe.name)"); useRecipe(v.recipe) }; await wait(0.8)
                case 3:
                    log(n, "photo"); applyStyle("photo"); shutterTap(timed: true); await wait(1.0)
                case 4:
                    log(n, "clip"); applyStyle("video"); shutterTap(timed: true); await wait(Double.random(in: 1.5...4))
                    if recording { log(n, "clip stop"); shutterTap(timed: true) }; await wait(1.5)
                case 5:
                    log(n, "gallery open"); showShots = true; await wait(Double.random(in: 1...3))
                    log(n, "gallery close"); showShots = false; await wait(0.8)
                case 6:
                    if let p = shots.list.first(where: { $0.isPhoto && !keep.contains($0.id) }) {
                        log(n, "crop"); _ = shots.addCropped(p, ratio: [1, 0.8, 0.5625].randomElement()!, at: CGPoint(x: .random(in: 0...1), y: .random(in: 0...1)))
                    }
                    await wait(0.4)
                case 7:
                    if let p = shots.list.first(where: { $0.isPhoto }), let im = ShotPage.screenSized(p.url), let r = cam.beginDevelop(im) {
                        log(n, "develop"); developRatio = r
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { developing = true }
                        await wait(1.5)
                        filmIndex = Int.random(in: 0..<Films.all.count)
                        await wait(1.0)
                        log(n, "develop end"); cam.endDevelop()
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { developing = false }
                    }
                    await wait(0.8)
                default:
                    log(n, "flip"); flipCam(); await wait(1.2)
                }
                if recording { shutterTap(timed: true); await wait(1.0) }
                if n % 20 == 0 { clean(); say("Stress test: \(n) rounds, no crash") }
            }
            if recording { shutterTap(timed: true); await wait(1.0) }
            if showShots { showShots = false }
            clean()
            UserDefaults.standard.set(auto, forKey: "autoPhotos")
            stressRunning = false
            say("Stress test stopped after \(n) rounds, no crash")
        }
    }
    /// (8 Dec) The realism check: with the phone on a stand, every camera in turn takes three frames of the same view, a third
    /// of a second apart. They are laid out on one sheet, a row per camera, saved to Gallery and Photos. The frames are measured
    /// afterwards (tools/realism.py): grain, dark corners, softness, colour, and between the three frames wobble and flicker.
    private func runRealism() {
        guard !devRunning else { return }
        devRunning = true; testing = true
        let was = camera
        Haptics.compare()
        say("Realism check: hold still, about a minute")
        Task { @MainActor in
            func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            // each frame is kept small and packed at once (24 full-size frames would fill the phone's memory)
            func frame() async -> UIImage? {
                let im: UIImage? = await withCheckedContinuation { k in
                    if let r = cam.renderer { r.takePhoto { k.resume(returning: $0) } } else { k.resume(returning: nil) }
                }
                guard let im, im.size.width > 0 else { return nil }
                let sc = min(1, 1200 / max(im.size.width, im.size.height))
                let fm = UIGraphicsImageRendererFormat(); fm.scale = 1; fm.opaque = true
                let small = UIGraphicsImageRenderer(size: CGSize(width: im.size.width * sc, height: im.size.height * sc), format: fm).image { _ in
                    im.draw(in: CGRect(x: 0, y: 0, width: im.size.width * sc, height: im.size.height * sc))
                }
                return small.jpegData(compressionQuality: 0.95).flatMap { UIImage(data: $0) }
            }
            var rows: [(String, [UIImage])] = []
            for c in Cameras.usable {
                setCamera(c); await wait(0.6)
                var guardN = 0
                while switching && guardN < 40 { await wait(0.1); guardN += 1 }
                await wait(1.8)                                        // the camera settles its exposure
                var three: [UIImage] = []
                for _ in 0..<3 { if let f = await frame() { three.append(f) }; await wait(0.33) }
                rows.append((c.name, three))
                say("\(c.name) done")
            }
            setCamera(was); await wait(0.6)
            let sheet = Self.realismSheet(rows)
            if let sheet { shots.addPhoto(sheet, film: "test sheet"); Recorder.saveToPhotos(image: sheet) { _ in } }
            testing = false; devRunning = false
            Haptics.notch()
            say(sheet == nil ? "Realism check: could not make the sheet" : "Realism check done: sheet in Gallery and Photos")
        }
    }
    /// a row per camera: its name, then its three frames, each fitted in a 600 x 800 cell on black
    static func realismSheet(_ rows: [(String, [UIImage])]) -> UIImage? {
        guard !rows.isEmpty else { return nil }
        let cw: CGFloat = 600, ch: CGFloat = 800, lab: CGFloat = 60, pad: CGFloat = 10
        let size = CGSize(width: pad + 3 * (cw + pad), height: pad + CGFloat(rows.count) * (lab + ch + pad))
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: size, format: f).image { c in
            UIColor.black.setFill(); c.fill(CGRect(origin: .zero, size: size))
            for (r, row) in rows.enumerated() {
                let y = pad + CGFloat(r) * (lab + ch + pad)
                (row.0 as NSString).draw(at: CGPoint(x: pad, y: y + 12), withAttributes: [.font: UIFont.systemFont(ofSize: 32, weight: .semibold), .foregroundColor: UIColor.white])
                for (i, im) in row.1.prefix(3).enumerated() {
                    let cell = CGRect(x: pad + CGFloat(i) * (cw + pad), y: y + lab, width: cw, height: ch)
                    let k = min(cw / max(im.size.width, 1), ch / max(im.size.height, 1))
                    let w = im.size.width * k, h = im.size.height * k
                    im.draw(in: CGRect(x: cell.midX - w / 2, y: cell.midY - h / 2, width: w, height: h))
                }
            }
        }
    }
    private func pauseTap() {
        guard recording else { return }
        paused.toggle()
        cam.pauseRecording(paused)
        if paused { pauseBegan = Date() } else if let b = pauseBegan { pausedTotal += Date().timeIntervalSince(b); pauseBegan = nil }
        tick()
        say(paused ? "Paused" : "Recording")
    }
    /// frames a second, ISO, shutter, colour of the light, exposure: read once a second, spread across the picture's width
    private func readoutNumbers(pad: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let r = cam.readout
            let shutter = r.map { $0.shutter > 0 ? "1/\(Int((1 / $0.shutter).rounded()))" : "" } ?? ""
            // (14 Dec, Pulkit: all three UI suggestions) the brightness was said twice: here as "+1.4EV" and in the corner as
            // "E1.4", on the side you slide. The corner one stays.
            let items = ["\(fps)FPS", r.map { "ISO \($0.iso)" } ?? "", shutter, r.map { "\($0.kelvin)K" } ?? ""].filter { !$0.isEmpty }
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                    if i > 0 { Spacer(minLength: 4) }
                    Text(t)
                }
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced)).kerning(0.6)
            // (12 Dec 09:20, Pulkit: "revert to the previous color") the red with a glow was tried at 09:14 and dropped
            .foregroundStyle(R8.accent.opacity(0.5))
            // was R8.accent.opacity(0.5) (10 Dec, Pulkit: "lower the opacity of the text on screen by 40%") was 0.6, then 0.36 on black; (12 Dec) 0.5 on the picture, with a dark edge
            .lineLimit(1)
            .padding(.horizontal, pad)
            .frame(height: 14)
        }
        .accessibilityElement(children: .combine)
    }

    /// (10 Dec, Pulkit: "the new lut name didn't show up on the viewfinder screen") a LUT in use gives its own name wherever
    /// the screen names the film
    private var lutInUse: UserLut? { Self.lutsOn && !lutNow.isEmpty ? luts.first { $0.id == lutNow } : nil }
    private var filmLabel: some View {
        // (later, Pulkit: "Plastic cam / kiwi c200") the camera, then the film's name and type
        let type = film.id.lowercased() == film.name.lowercased() ? "" : " \(film.id.lowercased())"
        let vibe = Vibes.all.first { $0.id.uuidString == recipeNow }       // a vibe in use shows its own name
        return Text(lutInUse.map { camera.name + " / " + $0.name } ?? vibe.map { $0.recipe.name + " / " + film.name } ?? (camera.name + " / " + film.name + type))
            .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.6))
            .shadow(color: .black.opacity(0.6), radius: 4, y: 1)
            .lineLimit(1).truncationMode(.tail).frame(maxWidth: 176, alignment: .leading)      // the quick controls are to its right
            .contentTransition(.opacity)
            .animation(.easeOut(duration: 0.25), value: film.id)
            .animation(.easeOut(duration: 0.25), value: lutNow)
            .padding(.vertical, 8).padding(.trailing, 8)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 0.8) { makeTestSheet() }      // (5 Dec) press and hold: the test sheet
            .accessibilityLabel(lutInUse.map { "LUT: \($0.name)" } ?? "Film: \(film.name)")
    }

    /// (5 Dec, Pulkit: "Changing the shape should animate, where now it just jumps" and, for the camera flip, "use same
    /// animation") One move for both: the picture darkens and draws back a little, the change is made while it is
    /// dark, and it comes forward again with a small spring. `wait` is how long the change needs behind the dark.
    private func turnPicture(wait: Double, _ change: @escaping () -> Void) {
        withAnimation(.easeIn(duration: 0.14)) { turn = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            change()
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { turn = false }
            }
        }
    }

    /// (5 Dec, Pulkit: yes to quick controls, "remember to give them animations") Three settings people change from shot
    /// to shot, brought out of the settings card onto the picture's top right: film speed, the colour of the light, and
    /// the exposure lock. Each hops when tapped and its sign changes with a small flourish; the one that is not at
    /// its everyday setting is orange. While filming only the lock stays: the other two cannot change mid-clip.
    // (10 Dec, Pulkit: "can the icons open in a grid?") each side button is its own piece now, so they can stand in a
    // column (as before) or in the two-column grid
    private var fpsButton: some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { fps = fps == 18 ? 24 : 18; fpsWord = true }
            cam.setFPS(fps); tick()
            let now = fps
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if fps == now { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { fpsWord = false } }
            }
        } label: {
            HStack(spacing: 5) {
                Text("\(fps)").font(Self.sideFont)
                    .contentTransition(.numericText(value: Double(fps)))
                if fpsWord { Text("fps").font(.subheadline.weight(.medium)).transition(.opacity) }
            }
            .foregroundStyle(R8.text)
            .padding(.horizontal, fpsWord ? 14 : 0)
            .frame(minWidth: R8.round).frame(height: R8.round)
            .barGlass(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassPress())
        .morph("fps", sideNS)
        .accessibilityLabel("Film speed \(fps) frames a second. Press for the next speed")
        .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
    }
    private var lightButton: some View {
        quick(1, label: "Colour of the light", value: ["Auto", "Sun", "Cloud", "Lamp"][min(max(whiteBalance, 0), 3)]) {
            whiteBalance = (whiteBalance + 1) % 4
            cam.setWhiteBalance(whiteBalance)
            say(["Light: auto", "Light: sun", "Light: cloud", "Light: lamp"][whiteBalance])
        } content: {
            // (5 Dec, Pulkit: "consistent optically correct icons everywhere") Auto is the letter A in the same type as
            // the film speed above it; the thermometer it replaced was the busiest drawing on the screen
            if whiteBalance == 0 {
                Text("A").font(Self.sideFont).foregroundStyle(R8.text).transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Image(systemName: ["sun.max", "sun.max", "cloud", "lightbulb"][min(max(whiteBalance, 0), 3)]).font(R8.iconFont)
                    .foregroundStyle(R8.accent)
                    .contentTransition(.symbolEffect(.replace))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
    }
    private var aeLockButton: some View {
        quick(2, label: "Exposure lock", value: look.autoExposure ? "Off" : "On") {
            look.autoExposure.toggle()
            say(look.autoExposure ? "Exposure: auto" : "Exposure locked")
        } content: {
            Image(systemName: look.autoExposure ? "lock.open" : "lock").font(R8.iconFont)
                .foregroundStyle(look.autoExposure ? R8.text : R8.accent)
                .contentTransition(.symbolEffect(.replace))
        }
    }
    private var timerButton: some View {
        quick(3, label: "Self-timer", value: timerSecs == 0 ? "Off" : "\(timerSecs) seconds") {
            timerSecs = timerSecs == 0 ? 3 : timerSecs == 3 ? 10 : 0
            say(timerSecs == 0 ? "Timer off" : "Timer: \(timerSecs) seconds")
        } content: {
            if timerSecs == 0 { Image(systemName: "timer").font(R8.iconFont).foregroundStyle(R8.text) }
            else { Text("\(timerSecs)s").font(Self.sideFont).foregroundStyle(R8.accent) }
        }
        .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
    }
    private var focusButton: some View {
        quick(4, label: "Focus by hand", value: focusManual ? "On" : "Auto") {
            focusOpen.toggle()
            if focusOpen { say(focusManual ? "Focus by hand" : "Slide to focus. Orange edges are sharp") }
        } content: {
            Image(systemName: "scope").font(R8.iconFont).foregroundStyle(focusOpen || focusManual ? R8.accent : R8.text)
        }
    }
    private var steadyButton: some View {
        quick(5, label: "Steady", value: steady ? "On" : "Off") {
            steady.toggle(); cam.reconfigure()
            say(steady ? "Steady: walking shots are smoothed" : "Steady off: the camera moves as you do")
        } content: {
            Image(systemName: "gyroscope").font(R8.iconFont).foregroundStyle(steady ? R8.accent : R8.text)
        }
        .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
    }
    /// (12 Dec, Pulkit: "film frames option should be there on the quick setting") the soft black frame round the picture,
    /// as on scanned film: the same switch as in the sliders' Wear section, its sign the same as there
    private var cleanButton: some View {
        quick(8, label: "Clean screen", value: cleanScreen ? "On" : "Off") {
            cleanScreen.toggle()
            say(cleanScreen ? "Clean screen: helpers hidden" : "Helpers back")
        } content: {
            Image(systemName: cleanScreen ? "eye.slash" : "eye").font(R8.iconFont).foregroundStyle(cleanScreen ? R8.accent : R8.text)
        }
    }
    private var frameButton: some View {
        quick(7, label: "Film frame", value: look.lab.border ? "On" : "Off") {
            look.lab.border.toggle()
            say(look.lab.border ? "Film frame on" : "Film frame off")
        } content: {
            Image(systemName: "rectangle.inset.filled").font(R8.iconFont).foregroundStyle(look.lab.border ? R8.accent : R8.text)
        }
        .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
    }
    private var screenLockButton: some View {
        quick(6, label: "Lock the screen", value: "Off") {
            screenLocked = true; lockHint = true
            say("Screen locked. Hold the screen to open it")
        } content: {
            Image(systemName: "lock.iphone").font(R8.iconFont).foregroundStyle(R8.text)
        }
    }
    private func quick<C: View>(_ i: Int, label: String, value: String, action: @escaping () -> Void, @ViewBuilder content: () -> C) -> some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.6)) { action() }
            quickBump[i] += 1
            tick()
        } label: {
            content()
                .rotationEffect(turnAngle).animation(.spring(response: 0.4, dampingFraction: 0.8), value: phoneTurn.value)
                .frame(width: R8.round, height: R8.round)
                .barGlass(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .morph("q\(i)", sideNS)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: quickBump[i]) { v, k in v.scaleEffect(k) } keyframes: { _ in
            SpringKeyframe(1.14, duration: 0.14, spring: .snappy)
            SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
        }
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }


    private var controlRow: some View {
        HStack(spacing: 8) {
            // the flash moved onto the picture (4 Dec), which gives the zoom slider the room
            // (4 Dec, Pulkit) three ways of shooting in one switch: video, step print, photo
            ZStack(alignment: .leading) {
                LensBody(press: 0).frame(width: 44, height: 36).offset(x: CGFloat(shootMode) * 44)    // the glass under the chosen one
                HStack(spacing: 0) {
                    shootButton(0)
                    shootButton(1)
                    shootButton(2)
                }
                .r8Lens(centre: CGPoint(x: 22 + CGFloat(shootMode) * 44, y: 18), half: CGSize(width: 22, height: 18), press: 0)
            }
            .padding(4).frame(width: 140, height: 44).containerGlass(Capsule())
            .tipAnchor("switch")
            zoomPills                       // on the right, taking the rest of the row
        }
        .frame(height: 44)
    }

    /// what each new shot is labelled with: the look if one is on, then camera and film
    /// (8 Dec, QoL) the look shot with, as a recipe link written onto each shot
    private var shotRecipe: String {
        let name = ringItems.first(where: { $0.id == recipeNow })?.name ?? film.name
        return RecipeCode.link(Recipe(name: name, film: film.id, vals: RecipeCode.values(look), cam: camID))?.absoluteString ?? ""
    }
    private var shotTag: String {
        let gear = "\(camera.name) · \(film.name)"
        let look = ringItems.first(where: { $0.id == recipeNow })?.name
        return look.map { "\($0)\n\(gear)" } ?? gear
    }

    /// (6 Dec, Pulkit's Figma, left) Easy's row under the picture, built as Pro's: the ways to shoot on the left, the zoom
    /// on the right. Unchosen ways show only their sign (as Pro's video / step / photo); the chosen one shows its sign and
    /// name on the orange glass pill, which slides to it. The pill scrolls when there are more than fit.
    private var easyControlRow: some View {
            // (6 Dec) the film row's own strip, so it moves, ticks and snaps magnetically as the films do
            let ways = waysShown
        return HStack(spacing: 8) {
            FilmScrubber(names: ways.map { $0.name.lowercased() }, icons: ways.map { $0.icon },
                         index: Binding(get: { ways.firstIndex { $0.id == easyStyle } ?? 0 },
                                        set: { i in if ways.indices.contains(i) { pickStyle(ways[i]) } }),
                         locked: recording || bursting,
                         onLocked: { say("Stop recording to change how you shoot.") },
                         iconsOnly: true, label: "Way to shoot", nameK: pagedOn && !waysNamed ? 0 : 1, hugLeft: pagedOn)
                .padding(.horizontal, 4)
                .frame(height: 44)
                // (6 Dec) kept off the zoom, but with room round it: a pressed pill swells like a lens, and a trim right at
                // the capsule cut the swell flat (Pulkit: "the pills are getting clipped")
                .clipShape(Capsule().inset(by: -8))
                .containerGlass(Capsule(), when: !Self.oneMode)                 // (7 Dec, 2B) no band behind it; the chosen one keeps its pill
                .id(camID)                                       // a new camera, a new set of ways: the strip starts afresh
                .onAppear { fitWay(); nameWay() }
                .onChange(of: camID) { _, _ in fitWay(); nameWay() }
                .onChange(of: easyStyle) { _, _ in nameWay() }
            if !Self.oneMode {                                                         // (6 Dec, B) one mode: zoom is on the picture
                zoomPills.frame(width: CGFloat(max(zoomShown.count, 2)) * 52 + 8)        // (6 Dec) as wide as its stops: no empty gap
                    .animation(.spring(response: 0.4, dampingFraction: 0.85), value: zoomShown.count)
            }
        }
        .frame(height: 44)
    }

    // (5 Dec, Pulkit: ".5 to telephoto") the zoom row shows the stops this camera has: 0.5x where the phone has the wide
    // lens, 1x, 2x, and the long lens (3x or 5x) where it has one. Between two stops the pill moves evenly, however far
    // apart their numbers are, so each lens gets the same room on the row.
    /// (6 Dec, Pulkit: "lets go off 4x from zoom, it can appear once youve scrubbed past 2x") the stops on the row: the
    /// long lens is left off until the zoom goes past 2x, then it slides in at the end
    private var zoomShown: [CGFloat] {
        let all = cam.zoomStops
        // (7 Dec, Pulkit: "4x in zoom should only show while scrubbing") the long lens joins the row only while a finger is on it
        // (or while you are zoomed past 2x)
        guard all.count > 2, let top = all.last, top > 2.05, zoom <= 2.01, zoomDrag?.moved != true else { return all }   // (7 Dec) one mode: every stop, to 4x   // (6 Dec, Pulkit) both modes: to 2x, then the rest
        return all.filter { $0 <= 2.01 }
    }
    private var zoomMin: CGFloat { cam.zoomStops.first ?? 1 }
    private var zoomMax: CGFloat { cam.zoomStops.last ?? 4 }
    /// where a zoom sits on the row, counted in stops: 0 at the first stop, 1 at the second, and so on
    /// how far the middle pill is from a number's edge, in stops (split out so the compiler can check the row in time)
    private func zoomGap(_ i: Int, _ at: CGFloat, _ half: CGFloat, _ dial: CGFloat) -> CGFloat {
        abs(CGFloat(i) - at) - (32 + half) / dial
    }
    /// numbers fade out near the ends of the row
    private func zoomEdge(_ x: CGFloat, _ mid: CGFloat) -> Double {
        let v: CGFloat = (mid - abs(x - mid) - 12) / 16
        return Double(max(0, min(1, v)))
    }
    /// a number hides as the pill covers it; all numbers at 60% once zoom is at 4x
    private func zoomInk(_ d: CGFloat, _ dial: CGFloat) -> Double {
        let v: CGFloat = max(0, min(1, d / (16 / dial)))     // a soft 16 pt fade, clear of the pill's edge, so no cut-off bits show
        return Double(v) * (zoom >= 3.95 ? 0.6 : 1)
    }
    private func zoomPlace(_ z: CGFloat) -> CGFloat {
        let st = cam.zoomStops
        guard st.count > 1 else { return 0 }
        if z <= st[0] { return 0 }
        for i in 1..<st.count where z <= st[i] { return CGFloat(i - 1) + (log(z) - log(st[i - 1])) / (log(st[i]) - log(st[i - 1])) }
        return CGFloat(st.count - 1)
    }
    /// the zoom at a place on the row
    private func zoomAt(_ u: CGFloat) -> CGFloat {
        let st = cam.zoomStops
        guard st.count > 1 else { return st.first ?? 1 }
        let v = max(0, min(CGFloat(st.count - 1), u)), i = min(st.count - 2, Int(v)), f = v - CGFloat(i)
        return exp(log(st[i]) + (log(st[i + 1]) - log(st[i])) * f)
    }
    private func zoomName(_ z: CGFloat) -> String {
        abs(z - z.rounded()) < 0.05 ? "\(Int(z.rounded()))×" : String(format: "%.1f×", z)
    }

    /// Zoom, free flowing: the grey pill sits wherever the zoom is (anywhere from the first stop to the last, no stopping
    /// on the numbers) and slides under the finger as you drag along the row; it shows the exact zoom. Tap a number to
    /// glide there. The numbers stay put; the one the pill covers fades away under it.
    @State private var zoomTickAt = -1                                       // the zoom stop last ticked for
    static let sideAlign: Alignment = oneMode ? .bottomLeading : .bottomTrailing   // (7 Dec, Pulkit: "aperture on left")
    static let noteAlign: Alignment = oneMode ? .topLeading : .bottomLeading
    static let sideInner: HorizontalAlignment = oneMode ? .leading : .trailing
    /// the buttons on the picture: shape, film speed, light, lock, flash. (6 Dec, one mode) not while the look's panel is
    /// open: with the films row the picture is too short for the five buttons, and the top one was cut off
    /// (7 Dec, Pulkit: "i'd like these to collapse into a relevant icon when the phone/activity is idle") the side
    /// buttons fold into one camera-settings button after a few seconds with no touch on them, and while filming. A tap
    /// on it opens them again; each touch on them starts the wait again.
    @ViewBuilder private var sideStack: some View {
        if !showMore && !developing && !(Self.oneMode && showTweak) {
            R8MorphGroup(spacing: 8) {
            VStack(alignment: Self.sideInner, spacing: 8) {
                // (10 Dec, Pulkit's drawing: "can the icons open in a grid? Make sure the icons don't overlap with anything")
                // two columns above the camera-settings button. The buttons
                // that stretch into a word (shape, film speed) are in the right column, so they grow into free picture.
                if sideOpen && !recording {
                    // (10 Dec, Pulkit's second drawing, "i want it like this"; "you can add an extra pill on top") round buttons
                    // in two columns; the flash's three choices always in sight, standing in the right column beside three
                    // rows; then pills as wide as both columns: lock the screen, and More. The two that stretch into a
                    // word (film speed, shape) are in the right column, so they grow into free picture.
                    VStack(alignment: .leading, spacing: 8) {
                        if qolOn { HStack(spacing: 8) { focusButton; fpsButton } } else { fpsButton }
                        // (10 Dec, Pulkit: "interchange aspect ratios with lock button") the lock sits by the light, the shape is the wide pill below
                        HStack(spacing: 8) { lightButton; if qolOn { screenLockButton } }
                        HStack(alignment: .top, spacing: 8) {
                            // (12 Dec) Clean screen joins this column; the flash's pill stands as tall as the four, so no gap is left
                            VStack(spacing: 8) { aeLockButton; timerButton; if qolOn { steadyButton }; cleanButton }
                            torchColumn(rows: qolOn ? 4 : 3)
                        }
                        // (12 Dec 09:14, Pulkit: "empty tile space next to the film frame pill") the film frame and the shape share
                        // one row of round buttons, so no gap is left; the shape still stretches into its word when tapped
                        HStack(spacing: 8) { frameButton; if Self.lookRing { shapeButton.morph("shape", sideNS) } }
                    }
                    // (10 Dec, Pulkit: "there's no animation") the buttons grow out of the corner the folded button sits in and
                    // draw back into it, on the spring the open and close already use; the folded button swells into More
                    .transition(.scale(scale: 0.15, anchor: .bottomLeading).combined(with: .opacity))
                    settingsGear.morph("flash", sideNS).transition(.scale(scale: 0.6, anchor: .leading).combined(with: .opacity))
                } else {
                    sideFolded.morph("flash", sideNS).transition(.scale(scale: 0.6, anchor: .leading).combined(with: .opacity))
                }
            }
            }
            .simultaneousGesture(TapGesture().onEnded { sideWake() })
            // (10 Dec, Pulkit: "when the app opens, both the camera and setting panel auto open... I want it to only open when
            // tapped") they start folded now; nothing opens them but a tap
            .padding(12).transition(.opacity)
        }
    }
    /// (10 Dec, Pulkit) quick settings open: the button they came out of is now the way to every app setting
    static let starOn = false
    private var settingsGear: some View {
        Button { tick(); showAppSettings = true } label: {
            // (10 Dec, Pulkit picked A: "a pill with the word") the only side button with a word, so it reads as the way to more
            HStack(spacing: 6) {
                Image(systemName: "gearshape").font(R8.iconFont)
                    .rotationEffect(turnAngle).animation(.spring(response: 0.4, dampingFraction: 0.8), value: phoneTurn.value)
                Text("More").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(R8.text)
            // (12 Dec 09:20, Pulkit: "can the more pill be extended till the edges of the other pill?") as wide as the two columns
            // again; the zoom row keeps clear of it (zoomFit)
            .frame(width: Self.sideWide, height: R8.round)       // was 80 (10 Dec, his screenshot: "(more) clashes with the pill") at the two columns' width it touched the zoom pill; 80 leaves the same air as between the other buttons
            .barGlass(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("More settings")
        .accessibilityHint("Saving, grid, sound, selfies and more")
    }
    /// (10 Dec, Pulkit's drawing: "3 flash icons") off, auto and on, always in sight in one tall pill: one tap, no opening
    private func torchColumn(rows: Int) -> some View {
        let h = CGFloat(rows) * R8.round + CGFloat(rows - 1) * 8
        return VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { m in
                let on = flashMode == m
                Button {
                    guard cam.hasLight else { say("No flash on the front camera"); return }
                    flashMode = m; cam.setTorch(m == 2); tick()
                } label: {
                    Image(systemName: ["bolt.slash.fill", "bolt.badge.automatic.fill", "bolt.fill"][m]).font(R8.iconFont)
                        .foregroundStyle(on ? (m == 2 ? R8.accent : R8.text) : R8.text.opacity(0.35))
                        .rotationEffect(turnAngle).animation(.spring(response: 0.4, dampingFraction: 0.8), value: phoneTurn.value)
                        .frame(width: R8.round, height: h / 3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel(["Flash off", "Flash auto", "Flash on"][m])
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(width: R8.round, height: h)
        .barGlass(Capsule())
        .opacity(cam.hasLight ? 1 : 0.5)
    }
    /// the two columns' full width: two round buttons and the gap between them
    private static let sideWide: CGFloat = 2 * R8.round + 8
    private var sideFolded: some View {
        // (10 Dec, Pulkit: "i have to double tap the icon to get it to work") it only opens now. As an open-and-close
        // switch, one tap reached it twice (the button and the group's own tap), opening and closing in the same touch.
        Button { sideWake()         } label: {
            Image(systemName: "camera.aperture").font(R8.iconFont).foregroundStyle(cam.torch ? R8.accent : R8.text)
                .rotationEffect(turnAngle).animation(.spring(response: 0.4, dampingFraction: 0.8), value: phoneTurn.value)
                .frame(width: R8.round, height: R8.round)
                .barGlass(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Camera settings")
        .accessibilityHint("Shows picture shape, film speed, light colour, exposure lock and flash")
    }
    /// the ways to shoot (right column): opened and kept awake by its own touches only, apart from the camera settings
    private func waysWake() {
        if !waysOpen { tick(); withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { waysOpen = true } }
        waysTimer?.cancel()
        let w = DispatchWorkItem { withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { waysOpen = false } }
        waysTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }
    private func sideWake() {
        if !sideOpen { tick(); withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { sideOpen = true } }
        sideTimer?.cancel()
        let w = DispatchWorkItem { withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { sideOpen = false; flashOpen = false } }
        sideTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }
    @ViewBuilder private var zoomStack: some View {
        if pagedOn { waysColumn.padding(12).transition(.opacity) }     // (7 Dec, Pulkit: swap) the ways stand on the right
        else if Self.oneMode && Self.lookRing && !showMore && !developing && !showTweak {
            zoomColumn.padding(12).transition(.opacity)
        }
    }
    /// (7 Dec, Pulkit: zoom on the right, "the zoom stack to follow our guidelines") the zoom as the other side buttons:
    /// a glass capsule holding the stops, longest at the top, the chosen one on our selected glass in orange showing the
    /// exact zoom. Tap a stop to glide there; drag up or down the stack to zoom freely.
    private var zoomColumn: some View {
        let stops = zoomShown
        let at = zoomPlace(zoom)
        let cell: CGFloat = 36, gap: CGFloat = 4
        return VStack(spacing: gap) {
            ForEach(Array(stops.enumerated().reversed()), id: \.offset) { i, n in
                let on = abs(CGFloat(i) - at) < 0.5
                Text(zoomName(on ? zoom : n)).font(Self.sideFont).monospacedDigit()   // (7 Dec, Pulkit) the same type as 4:3.lineLimit(1).fixedSize()
                    .foregroundStyle(on ? R8.accent : R8.text)
                    .frame(width: cell, height: cell)
                    .background { if on { LensOnly() } }
                    .contentShape(Rectangle())
                    .onTapGesture { zoomGoal = n; zoomTickAt = i; tick() }
                    .accessibilityElement().accessibilityLabel("Zoom \(zoomName(n))")
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { zoomGoal = n }
            }
        }
        .padding(4)
        .containerGlass(Capsule())
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: Int(at.rounded()))
        .gesture(DragGesture(minimumDistance: 6)
            .onChanged { v in
                if zoomDrag == nil { zoomDrag = (v.startLocation.y, zoom, false) }
                guard let d = zoomDrag else { return }
                let u = zoomPlace(d.1) - (v.location.y - d.0) / (cell + gap)        // up = longer
                let z = zoomAt(u)
                zoomGoal = nil; zoom = z; cam.setZoom(z)
                // (7 Dec, Pulkit: "haptics are missing from zoom slider") a tick each time the zoom passes a stop
                let near = Int(zoomPlace(z).rounded())
                if near != zoomTickAt { zoomTickAt = near; Haptics.tick() }
            }
            .onEnded { _ in
                zoomDrag = nil
                // (14 Dec 22:22, Pulkit: "system wide magnetic system", agreed: keep free zoom, snap near a stop) let go close
                // to a stop (within a fifth of the way to the next) and it pulls onto that stop
                let p = zoomPlace(zoom), r = p.rounded()
                if abs(p - r) < 0.2, stops.indices.contains(Int(r)) { zoomGoal = stops[Int(r)] }
            })
    }

    private var zoomPills: some View {
        GeometryReader { g in
            // The pill keeps the same 4 pt inset as every selected pill, at both ends too: its centre runs from
            // 4 + half its width at the first stop to the far end less the same at the last; the numbers sit at those same stops.
            let stops = zoomShown
            let pw: CGFloat = 52
            let first = 4 + pw / 2, last = g.size.width - 4 - pw / 2, slot = (last - first) / CGFloat(max(1, stops.count - 1))
            let at = zoomPlace(zoom)
            let label = zoomName(zoom)
            // a number hides only once the pill reaches it (pill half 26, plus 4), in stops: at 0.6x the 1x stays
            // (7 Dec, Pulkit's screenshot: "0.5×" sat half under the pill at 0.8×) a number hides once the pill reaches
            // its own edge: half the pill plus half that number's width, in stops
            let halfW: (CGFloat) -> CGFloat = { z in CGFloat(zoomName(z).count) * 4.6 }
            let zPress: CGFloat = zoomDrag?.moved == true ? 1 : 0
            // (12 Dec 13:15, Pulkit: "we only show the other numbers when the pill is scrubbing, we can move it left or right
            // and it snaps back") at rest only the pill shows, in the middle of the row; a finger sliding on it brings the
            // numbers out and the pill rides to the zoom it is on; let go and the numbers fade and the pill springs back to
            // the middle (the zoom stays where it was left). A tap steps to the next stop, as Apple's Camera does.
            let open = zoomDrag?.moved == true
            // (12 Dec 13:23, Pulkit: "when I touch the zoom pill at 1.3 to zoom in, it drifts... I'd like a simplified approach")
            // the pill used to jump from the middle to its place on the row as the finger landed, and the numbers re-spaced
            // under it. Now the pill never moves: it stays in the middle and the numbers slide under it like a dial, a fixed
            // 50 points per stop, as on Apple's Camera. Slide left to zoom in, right to zoom out.
            let mid = g.size.width / 2, dial: CGFloat = 64   // (13:34, his recording: the numbers crowded the pill and blinked in and out) wider apart
            let shownPx = mid
            ZStack(alignment: .topLeading) {
                // (12 Dec 11:07, Pulkit: "why is the text on the quick settings visible but not on zoom? build the same treatment")
                // the glass was a separate shape laid under the label, so the label was not part of the glass. The label now
                // carries the glass itself, exactly as the quick-settings buttons do (barGlass on the button's own content)
                ZStack(alignment: .topLeading) {
                ForEach(Array(stops.enumerated()), id: \.offset) { i, n in
                    let d: CGFloat = zoomGap(i, at, halfW(n), dial)
                    let nx: CGFloat = mid + (CGFloat(i) - at) * dial
                    let edge: Double = zoomEdge(nx, mid)
                    Text(zoomName(n)).font(R8.body).kerning(R8.bodyKern).monospacedDigit().lineLimit(1).fixedSize()   // never cut to "0…"
                        .shadow(color: .black.opacity(0.55), radius: 3)     // (12 Dec 09:20) the dark edge, on the numbers only
                        // (6 Dec, Pulkit's "0.55x") hidden as soon as the pill starts to cover it, back once it is clear
                        // (12 Dec 10:11, Pulkit: "if the zoom is set at 4x, the other numbers should fade out by 40%")
                        .foregroundStyle(R8.text.opacity(zoomInk(d, dial)))
                        .opacity(open ? edge : 0)
                        // (13:34) no lift or grow near the pill any more: that was the up-and-down drift; the numbers stay on one line
                        .position(x: nx, y: g.size.height / 2)
                        .accessibilityElement().accessibilityLabel("Zoom \(zoomName(n))").accessibilityAddTraits(.isButton)
                        .accessibilityAction { zoomGoal = n }
                }
                }
                .frame(width: g.size.width, height: g.size.height)
                .r8Lens(centre: CGPoint(x: shownPx, y: g.size.height / 2), half: CGSize(width: pw / 2, height: R8.round / 2), press: zPress)
                // (12 Dec 11:10, Pulkit: "the pill treatment is not right") the pill sat inside the lens effect, which draws its
                // content as a flat picture: Apple's glass cannot be drawn that way, so it came out as a flat grey disc with a
                // ring. The pill now sits on top of the lens, with the very same glass the quick-settings buttons use
                // (12 Dec 12:19, Pulkit: "zoom pill light like the others with the highlighted text white (condensed font?)")
                // the quick-settings buttons' own type (sideFont: condensed, semibold) in white, and their glass drawn inside a
                // glass container as they are (the container is what lightens their glass)
                // (12:44, "light pill like the quick setting") the quick-settings buttons do not use Apple's glass but the app's
                // own (barGlass, as R8.morphOn is off): the same call here, now that the pill sits outside the lens effect
                Text(label).font(R8.body).kerning(R8.bodyKern).monospacedDigit().foregroundStyle(R8.text)   // (12:23, Pulkit: "keep it the other font")
                    .frame(width: pw * (1 + zoomStretch), height: R8.round * (1 - 0.35 * zoomStretch))      // (12:46, Pulkit: "match the height as well") as tall as the quick-settings buttons
                    .barGlass(Capsule())
                .scaleEffect(1 + 0.1 * zPress)
                .position(x: shownPx + zoomLean, y: g.size.height / 2)
                .allowsHitTesting(false)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: zPress)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: open)
            .frame(width: g.size.width, height: g.size.height)
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                // (13:45, Pulkit: "when i slide, the number shows .5 > .6 > .5 > .6 > .7") the row changed width as the 4x stop
                // came in, so the finger's place measured inside the row jumped back and forth. The finger is now measured
                // on the screen itself, and the row keeps one width
                .onChanged { v in
                    if zoomDrag == nil { zoomDrag = (v.startLocation.x, zoomGoal ?? zoom, false) }
                    guard var d = zoomDrag else { return }
                    let dx = v.location.x - d.x                 // since the last step (d.x is where the finger was then)
                    if !d.moved && abs(v.translation.width) < 6 { return }
                    if !d.moved { smoothZoom(true) }
                    d.moved = true; zoomDrag = d
                    zoomGoal = nil
                    let was = zoom
                    // past the last stop shown, the finger keeps going: that is what brings the long lens in
                    // (13:48, Pulkit: "zoom can be slower if the fingers move slower and faster if they move faster") a slow finger
                    // moves the zoom at under half the rate (fine framing), a quick flick at about 1.6 times; in between it eases
                    let fv = abs(v.velocity.width), e = max(0, min(1, (fv - 80) / 1100))
                    let gain = 0.45 + 1.15 * e * e * (3 - 2 * e)
                    zoom = min(zoomMax, max(zoomMin, zoomAt(zoomPlace(d.z) - dx / dial * gain)))
                    d.x = v.location.x; d.z = zoom; zoomDrag = d
                    // the pill leans after the finger with give (a third of the slide, at most 10 points) and stretches a
                    // little with speed (up to 18% wider, a touch flatter), like a drop of glass being pulled
                    let lean = v.translation.width / 3
                    let speed = min(1, abs(v.velocity.width) / 1400)
                    withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.7)) {
                        zoomLean = 10 * tanh(lean / 10)
                        zoomStretch = 0.18 * speed
                    }
                    zoomHaptic(was, zoom)
                    cam.setZoom(zoom)
                }
                .onEnded { v in
                    if let d = zoomDrag, !d.moved {
                        // (12 Dec 13:15) the numbers are hidden at rest, so a tap cannot aim at one: it steps to the next
                        // stop (0.5x, 1x, 2x, then back to the first), as Apple's Camera does
                        let near = stops.indices.min { abs(stops[$0] - zoom) < abs(stops[$1] - zoom) } ?? 0
                        zoomGoal = stops[(near + 1) % max(1, stops.count)]; tick()
                        _ = v
                    }
                    zoomDrag = nil
                    smoothZoom(false)
                    // let go: the pill springs back to the middle with a small wobble
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { zoomLean = 0; zoomStretch = 0 }
                })
        }
        .frame(height: 44)
        // (12 Dec, Pulkit: "remove back fill from the zoom slider as well") no glass behind the stops; the selected one keeps its lens
        // (12 Dec 09:20, Pulkit: "remove drop shadow from the zoom pill") the dark edge is now on the numbers only, not the pill
    }
    /// (12 Dec 09:20) how far the centred zoom row steps right so it keeps 8 points clear of the wide More pill
    /// (12 Dec 10:51, Pulkit's screenshot: the 4x pill ran into the video button) while the quick settings are open, the zoom
    /// row keeps 8 points clear of the wide More pill on the left AND of the photo/video button on the right: it sits in the
    /// middle of the room between them, and its stops draw a little closer together when four of them would not fit
    private func zoomFit(_ rowW: CGFloat, _ picW: CGFloat) -> (w: CGFloat, x: CGFloat) {
        guard sideOpen && !recording && !showMore && !developing else { return (rowW, 0) }
        let left = 12 + Self.sideWide + 8, right = picW - 12 - 48 - 8        // the photo/video button: 48 wide with its ring
        let room = max(120, right - left), w = min(rowW, room)
        return (w, (left + right) / 2 - picW / 2)
    }
    /// (12 Dec 13:38, Pulkit: "1") the viewfinder runs smooth (60 a second) while a finger zooms, the film's speed again
    /// half a second after letting go (so a quick second touch does not switch it back and forth)
    private func smoothZoom(_ on: Bool) {
        smoothToken += 1
        if on { if !recording { cam.smoothView(true) }; return }
        let t = smoothToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if t == smoothToken { cam.smoothView(false) } }
    }
    private func zoomHaptic(_ a: CGFloat, _ b: CGFloat) {
        for x in cam.zoomStops {
            if (a < x && b >= x) || (a > x && b <= x) { Haptics.notch(); return }
        }
        // (13:48, Pulkit: "also haptics please") a light click at every tenth (0.6x, 0.7x ...), as the numbers roll past,
        // a firmer one at each stop (above); never more than one click every 25 ms so a fast flick stays crisp
        if Int((a * 10).rounded(.down)) != Int((b * 10).rounded(.down)), Date().timeIntervalSince(Self.zoomClickAt) > 0.025 {
            Self.zoomClickAt = Date(); Haptics.tick()
        }
    }

    /// The web app's zoom: each frame it moves part of the way to where it is going, so it eases in and settles.
    private func glide(_ now: Date) {
        let dt = min(0.1, now.timeIntervalSince(glideClock.t)); glideClock.t = now
        guard let goal = zoomGoal else { return }
        if abs(goal - zoom) < 0.004 { zoom = goal; zoomGoal = nil }
        else { zoom += (goal - zoom) * CGFloat(1 - exp(-dt * 9)) }
        cam.setZoom(zoom)
    }

    // MARK: - shots, shutter, flip
    // MARK: - developing a photo from the library (4 Dec)
    /// (11 Dec, idea 2) your photo in each film of the row: tap one to put that film on. A grey shimmer stands in until it
    /// is made (Pulkit: skeleton loading where it applies); the film in use has the orange rim and name, as the film row.
    private var devThumbRow: some View {
        let ids = visibleFilms
        return ScrollViewReader { pr in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {           // (13 Dec) a one-line name no longer drops its picture lower
                    ForEach(ids, id: \.self) { i in
                        let f = Films.all[i], on = i == filmIndex
                        Button { pickDevFilm(i) } label: {
                            VStack(spacing: 4) {
                                ZStack {
                                    if let t = devThumbs[f.id] { Image(uiImage: t).resizable().scaledToFill() } else { Skeleton() }
                                }
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? R8.accent : Color.white.opacity(0.08), lineWidth: on ? 2 : 1))
                                (Text(Image(systemName: f.icon)).font(.system(size: 10)) + Text(" " + f.name).font(R8.small))
                                    .foregroundStyle(on ? R8.accent : R8.text.opacity(0.7))
                                    .multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    .frame(width: 72, alignment: .top)
                            }
                        }
                        .buttonStyle(.plain).id(i)
                        .accessibilityLabel("\(f.name) on your photo")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            .onAppear { pr.scrollTo(filmIndex, anchor: .center) }
            .onChange(of: filmIndex) { _, i in withAnimation(.easeOut(duration: 0.25)) { pr.scrollTo(i, anchor: .center) } }
        }
        .frame(height: 92)
    }
    /// the same as picking a film on the film row
    private func pickDevFilm(_ i: Int) {
        guard i != filmIndex else { return }
        if let r = lookRecipeNow, Films.all.first(where: { $0.id == r.film })?.family == "bw", Films.all[i].family != "bw" {
            say("\(lookNowName) stays black and white"); return
        }
        tick()
        swapFilmLook(to: Films.all[i].id)
        filmIndex = i; lutNow = ""; if lookRecipeNow == nil { recipeNow = "" }; noteGearChange()
    }
    /// each film of the row put on the photo for a moment and a small picture taken; the film in use goes back on after
    private func makeDevThumbs() {
        guard developing, !devThumbsBusy, let r = cam.renderer else { return }
        devThumbsBusy = true; devThumbs = [:]
        let ids = visibleFilms
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)          // the photo has come in and settled
            devFreeze = await r.grab()
            let keep = r.film
            for i in ids {
                guard developing else { break }
                r.film = Films.all[i]
                try? await Task.sleep(nanoseconds: 120_000_000)
                if let g = await r.grab() { devThumbs[Films.all[i].id] = Self.smallPicture(g) }
            }
            r.film = keep; push()
            try? await Task.sleep(nanoseconds: 150_000_000)
            devFreeze = nil; devThumbsBusy = false
        }
    }
    static func smallPicture(_ im: UIImage) -> UIImage {
        let k = 120 / max(1, min(im.size.width, im.size.height))
        let sz = CGSize(width: (im.size.width * k).rounded(), height: (im.size.height * k).rounded())
        return UIGraphicsImageRenderer(size: sz).image { _ in im.draw(in: CGRect(origin: .zero, size: sz)) }
    }
    private var developRow: some View {
        HStack(spacing: 40) {
            Button {
                cam.endDevelop(); tick()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { developing = false }
            } label: {
                Image(systemName: "xmark").font(R8.iconFont).foregroundStyle(R8.text)
                    .frame(width: 44, height: 44).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Close your photo and go back to the camera")
            Button {
                guard !developSaving else { return }
                guard !developSaved else { tick(); say("Already saved. Change something to save a new version."); return }
                Haptics.shutter(); fxPulse += 1
                let name = film.name
                guard let r = cam.renderer else { say("Could not save the photo."); return }
                developSaving = true
                r.takePhoto { img in
                    DispatchQueue.main.async {
                        developSaving = false
                        guard let img else { say("Could not save the photo."); return }
                        shots.addPhoto(img, film: name)
                        developSaved = true
                        say("Saved to Gallery in \(name.capitalized)")
                    }
                }
            } label: {
                Image(systemName: "checkmark").font(.system(size: 26, weight: .bold)).foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                    .frame(width: 66, height: 66).background(Circle().fill(R8.accent))
                    .frame(width: 80, height: 80)
                    .overlay { ShutterFX(recording: false, step: false, bursting: false, burstCount: 0, burstSpin: false, done: false, blink: 0, pulse: fxPulse) }
                    .containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Save this version to Gallery")
            Button { tick(); withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { showMore = true } } label: {
                Image(systemName: "slider.horizontal.3").font(R8.iconFont).foregroundStyle(R8.text)
                    .frame(width: 44, height: 44).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Edit the look")
        }
        .frame(height: 80)
        .frame(maxWidth: .infinity)
    }

    // MARK: - looks round the shutter (6 Dec)
    // Pulkit: "keep the fair night, blue hour, sun haze as circular thumbnails, like Instagram. I want casual shooting to be
    // accessible as well as tweaking to be there in a couple of taps." Knowing the camera and the film "feels like a LOT
    // to people": the screen asks for one choice. Three depths, each a tap deeper:
    //   1 shoot: swipe the circles; the one under the ring is on; press the ring.
    //   2 tweak: tap the name under the shutter for four sliders, and "Save as mine".
    //   3 everything: "All settings" opens the settings as before (camera, film, lens, wear, lab).
    // The camera button, the film row and the drawer leave the main screen. Set lookRing to false and the screen is as it was.
    static let lookRing = true
    static let unified = false
    /// the row of ways to shoot is on screen (Easy, or both modes in the one layout)
    private var stylesOn: Bool { Self.lookRing }          // (6 Dec, Pulkit: "port the same thing in pro") the same ways to shoot in Pro
    /// what spins round the shutter: the looks in Easy; in Pro the films in the row, then a plus to add films
    private var ringList: [(id: String, name: String, recipe: Recipe?, colours: [Color])] {
        guard Self.unified, !easy else { return ringItems }
        return visibleFilms.map { ("film:" + Films.all[$0].id, Films.all[$0].name, nil, [Color(white: 0.28), Color(white: 0.5)]) }
            + [("add", "Add films", nil, [Color(white: 0.16), Color(white: 0.22)])]
    }
    private var ringNowID: String { Self.unified && !easy ? "film:" + film.id : lookNowID }
    private var ringNowName: String { Self.unified && !easy ? film.name : lookNowName }
    private func ringPut(_ id: String) {
        guard Self.unified, !easy else { putOnLook(id); return }
        guard !recording else { return }
        if id == "add" { showTray = true; tick(); lookCentre = ringNowID; return }
        if id.hasPrefix("film:"), let i = Films.all.firstIndex(where: { "film:" + $0.id == id }), i != filmIndex {
            swapFilmLook(to: Films.all[i].id)
            filmIndex = i; recipeNow = ""                    // a film picked by hand: no look is on any more
        }
    }
    // (6 Dec, Pulkit: "B lens and easy pro toggle") Easy: the lenses round the shutter. Pro: the film row, camera and every setting.
    @AppStorage("proMode") private var proMode = false
    /// (6 Dec, Pulkit: "build this mode") one camera, no easy / pro switch: Easy's screen, plus Pro's camera button on the
    /// picture, its films (and the plus) at the top of the look's panel, its readout and test sheet in All settings (Lab)
    static let oneMode = true
    @AppStorage("showNumbersV2") private var showNumbers = false     // (6 Dec, Pulkit: "remove the text on top left") off; Lab can turn it on
    private var easy: Bool { Self.lookRing && (!proMode || Self.oneMode) }
    static var modeSwipe: Bool { lookRing && !oneMode }              // the easy / pro switch and its swipe
    private var readoutOn: Bool { Self.lookRing && (Self.oneMode ? showNumbers : !easy) }
    private var camOn: Bool { !Self.oneMode && !easy && !Self.unified }     // (6 Dec, B) the camera is chosen in the look's panel
    /// All settings, under the picture (its own property, so the camera screen stays quick for the compiler)
    private var moreSheet: some View {
        let fpsBinding = Binding<Int>(get: { fps }, set: { n in guard !recording else { return }; fps = n; cam.setFPS(n) })
        let done: () -> Void = { withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { showMore = false } }
        return MoreSheet(developing: developing, look: $look, cam: cam, film: film, fps: fpsBinding, fillH: snugPicture ? snugSizes.card : nil,
                         shape: $shape, recording: recording, inline: true, onDone: done, onTestSheet: testSheetAction, onChartSheet: { makeChartSheet() }, onColourCheck: { makeColourCheck() }, onLookPhotos: Self.looksOn ? { makeLookPhotos($0) } : nil,
                         recipeTitle: "\(camera.name) + \(lutInUse?.name ?? (film.name.prefix(1).uppercased() + film.name.dropFirst()))", canUndo: !lookUndo.isEmpty, onUndo: { undoSetting() }, canRedo: !lookRedo.isEmpty, onRedo: { redoSetting() },
                         presetKey: lookRecipeNow == nil ? "\(camID).\(film.id)" : "", say: { say($0) },
                         freshLook: { camera.vals == nil ? look.resetEffects() : CameraStore.fresh(camera, base: look, films: favs, film: film.id).look })
    }
    private var testSheetAction: (() -> Void)? {
        guard Self.oneMode else { return nil }
        return { makeTestSheet() }
    }
    @State private var showTweak = false
    @State private var lookCentre: String?                // the circle under the ring, while swiping
    @State private var lookToken = 0                       // the look is put on only once the swiping has stopped
    @State private var namingLook = false
    @State private var newLookName = ""
    @State private var savedLooks: [Recipe] = RecipeBox.load()
    private static let mineKey = "mine"
    /// every circle: "Mine" first (whatever was set by hand), then the app's looks, then the person's own saved looks
    private var ringItems: [(id: String, name: String, recipe: Recipe?, colours: [Color])] {
        // (7 Dec, quality of life) favourites come first, after Mine, in the order they were marked
        let all = allLookItems, front = lookFront.split(separator: ",").map(String.init)
        let favs = front.compactMap { id in all.first { $0.id == id } }
        return Array(all.prefix(1)) + favs + all.dropFirst().filter { !front.contains($0.id) }
    }
    private func toggleFavourite(_ id: String) {
        var front = lookFront.split(separator: ",").map(String.init)
        if let i = front.firstIndex(of: id) { front.remove(at: i); say("Removed from favourites") } else { front.append(id); say("Favourite: shows first") }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { lookFront = front.joined(separator: ",") }
        tick()
    }
    private var allLookItems: [(id: String, name: String, recipe: Recipe?, colours: [Color])] {
        [(Self.mineKey, "Mine", nil, [Color(white: 0.3), Color(white: 0.55)])]
        // (6 Dec, Pulkit: "if we are in 16mm then the filters should be of 16mm") only this camera's looks, so scrolling the
        // looks never changes the camera; your own saved looks show on the camera they were made on (older ones everywhere)
        // (6 Dec, Pulkit's B) every look, in camera order: a look carries its camera, which the pill names
        + Self.lookOrder.map { ($0.id.uuidString, $0.recipe.name, $0.recipe, $0.colours) }
        + savedLooks.map { ($0.id.uuidString, $0.name, $0, [Color(white: 0.35), Color(white: 0.6)]) }
    }
    static let lookOrder: [Vibe] = {
        let rank = ["super8": 0, "16mm": 1, "reel": 2, "plastic": 3, "instant": 4, "disposable": 5, "minidv": 6, "vhs": 7]
        let sorted = Vibes.all.enumerated().sorted { (rank[$0.element.recipe.cam ?? ""] ?? 9, $0.offset) < (rank[$1.element.recipe.cam ?? ""] ?? 9, $1.offset) }.map { $0.element }
        // (8 Dec) the newest looks first, so they can be found
        let newIDs = Vibes.newest.map { "5EE18000-0000-4000-8000-" + String(format: "%012d", $0) }
        let fresh = newIDs.compactMap { id in sorted.first { $0.id.uuidString == id } }
        return fresh + sorted.filter { v in !newIDs.contains(v.id.uuidString) }
    }()
    private var lookNowID: String { ringItems.contains { $0.id == recipeNow } ? recipeNow : Self.mineKey }
    private var lookNowName: String { ringItems.first { $0.id == lookNowID }?.name ?? "Mine" }

    /// (6 Dec, Pulkit: "swiping right on the screen has been associated with changing the filter") a sideways swipe on the
    /// picture moves the looks row one look along, the same as swiping the row itself
    private func stepLook(_ d: Int) {
        guard Self.looksOn, !recording, !bursting, !developing else { return }
        let items = ringItems
        guard let i = items.firstIndex(where: { $0.id == (lookCentre ?? lookNowID) }) else { return }
        let j = i + d
        guard items.indices.contains(j) else { Haptics.tick(); return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { lookCentre = items[j].id }
        tick()
        if Self.pagedCard { showLookTitle(items[j].name) }   // (7 Dec) a swipe on the picture names the look, on either page
    }
    private func putOnLook(_ id: String) {
        guard id != lookNowID, !recording else { return }
        lookBefore = lookNowID                                // (7 Dec) for Undo
        if Self.pagedCard, let n = ringItems.first(where: { $0.id == id })?.name { showLookTitle(n) }
        if lookNowID == Self.mineKey {                     // leaving your own settings: keep them for the way back
            let mine = Recipe(id: Self.mineID, name: "Mine", film: film.id, vals: RecipeCode.values(look), cam: camID)
            if let d = try? JSONEncoder().encode(mine) { UserDefaults.standard.set(d, forKey: "mineLook") }
        }
        if id == Self.mineKey {
            if let d = UserDefaults.standard.data(forKey: "mineLook"), let r = try? JSONDecoder().decode(Recipe.self, from: d) { useRecipe(r) }
            recipeNow = ""
        } else if let r = ringItems.first(where: { $0.id == id })?.recipe {
            useRecipe(r)
        }
    }

    /// (6 Dec, Pulkit: "5 small circles... not okay") One look: the scene fills the whole circle. The reel is only hinted:
    /// a thin dark rim, and the small hub at the centre with its three key slots, as on a real reel's spindle.
    private func lookCircle(_ item: (id: String, name: String, recipe: Recipe?, colours: [Color]), size: CGFloat) -> some View {
        let hub = size * 0.26
        return ZStack {
            LinearGradient(colors: item.colours, startPoint: .top, endPoint: .bottom)
            if let f = item.recipe?.film ?? (item.id.hasPrefix("film:") ? String(item.id.dropFirst(5)) : nil), let im = FilmPicker.kept[f] {
                Image(uiImage: im).resizable().scaledToFill()
            }
            if item.id == "add" {
                Image(systemName: "plus").font(R8.iconRow).foregroundStyle(R8.text)
            } else if item.id == Self.mineKey {
                Image(systemName: "slider.horizontal.3").font(R8.iconSmall).foregroundStyle(R8.text)
            } else {
                ReelHub().fill(Color(white: 0.1), style: FillStyle(eoFill: true))
                    .frame(width: hub, height: hub)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75))
            }
            Circle().strokeBorder(Color(white: 0.1), lineWidth: size * 0.05)          // the reel's rim
            Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .compositingGroup()
    }

    /// A sideways swipe on the picture: left for Pro, right for Easy. The switch on the picture shows which.
    private func swipeMode(_ d: Int) {
        guard canSwitchCamera else { return }
        let pro = d > 0
        guard pro != proMode else { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { slide.x = 0 }; Haptics.tick(); return }
        // as the cameras used to: the picture slides off, the Easy or Pro card lands in its place, then clears to the picture
        let cardW = UIScreen.main.bounds.width - 24
        switching = true
        withAnimation(.easeOut(duration: 0.24)) { slide.x = -CGFloat(d) * (cardW + Self.camGap) }
        tick()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { coverMode = pro; coverShown = true; slide.x = 0 }
            setMode(pro)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                withAnimation(.easeOut(duration: 0.35)) { coverShown = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { coverMode = nil; switching = false }
            }
        }
    }
    private func setMode(_ pro: Bool) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) { proMode = pro; showTweak = false }
        applyStyle(easyStyle)                              // (6 Dec) one strip of ways to shoot, the same in Easy and Pro
    }
    private func applyStyle(_ id: String) {
        photoMode = id == "photo" || id == "burst"
        stepPrint = id == "step" ? max(1, stepStrength) : 0
        cam.renderer?.step = stepPrint
        cam.renderer?.fxStyle = ["split": 1, "echo": 2, "prism": 3, "beat": 4, "burn": 5, "crystal": 6][id] ?? 0
    }
    /// (8 Dec) do what the app was opened for, once
    private func quickAction() {
        guard let what = QuickAction.pending else { return }
        QuickAction.pending = nil
        guard !recording else { return }
        if what == "shots" { showRecipes = false; showFilms = false; showShots = true; return }
        showShots = false; showRecipes = false; showFilms = false
        if let st = Self.styles.first(where: { $0.id == what }) {
            if !waysShown.contains(where: { $0.id == what }) { say("\(st.name) is not on this camera."); return }
            pickStyle(st)
        }
    }
    private func pickStyle(_ st: (id: String, note: Int, name: String, icon: String)) {
        guard !recording, !bursting, st.id != easyStyle else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { easyStyle = st.id }
        applyStyle(st.id)
        tick()
        withAnimation(.easeOut(duration: 0.2)) { modeNote = st.note }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { if modeNote == st.note { withAnimation(.easeOut(duration: 0.4)) { modeNote = nil } } }
        if st.id == "step" && !stepIntroSeen { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showStepIntro = true } }
    }

    /// (6 Dec, Pulkit: "visual consistency") Easy's ways of shooting are drawn by the film row's own strip: the same type,
    /// the same 44 glass capsule, the same orange lens with the sign beside the name, the same swipe and ticks.
    private var styleRow: some View {
        FilmScrubber(names: Self.styles.map { $0.name.lowercased() }, icons: Self.styles.map { $0.icon },
                     index: Binding(get: { Self.styles.firstIndex { $0.id == easyStyle } ?? 0 },
                                    set: { i in if Self.styles.indices.contains(i) { pickStyle(Self.styles[i]) } }),
                     locked: recording || bursting,
                     onLocked: { say("Stop recording to change how you shoot.") })
            .padding(.horizontal, 4)
            .frame(height: R8.round)
            .containerGlass(Capsule())
            .onAppear { if !Self.styles.contains(where: { $0.id == easyStyle }) { easyStyle = "video" }; applyStyle(easyStyle) }
    }

    /// (6 Dec, Pulkit) The camera, on the picture's bottom left in Pro, with its full name. A tap lists the cameras.
    private var camButton: some View {
        Menu {
            ForEach(Cameras.usable) { c in
                Button { switchTo(c); tick() } label: {
                    if c.id == camID { Label(c.name, systemImage: "checkmark") } else { Text(c.name) }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "movieclapper").font(R8.iconSmall)
                Text(camera.name).font(R8.body).kerning(R8.bodyKern).lineLimit(1)
                    .contentTransition(.opacity).animation(.easeOut(duration: 0.25), value: camID)
            }
            .foregroundStyle(R8.text)
            .padding(.horizontal, 14).frame(height: R8.round)
            .barGlass(Capsule())
            .contentShape(Capsule())
        }
        .menuOrder(.fixed)
        .disabled(recording)
        .accessibilityLabel("Camera: \(camera.name). Change camera")
    }

    /// Easy or pro, built as the shooting switch is: a 44 glass capsule, the orange lens under the one in use, footnote type.
    private var modeSwitch: some View {
        let seg: CGFloat = 56, at = CGFloat(proMode ? 1 : 0)
        return ZStack(alignment: .leading) {
            LensBody(press: 0).frame(width: seg, height: 36).offset(x: at * seg)
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { pro in
                    Button {
                        guard !recording, proMode != pro else { return }
                        swipeMode(pro ? 1 : -1)
                    } label: {
                        Text(pro ? "pro" : "easy").font(R8.body).kerning(R8.bodyKern)
                            .foregroundStyle(proMode == pro ? R8.accent : R8.text)
                            .frame(width: seg, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(GlassPress())
                    .accessibilityLabel(pro ? "Pro: films, camera and every setting" : "Easy: looks and ways of shooting")
                    .accessibilityAddTraits(proMode == pro ? .isSelected : [])
                }
            }
            .r8Lens(centre: CGPoint(x: seg / 2 + at * seg, y: 18), half: CGSize(width: seg / 2, height: 18), press: 0)
        }
        .padding(4).frame(width: seg * 2 + 8, height: R8.round).containerGlass(Capsule())
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: proMode)
        .disabled(recording)
    }

    /// (6 Dec, Pulkit: "wide frames pls") the looks as wide frames, like frames of film: the one in the middle is big, shows
    /// the scene through that look, and is the shutter (tap to shoot, hold for a burst in photo); the others shrink to
    /// slivers at the sides. wideFrames = false brings back the circles round the ring.
    static let wideFrames = true
    @State private var frameDrag: Double? = nil         // how many frames the finger has moved, while dragging
    @State private var frameBase: Int? = nil            // the frame in the middle when the drag began
    private var lookFramesRow: some View {
        GeometryReader { g in
            // (6 Dec, Pulkit's drawing) pills, all round-ended: wide in the middle, narrower beside it, slim beyond.
            // (6 Dec, Pulkit: "clean is not centre aligned") laid out by hand round a fixed middle, so the frame in the
            // middle is always at the exact centre and snaps like the other pickers (a scroll view slid when frames resized)
            // (6 Dec, Pulkit's B, as Instagram's camera) round looks that slide through a fixed shutter ring in the middle,
            // getting smaller towards the edges
            let tiles = Self.lookTiles, gw = g.size.width
            let big: CGFloat = tiles ? (gw * 0.38).rounded() : Self.circles ? 72 : 140
            let small: CGFloat = tiles ? ((gw - big - 16) / 2).rounded(.down) : Self.circles ? 52 : 58
            let slim: CGFloat = tiles ? small : Self.circles ? 44 : 32
            let h: CGFloat = tiles ? 100 : 80, gap: CGFloat = Self.circles ? 16 : 8
            let step: Double = tiles ? Double((big + small) / 2 + 8) : Self.circles ? 62 : 64   // (7 Dec) more room, so looks don't touch mid-swipe
            let _ = lookPics
            let items = lookList                                   // (7 Dec) the wand's three, or every look
            let mid = items.firstIndex { $0.id == (lookCentre ?? lookNowID) } ?? 0
            let last = Double(max(items.count - 1, 0))
            let p = min(max(Double(frameBase ?? mid) + (frameDrag ?? 0), -0.4), last + 0.4)
            let near = Int(min(max(p.rounded(), 0), last))
            let width: (Int) -> CGFloat = { i in
                let d = abs(Double(i) - p)
                if d < 1 { return big + (small - big) * CGFloat(d) }
                if d < 2 { return small + (slim - small) * CGFloat(d - 1) }
                return slim
            }
            let ws = items.indices.map(width)
            let lefts = ws.indices.map { i in ws[..<i].reduce(0) { $0 + $1 + gap } }
            let centreAt: (Double) -> CGFloat = { q in
                let lo = Int(min(max(q.rounded(.down), 0), last)), hi = Int(min(max(q.rounded(.up), 0), last))
                guard !ws.isEmpty else { return 0 }
                let cl = lefts[lo] + ws[lo] / 2, ch = lefts[hi] + ws[hi] / 2
                return hi == lo ? cl + CGFloat(q - Double(lo)) * (ws[lo] + gap) : cl + (ch - cl) * CGFloat(q - Double(lo))
            }
            // (7 Dec, Pulkit: "empty space bothers me") at the first or last look the row hugs the card's edge, no empty third
            let total = (lefts.last ?? 0) + (ws.last ?? 0)
            let free = g.size.width / 2 - centreAt(p)
            // (8 Dec, his screenshot: still a gap with three looks — they fill the card exactly, so the old "wider than the card"
            // test never held) a row that fits sits centred as a whole; a longer row hugs the edges at its ends
            let shift = !tiles ? free : total <= g.size.width + 1 ? (g.size.width - total) / 2 : min(0, max(g.size.width - total, free))
            ZStack(alignment: .leading) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                    let on = i == near
                    lookFrame(it, on: on, w: ws[i], h: Self.circles ? ws[i] : h, side: i < near ? -1 : i > near ? 1 : 0)
                        .contextMenu { favMenu(it.id) }               // (7 Dec, quality of life) hold a look: make it a favourite
                        .offset(x: lefts[i] + shift)
                        // (7 Dec) with the plain shutter a tap here only chooses a look; in the kept pill layout the middle one shoots
                        .onTapGesture {
                            if on { if !Self.plainShutter { shutterTap() } else { openEdit() } }   // (7 Dec) the chosen look: tap to edit
                            else { tick(); withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { lookCentre = it.id } }
                        }
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                            guard !Self.plainShutter else { return }
                            if on && recording && easyStyle == "burn" { burstFired = true; Haptics.shutter(); cam.renderer?.burn(); return }
                            if on && photoMode && !bursting { burstFired = true; startBurst() }
                        })
                        .accessibilityElement()
                        .accessibilityLabel(Self.plainShutter || !on ? it.name : (recording ? "Stop" : photoMode ? "Take photo with \(it.name)" : "Record with \(it.name)"))
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .leading)
            // (7 Dec, Pulkit: "the orange outline can be liquid glass. our guidelines") the ring is our selected glass,
            // a disc behind the middle look that shows as a glass rim round it; the looks slide over it
            .background { if Self.circles { glassRing(big + 16) } }
            .overlay { if Self.circles { shutterRing(big + 10) } }                  // the shot effects still play on the ring
            .overlay { Color.clear.frame(width: big, height: h).allowsHitTesting(false).tipAnchor("wshoot") }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 6)      // (7 Dec, Pulkit picked) the looks slide again; past the first look the card turns
                .onChanged { v in
                    guard !(recording || bursting) else { return }
                    if frameBase == nil { frameBase = mid }
                    frameDrag = -Double(v.translation.width) / step
                    let n = Int(min(max((Double(frameBase ?? mid) + (frameDrag ?? 0)).rounded(), 0), last))
                    if n != nearShown { nearShown = n; Haptics.tick() }   // a click as each frame reaches the middle
                }
                .onEnded { v in
                    guard let base = frameBase else { return }
                    if base == 0 && Double(base) - Double(v.translation.width) / step < -1.1 { cardPastEnd(-1) }   // (7 Dec) only from the first look already, and a long pull   // (7 Dec) past the first look: back to Camera
                    let goal = Int(min(max((Double(base) - Double(v.predictedEndTranslation.width) / step).rounded(), 0), last))
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        if items.indices.contains(goal) { lookCentre = items[goal].id }
                        frameDrag = nil; frameBase = nil
                    }
                })
            .mask(LinearGradient(stops: [.init(color: Self.lookTiles ? .black : .clear, location: 0), .init(color: .black, location: 0.1),
                                         .init(color: .black, location: 0.9), .init(color: Self.lookTiles ? .black : .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
        }
        .frame(height: Self.lookTiles ? 100 : Self.circles ? 96 : 84)                                          // (7 Dec, Pulkit: "the ring is getting clipped")
        .tipAnchor("burst")
        .tipAnchor("wlooks")
        .task { await fillLookPics(); refreshLookPic(lookToken) }
        .onAppear {
            lookCentre = lookNowID
            for t in ["strip", "camera", "films", "settings"] { markTip(t) }
        }
        .onChange(of: lookCentre) { _, id in
            guard let id, id != lookNowID else { return }
            lookToken += 1
            let t = lookToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if t == lookToken, lookCentre == id { putOnLook(id); refreshLookPic(t) } }
        }
        .onChange(of: recipeNow) { _, _ in if lookCentre != lookNowID { lookCentre = lookNowID } }
        .onChange(of: recording) { _, on in
            if on { shareToken += 1; shareURL = nil }; if on, lookCentre != lookNowID { lookCentre = lookNowID }
            if on { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { ringPulse = true } }
            else { withAnimation(.easeOut(duration: 0.2)) { ringPulse = false } }
        }
    }
    @State private var nearShown = -1
    @State private var ringPulse = false                // (6 Dec) the shutter ring breathes while filming
    @AppStorage("shootHintSeen") private var shootHintSeen = false
    @AppStorage("welcomeDone") private var welcomeDone = false
    @State private var welcomeStep = 0
    @State private var lookPics = 0
    /// (6 Dec, Pulkit's screenshot: the middle frame was a flat grey) a second after a look is put on, its frame gets a
    /// small picture of what the camera sees through it now, so the frame under your thumb always shows the real thing
    private func refreshLookPic(_ t: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard t == lookToken, !recording, !bursting, !developing, let r = cam.renderer else { return }
            let id = film.id
            r.takePeek { im in
                guard let im, let small = im.preparingThumbnail(of: CGSize(width: 360, height: 640)) else { return }
                DispatchQueue.main.async { FilmPicker.keep(id, small); withAnimation(.easeOut(duration: 0.25)) { lookPics += 1 } }
            }
        }
    }                     // goes up as each look's picture arrives, so the frames redraw
    /// (6 Dec, Pulkit: no dark frames) Every look gets a small picture of the scene through its film. The camera is put
    /// through each missing film for a moment with the picture on screen held still (a second or two, the first time
    /// only), as the film tray does. Never while recording, and the film in use is put back after.
    private func fillLookPics() async {
        let want = Set(ringItems.compactMap { $0.recipe?.film }).union([film.id])
        let missing = Films.all.filter { want.contains($0.id) && FilmPicker.kept[$0.id] == nil }
        // (6 Dec, Pulkit: "camera doesn't work") off: it paused the camera at every opening while it ran through the looks.
        // The looks are getting pictures of their own (Pulkit's plan); the one in use still gets its picture after a pick.
        guard Self.liveLookPics, !missing.isEmpty, !recording, let r = cam.renderer else { return }
        try? await Task.sleep(nanoseconds: 800_000_000)                     // the camera has settled after opening
        if Task.isCancelled || recording { return }
        cam.pause(true)
        for f in missing {
            if Task.isCancelled || recording { break }
            r.film = f
            try? await Task.sleep(nanoseconds: 130_000_000)
            // (6 Dec) a peek, which a real photo always goes before, answered once: by the picture, by nothing if a real
            // shot took its place, or by nothing after 2 s; it used to wait for ever and leave the picture held
            let im: UIImage? = await withCheckedContinuation { c in
                let once = Once()
                r.takePeek { im in if once.take() { c.resume(returning: im) } }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if once.take() { c.resume(returning: nil) } }
            }
            if im == nil { break }                                          // a shot or a stall: leave it for another time
            if let small = await im?.byPreparingThumbnail(ofSize: CGSize(width: 360, height: 640)) {
                FilmPicker.keep(f.id, small)
                withAnimation(.easeOut(duration: 0.25)) { lookPics += 1 }
            }
        }
        r.film = film
        try? await Task.sleep(nanoseconds: 100_000_000)
        cam.pause(false)
    }
    static let liveLookPics = false
    static let sharePill = false
    static let shootHint = false                        // (6 Dec) the welcome's "Tap to shoot" says it; the ring shows it                        // (6 Dec, Pulkit: "Remove the share pill")
    @State private var switchWords = true                // (7 Dec) Camera | Looks shows words, then folds to signs
    @State private var lookEditShown = false             // (7 Dec) the chosen look's edit sign, shown once the row has been still
    @State private var undoShot: Shot?                  // (7 Dec, quality of life) the shot just taken, for a few seconds: Undo
    @State private var shareURL: URL?                   // (6 Dec) the shot just saved, offered for sharing for a few seconds
    @State private var shareToken = 0

    /// one frame: the scene through the look (or its name). (6 Dec, Pulkit: "weird white outline. We should follow our
    /// guidelines") the middle one wears the selected pill: its brown and lit rim, the name in orange; the others the back
    /// pill's dark and rim. An orange rim only while filming.
    private func lookFrame(_ item: (id: String, name: String, recipe: Recipe?, colours: [Color]), on: Bool, w: CGFloat, h: CGFloat, side: Int = 0) -> some View {
        // (7 Dec, Pulkit's drawing "pills for the look mode") tiles: the outer corners follow the card's, the inner ones are tight
        // (7 Dec, Pulkit: "the cornering can be improved") corners that sit inside one another: the card is 32 round with 12
        // inside it, so a tile's outer corners are 20 and sit evenly in the card's; the inner ones are 14; and the picture inside
        // the chosen tile's ring is that much less again, so ring and picture keep an even band all the way round
        let cap = min(w, h) / 2, out: CGFloat = Self.lookTiles ? 20 : cap, inn: CGFloat = Self.lookTiles ? 14 : cap
        let shape = UnevenRoundedRectangle(topLeadingRadius: side < 0 ? out : inn, bottomLeadingRadius: side < 0 ? out : inn,
                                           bottomTrailingRadius: side > 0 ? out : inn, topTrailingRadius: side > 0 ? out : inn,
                                           style: .continuous)
        let band: CGFloat = on ? 6 : 0
        let picShape = UnevenRoundedRectangle(topLeadingRadius: max((side < 0 ? out : inn) - band, 4), bottomLeadingRadius: max((side < 0 ? out : inn) - band, 4),
                                              bottomTrailingRadius: max((side > 0 ? out : inn) - band, 4), topTrailingRadius: max((side > 0 ? out : inn) - band, 4),
                                              style: .continuous)
        let pic = item.id == Self.mineKey ? FilmPicker.kept[film.id] : item.recipe.flatMap { FilmPicker.kept[$0.film] }
        // (6 Dec, Pulkit: "the button doesn't look like a shutter") the middle one is drawn as a shutter: an orange ring,
        // a dark gap, the picture inside, as the iPhone's own shutter but long. While filming the ring breathes.
        let iw = on ? w - 12 : w, ih = on ? h - 12 : h
        return ZStack {
        ZStack {
            (on ? R8.selectedPillColour : R8.backPillColour)
            if Self.colourLooks {
                // (6 Dec, Pulkit: "use liquid glass gradient/color till we get images") the look's own two colours,
                // corner to corner, with a soft light from the top left; the glass edge is drawn over it below
                ZStack {
                    LinearGradient(colors: item.colours, startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(colors: [.white.opacity(0.35), .clear], center: UnitPoint(x: 0.3, y: 0.22),
                                   startRadius: 0, endRadius: iw * 0.6)
                }
                .frame(width: iw, height: ih)
            } else if let im = pic {
                Image(uiImage: im).resizable().scaledToFill()
                    .frame(width: iw, height: ih)
            } else if item.id != Self.mineKey && w > 50 {
                Text(item.name.lowercased()).font(on ? R8.body : R8.small)
                    .foregroundStyle(on ? R8.accent : R8.text.opacity(0.7))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity).padding(.horizontal, 8)
            }
            // (7 Dec, Pulkit: "no need to have this icon in the shutter button, it confuses") the mark stays only while
            // "Mine" waits in the row; as the shutter it is a plain shutter, like every look
            if item.id == Self.mineKey && !on {              // your own settings: the slider mark on a small dark disc, over the picture
                Image(systemName: "slider.horizontal.3").font(R8.iconSmall).foregroundStyle(on ? R8.accent : R8.text)
                    .frame(width: 30, height: 30).background(Circle().fill(R8.backPillColour))
            }
            if on && !Self.plainShutter {                     // the kept pill layout: the stop square in the middle look
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(R8.accent)
                    .frame(width: 26, height: 26)
                    .opacity(recording && stepPrint == 0 ? 1 : 0)
                    .scaleEffect(recording ? (breathe && !paused ? 0.94 : 1) : 0.3)
                    .animation(.spring(response: 0.32, dampingFraction: 0.62), value: recording)
            }
            if on && Self.colourLooks && Self.plainShutter {  // (7 Dec) the chosen look says its name, so you always know which it is
                // (7 Dec, Pulkit: "B but make it better") the name sits bottom left, like a caption; a moment after the row
                // stops, a small edit pill comes into the top right corner, the same gap from both edges. A dot on it: you've
                // changed this look. Hold the pill to see the look as it came; a tap edits.
                ZStack {
                    Text(item.id == Self.mineKey ? "Mine" : item.name).font(R8.small).foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .shadow(color: .black.opacity(0.6), radius: 3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.leading, 9).padding(.bottom, 7)
                    if lookEditShown && !recording {
                        lookEditPill
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(6)
                            .transition(.opacity.combined(with: .scale(scale: 0.5, anchor: .topTrailing)))
                    }
                }
            }
        }
        .frame(width: iw, height: ih)
        .clipShape(picShape)
        .overlay(DrawnGlass(shape: picShape, fill: .clear, bright: false).allowsHitTesting(false))
        }
        .frame(width: w, height: h)
        .overlay(shape.strokeBorder(R8.accent, lineWidth: 3)
                    .opacity(on && !Self.circles && !Self.oneMode ? (recording && !paused ? (ringPulse ? 0.3 : 1) : 1) : 0)
                    .allowsHitTesting(false))
        // (7 Dec, Pulkit: "the orange outline can be liquid glass. our guidelines") the middle pill's ring in our selected glass
        .overlay { if on && !Self.circles && Self.oneMode {
            DrawnGlass(shape: shape, fill: R8.selectedPillColour, bright: true)
                .mask(shape.strokeBorder(lineWidth: 6))
                .opacity(recording && !paused ? (ringPulse ? 0.45 : 1) : 1)
                .allowsHitTesting(false)
        } }
        .overlay { if on && !Self.circles { FrameFX(w: w, h: h, recording: false, step: stepPrint > 0, bursting: bursting, burstCount: burstCount,
                                   burstSpin: burstSpin, done: burstDone, blink: fxBlink, pulse: fxPulse) } }
        .opacity(on ? 1 : 0.75)
        .scaleEffect(on && shutterDip ? 0.94 : 1)
        .animation(.spring(response: 0.22, dampingFraction: 0.5), value: shutterDip)
        .contentShape(shape)
    }

    /// The circles slide under a fixed ring; the one that stops under it is put on.
    private var lookRingRow: some View {
        GeometryReader { g in
            let item: CGFloat = 58, gap: CGFloat = 14
            ZStack {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: gap) {
                        ForEach(ringList, id: \.id) { it in
                            let on = it.id == (lookCentre ?? ringNowID)
                            lookCircle(it, size: item)
                                .scaleEffect(on ? 1 : 0.78)
                                .opacity(on ? 1 : 0.85)
                                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: on)
                                .id(it.id)
                                .onTapGesture { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { lookCentre = it.id } }
                                .accessibilityElement().accessibilityLabel(it.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                                .accessibilityAction { lookCentre = it.id }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .id(easy)                                        // looks and films are two sets: the swap turns them over
                .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity), removal: .opacity))
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $lookCentre, anchor: .center)
                .contentMargins(.horizontal, (g.size.width - item) / 2, for: .scrollContent)
                .scrollDisabled(recording || bursting)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                             .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                ringShutter
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .frame(height: 84)
        .onAppear {
            lookCentre = ringNowID                            // the circle under the ring is the one that is on
            for t in ["strip", "camera", "films", "settings"] { markTip(t) }       // their buttons are not on this screen
        }
        .onChange(of: lookCentre) { _, id in
            guard let id, id != ringNowID else { return }
            Haptics.tick()
            lookToken += 1
            let t = lookToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if t == lookToken, lookCentre == id { ringPut(id) } }   // only once it has come to rest
        }
        .onChange(of: recipeNow) { _, _ in if lookCentre != ringNowID { lookCentre = ringNowID } }
        .onChange(of: filmIndex) { _, _ in if lookCentre != ringNowID { lookCentre = ringNowID } }
        .onChange(of: proMode) { _, _ in lookCentre = ringNowID }
        .onChange(of: recording) { _, on in if on, lookCentre != ringNowID { lookCentre = ringNowID } }
    }

    /// The shutter as a ring over the circle that is on, so the look shows through it. Filming: the orange square, as before.
    private var ringShutter: some View {
        Button(action: shutterTap) {
            ZStack {
                Circle().strokeBorder(burstFlash ? R8.accent : Color.white, lineWidth: 4).frame(width: 78, height: 78)
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(R8.accent)
                    .frame(width: 30, height: 30)
                    .opacity(recording && stepPrint == 0 ? 1 : 0)
                    .scaleEffect(recording ? (breathe && !paused ? 0.94 : 1) : 0.3)
                    .animation(.spring(response: 0.32, dampingFraction: 0.62), value: recording)
                Circle().fill(Color.white.opacity(0.001)).frame(width: 74, height: 74)       // the whole ring takes the press
            }
            .scaleEffect(shutterDip ? 0.9 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.5), value: shutterDip)
            .frame(width: 84, height: 84)
            .overlay {
                ShutterFX(recording: recording && !paused, step: stepPrint > 0, bursting: bursting, burstCount: burstCount,
                          burstSpin: burstSpin, done: burstDone, blink: fxBlink, pulse: fxPulse)
            }
            .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .tipAnchor("burst")
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            if photoMode && !bursting { burstFired = true; startBurst() }
        })
        .accessibilityLabel(recording ? "Stop" : photoMode ? "Take photo" : "Record")
    }

    /// Shots, the look's name (tap for the four sliders), turn the camera round.
    // MARK: - (7 Dec, Pulkit: "the default mode stays like this + a shutter button... kind of like pro and easy mode but
    // simpler", "keep the ui/ux approachable") Above the shutter sit either the looks or the camera and film strips.
    // Looks come first for new people; the round button beside the shutter swaps them, and is remembered. Someone who
    // keeps changing camera and film in the panel is asked once whether to keep those on the main screen.
    /// true: the plain shutter layout (7 Dec). false: the pill layout before it, kept whole (branch backup-pill-layout too)
    static let plainShutter = true
    @AppStorage("mainShows") private var mainShows = "looks"         // "looks" or "gear"
    @AppStorage("gearAsked") private var gearAsked = false
    @State private var gearChanges = 0
    @State private var gearAsk = false

    /// (7 Dec, Pulkit: "similar fade ... as filter row as well") in the card the films fade at both ends, as the cameras do;
    /// the plus stays whole
    static let edgeFade = LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                                 .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                         startPoint: .leading, endPoint: .trailing)
    /// (7 Dec, Pulkit: "gradient overlay on reel 8 and islands (left side) looks weird") an end fades only when there is
    /// more past it: the first item rests at the left edge, so that edge stays clear; the last, the right
    static func edgeFade(left: Bool, right: Bool) -> LinearGradient {
        LinearGradient(stops: [.init(color: left ? .clear : .black, location: 0), .init(color: .black, location: 0.12),
                               .init(color: .black, location: 0.88), .init(color: right ? .clear : .black, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
    }
    private func filmCapsuleBody(fadeEnds: Bool = false) -> some View {
        return HStack(spacing: 0) {
            filmStrip.tipAnchor("strip")
                .padding(.trailing, 10)          // (7 Dec, Pulkit's screenshot: kiwi's pill cut flat at the divider) room for the last pill
                // (14 Dec, Pulkit's screenshot: "sion3 250D" and "Vision3 20(" cut hard at the screen's edge) the fade reached 16
                // past the row, so its soft part fell off the screen: it now ends at the screen's edge, over a wider stretch
                // (14 Dec, Pulkit: "Velvia pill goes dark") this outer fade counted a place past the last film that is not on the
                // row, so the last film's pill faded at the edge. The strip fades its own ends (FilmScrubber), only where a name
                // really waits past the edge: that one is enough.   // (9 Dec) the fade reaches past the row so the end pill is never cut
            // (8 Dec, Pulkit: "lay all of them here") every film is in the row; the plus that opened the film tray is gone
        }
        .padding(.horizontal, 4)
        .frame(height: R8.round)
    }
    // MARK: - (7 Dec, Pulkit: "build it", the Pro layout made breezy) One strip for looks, films and cameras. A two-part
    // switch at its left: Looks | the camera's name. Looks: the ready-made recipes, each with its colours. The camera's
    // name: that camera's films; tap it again for the cameras, and picking one goes straight to its films. The strip
    // remembers what it showed. Tap the look or film in the pill for its sliders. The wand (looks only) puts the three
    // looks that suit the light first, and puts the first on; tap it again for every look.
    @AppStorage("stripShows") private var stripShows = "looks"         // "looks", "films" or "cams"
    @State private var suggested: [String]?

    private var unifiedRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                stripSwitch
                Group {
                    switch stripShows {
                    case "films": filmStrip
                    case "cams": camStripBreezy
                    default: lookStrip
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 4)
            .frame(height: R8.round)
            .containerGlass(Capsule())
            if stripShows == "looks" { wandButton.transition(.scale(scale: 0.6).combined(with: .opacity)) }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: stripShows)
    }
    /// the two-part switch: Looks | the camera (its films). Tapped again, the camera part lists the cameras.
    private var stripSwitch: some View {
        let looks = stripShows == "looks"
        return HStack(spacing: 0) {
            switchPart("Looks", on: looks) { stripShows = "looks" }
            switchPart(stripShows == "cams" ? "Camera" : camera.name, on: !looks) {
                stripShows = stripShows == "films" ? "cams" : "films"
            }
        }
        .padding(3)
        .background(Capsule().fill(R8.text.opacity(0.08)))
        .fixedSize()
    }
    private func switchPart(_ title: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button {
            guard !recording else { say("Stop recording to change this."); return }
            tick(); suggested = nil
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { act() }
        } label: {
            Text(title).font(R8.small).foregroundStyle(on ? R8.accent : R8.text.opacity(0.8))
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 10).frame(height: 30)
                .background { if on { LensOnly() } }
                .contentShape(Capsule())
        }
        .buttonStyle(GlassPress())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
    private var lookList: [(id: String, name: String, recipe: Recipe?, colours: [Color])] {
        guard let ids = suggested else { return ringItems }
        return ids.compactMap { id in ringItems.first { $0.id == id } }
    }
    private var lookStrip: some View {
        let items = lookList
        return FilmScrubber(names: items.map { $0.name }, icons: items.map { _ in "circle.fill" },
                            index: Binding(get: { items.firstIndex { $0.id == lookNowID } ?? 0 },
                                           set: { i in if items.indices.contains(i), items[i].id != lookNowID { putOnLook(items[i].id) } }),
                            locked: recording, onLocked: { say("Stop recording to change look.") },
                            onTapCurrent: { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { openFullSettings() } },
                            label: "Look", dots: items.map { $0.colours })
            .id(suggested?.joined() ?? "all")
    }
    /// the cameras; picking one goes straight to its films
    private var camStripBreezy: some View {
        let cams = Cameras.usable
        return FilmScrubber(names: cams.map { $0.name }, icons: cams.map { $0.icon },
                            index: Binding(get: { cams.firstIndex { $0.id == camID } ?? 0 },
                                           set: { i in
                                               guard cams.indices.contains(i) else { return }
                                               let c = camPicked(i, cams)
                                               if c.id != camID { switchTo(c) }
                                               DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                                   withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { stripShows = "films" }
                                               }
                                           }),
                            locked: recording, onLocked: { say("Stop recording to change camera.") },
                            onTapCurrent: { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { stripShows = "films" } },
                            label: "Camera", groupN: filmCamCount(cams), groupName: "Film", fold: filmCamOn ? 0 : 1)
    }
    private var wandButton: some View {
        let on = suggested != nil
        return Button {
            guard !recording else { return }
            tick()
            if on { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { suggested = nil }; return }
            // (8 Dec, Pulkit: "yes") the round wand reads what's in the picture too, the same as the pill, not only the light
            readScene { seen in
                let pick = sceneLooks(seen)
                print("Reel8 wand: scene \(seen ?? "none"), light \(cam.light.map { String(format: "%.2f %.0fK", $0.work, $0.kelvin) } ?? "none"), looks \(pick.ids.compactMap { id in Vibes.all.first { $0.id.uuidString == id }?.recipe.name })")
                guard !pick.ids.isEmpty else { say("No suggestion for this light yet."); return }
                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { suggested = pick.ids }
                if let first = pick.ids.first { putOnLook(first) }
                say(pick.why)
            }
        } label: {
            Image(systemName: "wand.and.stars").font(R8.iconFont).foregroundStyle(on ? R8.accent : R8.text)
                .frame(width: 44, height: 44)
                .background { if on { LensOnly() } }
                .containerGlass(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(on ? "Show every look" : "Suggest looks for this light")
    }
    /// (7 Dec, first version) what the light says: how dark it is (the camera's own exposure), how warm (its white
    /// balance), and the hour. Three looks that suit it. Next: what is in the picture (sky, faces, water, green).
    /// (7 Dec, the next round: "the wand reads the scene") a still from the camera goes through Apple's own picture labels, on
    /// the phone, nothing sent anywhere; the answer is a short word for the scene, or nil when nothing is clear
    private func readScene(_ done: @escaping (String?) -> Void) {
        guard let r = cam.renderer, !recording else { done(nil); return }
        let once = Once()
        let finish: (String?) -> Void = { v in if once.take() { DispatchQueue.main.async { done(v) } } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { finish(nil) }      // the light alone, if the picture is slow
        r.takePeek { im in
            guard let cg = im?.cgImage else { finish(nil); return }
            DispatchQueue.global(qos: .userInitiated).async {
                let req = VNClassifyImageRequest()
                try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
                let seen = (req.results ?? []).filter { $0.confidence > 0.3 }.map { $0.identifier.lowercased() }
                finish(Self.sceneWord(seen))
            }
        }
    }
    /// Apple's labels, grouped into the few scenes the looks are made for; the first that matches wins
    static func sceneWord(_ seen: [String]) -> String? {
        let groups: [(String, [String])] = [
            ("beach", ["beach", "shore", "ocean", "sea", "sand", "coast", "surf"]),
            ("snow", ["snow", "ice", "ski", "winter"]),
            ("food", ["food", "dish", "meal", "dessert", "drink", "coffee", "baked", "fruit", "vegetable"]),
            ("people", ["people", "person", "adult", "child", "baby", "portrait", "selfie", "crowd", "wedding"]),
            ("plants", ["plant", "flower", "tree", "garden", "grass", "foliage", "forest", "leaf"]),
            ("sky", ["sky", "cloud", "sunset", "sunrise", "dusk"]),
            ("street", ["street", "road", "city", "building", "car", "architecture", "skyscraper", "vehicle"]),
            ("indoors", ["interior", "room", "furniture", "kitchen", "bedroom", "living", "office", "indoor"]),
        ]
        for (word, keys) in groups where seen.contains(where: { s in keys.contains { s.contains($0) } }) { return word }
        return nil
    }
    private func sceneLooks(_ scene: String? = nil) -> (ids: [String], why: String) {
        let byName: (String) -> String? = { n in Vibes.all.first { $0.recipe.name == n }?.id.uuidString }
        let l = cam.light, work = l?.work ?? 0.5, k = l?.kelvin ?? 5500
        let hour = Calendar.current.component(.hour, from: Date())
        let night = work > 4, warm = k < 4300
        let names: [String], why: String
        switch scene {                                             // what's in the picture first, the light shading it
        case "beach"?: names = warm ? ["Golden hour", "Beach day", "Sun haze"] : ["Beach day", "Holiday", "Sun haze"]; why = "The beach"
        case "snow"?: names = ["Cold flash", "Cool day", "Silver"]; why = "Snow"
        case "food"?: names = night || warm ? ["Home movie", "Golden hour", "Snapshot"] : ["Snapshot", "Daydream", "Clean"]; why = "Food on the table"
        case "people"?: names = night ? ["Party", "Night out", "Family video"] : warm ? ["Golden hour", "Family video", "Pink fade"] : ["Snapshot", "Family video", "Pink fade"]; why = "People"
        case "plants"?: names = warm ? ["Golden hour", "Garden", "Daydream"] : ["Garden", "Daydream", "Faded print"]; why = "Plants and green"
        case "sky"?: names = warm ? ["Golden hour", "Sun haze", "Blue hour"] : ["Blue hour", "Cool day", "Grey morning"]; why = "The sky"
        case "street"?: names = night ? ["Late night", "Violet city", "Night out"] : ["Old city", "Documentary", "Silver"]; why = night ? "The street at night" : "The street"
        case "indoors"?: names = warm ? ["Home movie", "Home tape", "Faded print"] : ["Documentary", "Faded print", "Home tape"]; why = "Indoors"
        default: return lightLooks(byName, night: night, k: k, hour: hour)
        }
        return (names.compactMap(byName), "Suggested for: " + why.lowercased())
    }
    private func lightLooks(_ byName: (String) -> String?, night: Bool, k: Double, hour: Int) -> (ids: [String], why: String) {
        let names: [String], why: String
        if night {
            if k < 4000 { names = ["Fair night", "Late night", "Home movie"]; why = "Warm lights at night" }
            else { names = ["Violet city", "Late night", "Tape moon"]; why = "Cool light at night" }
        } else if k < 4300 && (hour >= 16 || hour <= 8) {
            names = ["Golden hour", "Sun haze", "Old city"]; why = "Low warm sun"
        } else if k < 3800 {
            names = ["Home movie", "Golden hour", "Documentary"]; why = "Warm indoor light"
        } else if k > 6500 {
            names = ["Grey morning", "Cool day", "Rainy window"]; why = "Soft, grey light"
        } else {
            names = ["Clean", "Garden", "Beach day"]; why = "Clear daylight"
        }
        return (names.compactMap(byName), "Suggested for: " + why.lowercased())
    }

    @State private var lookTitle: String?
    @State private var lookBefore: String?
    /// (7 Dec, quality of life) Undo, under the new look's name: back to the one before
    private func undoLook() {
        guard let b = lookBefore, b != lookNowID else { return }
        lookTitleTimer?.cancel()
        putOnLook(b); lookCentre = b; lookBefore = nil
        withAnimation(.easeOut(duration: 0.2)) { lookTitle = nil }
        tick()
    }
    @State private var lookTitleTimer: DispatchWorkItem?
    /// (7 Dec, Pulkit: "only in the looks mode", and when the picture is swiped) the name shows for a moment, then fades
    private func showLookTitle(_ n: String) {
        withAnimation(.easeOut(duration: 0.18)) { lookTitle = n }
        lookTitleTimer?.cancel()
        let w = DispatchWorkItem { withAnimation(.easeOut(duration: 0.5)) { lookTitle = nil } }
        lookTitleTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w)   // (7 Dec) a little longer: there's an Undo under it
    }

    // MARK: - (7 Dec, Pulkit's drawing) Each camera offers only the ways to shoot that suit it: Instant and Disposable take
    // photos, VHS films, MiniDV does both, the rest do everything. Picking a camera that can't do the current way moves to its first.
    private var waysShown: [(id: String, note: Int, name: String, icon: String)] {
        let only: [String]? = ["instant": ["photo"], "disposable": ["photo"], "minidv": ["video", "photo"], "vhs": ["video"]][camID]
        guard let only else { return Self.styles }
        return Self.styles.filter { only.contains($0.id) }
    }
    @State private var waysNamed = true
    @State private var waysNameTimer: DispatchWorkItem?
    /// (7 Dec, Pulkit: "i want the Photo to fade out") the chosen way says its name, then after a moment only its sign stays
    private func nameWay() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { waysNamed = true }
        waysNameTimer?.cancel()
        let w = DispatchWorkItem { withAnimation(.easeInOut(duration: 0.5)) { waysNamed = false } }
        waysNameTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: w)
    }
    /// (7 Dec, Pulkit: "put this vertical on the right") the ways to shoot as a column, built like the zoom column was: a glass
    /// capsule, each way a sign, the chosen one on our selected glass in orange. Only the ways this camera has.
    @AppStorage("waysHinted") private var waysHinted = false
    @State private var wayNamesShown = false
    @State private var wayScrub: Int?                   // (7 Dec, Pulkit: "scrubbing on the camera mode selector") the way under the finger
    private var waysColumn: some View {
        // (7 Dec, Pulkit: "should this auto collapse" — yes) it folds with the left stack: after a few seconds with no touch,
        // and while filming, only the chosen way shows; any touch on the screen opens it again
        let open = waysOpen && !recording
        let ways = open ? waysShown : waysShown.filter { $0.id == easyStyle }
        return VStack(spacing: 4) {
            ForEach(Array(ways.enumerated()), id: \.element.id) { i, w in
                let on = wayScrub.map { $0 == i } ?? (w.id == easyStyle)
                Image(systemName: w.icon).font(R8.iconSmall)
                    .foregroundStyle(on ? R8.accent : R8.text)
                    .rotationEffect(turnAngle).animation(.spring(response: 0.4, dampingFraction: 0.8), value: phoneTurn.value)
                    .frame(width: 36, height: 36)
                    // (12 Dec 13:21, Pulkit: "let go of the dark pill in the camera medium" — yes) the chosen way is its orange
                    // sign on the column's light glass, as a quick setting that is on; no dark disc, open or folded
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !recording, !bursting else { say("Stop recording to change how you shoot."); return }
                        if !open { waysWake(); return }               // folded: the first tap opens it
                        pickStyle(w); waysWake()
                    }
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    .accessibilityElement().accessibilityLabel(w.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)   // (11 Dec, audit) VoiceOver had no name for these
                    // (7 Dec, the next round) the first time, each sign says its name beside it for a few seconds
                    .overlay(alignment: .trailing) {
                        if (wayNamesShown || wayScrub == i) && open {
                            Text(w.name).font(R8.small).foregroundStyle(on ? R8.accent : R8.text)
                                .fixedSize()
                                .padding(.horizontal, 10).frame(height: 28)
                                .background(Capsule().fill(Color.black.opacity(0.55)))
                                .offset(x: -48)
                                .transition(.opacity.combined(with: .offset(x: 10)))
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityElement().accessibilityLabel(w.name)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        // (7 Dec) slide a finger up or down the column: the lens follows it with a click at each way and says its name;
        // let go and that way is chosen
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 6)
            .onChanged { v in
                waysWake()
                guard open, !recording, !bursting, !ways.isEmpty else { return }
                let i = min(max(Int(v.location.y / 40), 0), ways.count - 1)
                if i != wayScrub { withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { wayScrub = i }; Haptics.tick() }
            }
            .onEnded { _ in
                if let i = wayScrub, ways.indices.contains(i), ways[i].id != easyStyle { pickStyle(ways[i]) }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { wayScrub = nil }
                waysWake()
            })
        .padding(4)
        .containerGlass(Capsule())
        .onAppear {
            fitWay()
// (10 Dec, Pulkit) it no longer opens by itself when the app starts: only a tap opens it
        }
        .onChange(of: camID) { _, _ in fitWay() }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: easyStyle)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: open)
    }
    private func fitWay() {
        let ways = waysShown
        if !ways.contains(where: { $0.id == easyStyle }), let first = ways.first { easyStyle = first.id }
        applyStyle(easyStyle)
    }

    // MARK: - (7 Dec, Pulkit's drawing: "once you swipe, you get the recipe pre made filters") Under the picture, one card with
    // two pages and the shutter row. Page one: the camera row and its films, for people who build their own. Page two: the
    // ready-made looks, the same pills as before. Swipe the card sideways (anywhere but on a row, which scrubs) or tap the
    // dots. The app opens on the page used last; the looks the first time. The ways to shoot sit on the picture's foot.
    static let pagedCard = true
    /// (8 Dec, Pulkit: "remove looks all together from this build, first we need to sort out the pro mode") one switch: off,
    /// the app is the camera, its films and the sliders. Hidden, not deleted: the looks page and its switch, the Camera/Looks
    /// page settings, the wand, swipe-to-change-look, the look's name on the picture, "Every look on my photos", the first
    /// tip about looks, the look in the slider panel's title, and Save (the quick save pill, "Save as mine", saved looks).
    static let looksOn = false
    static let lookTiles = true                                         // (7 Dec, Pulkit's drawing) the looks as three tiles across the card
    @AppStorage("cardPage") private var cardPage = 1                    // 0 camera and film, 1 the looks
    @AppStorage("camPageOn") private var camPageOn = true               // (8 Dec, Pulkit) a page turned off in settings
    @AppStorage("looksPageOn") private var looksPageOn = true
    private var bothPages: Bool { Self.looksOn && camPageOn && looksPageOn }
    private var onlyPage: Int { Self.looksOn && looksPageOn ? 1 : 0 }
    private func headerShown(_ p: Int) -> Bool { bothPages || p == 1 || (Self.looksOn && canQuickSave && !recording) }
    @AppStorage("pagerHinted2") private var pagerHinted = false   // (7 Dec) new key: the nudge came back with the scroll pager

    private var pagedOn: Bool { easy && Self.oneMode && Self.pagedCard && !showTweak && !showMore && !developing }

    // (7 Dec, Pulkit: "it can move like windows", as the picture did between cameras) each page is its own window, the
    // shutter row with it; while the finger moves them the next window slides in from the side, a gap between them
    /// (8 Dec) the Camera | Looks card on its own, so developing a photo can use it too
    private var cardPager: some View {
        Group {
            if bothPages {
                WindowPager(page: $cardPage, hinted: $pagerHinted, gap: 16, onTurn: { tick() },
                            first: StackBreak { cardWindow(0) }, second: StackBreak { cardWindow(1) })
            } else {
                StackBreak { cardWindow(onlyPage) }     // (8 Dec) one page left: just that card, no title or dots
            }
        }
            .frame(height: headerShown(bothPages ? cardPage : onlyPage) || bothPages ? 100 + R8.round + 10 + 20 : (developing ? R8.round + 4 : Self.rowsTight + 4))
            .onAppear { if !bothPages { cardPage = onlyPage } }
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: switchWords)
            .task(id: cardPage) {                                  // (8 Dec) after 3 s still, the titles fold to signs; a turn wakes them
                switchWords = true
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled else { return }
                switchWords = false
            }
            .onChange(of: bothPages) { _, b in if !b { cardPage = onlyPage } }     // (7 Dec, "left space on the left") no extra side padding: the card lines up with the picture
    }
    /// (10 Dec) the camera and film rows by themselves, drawn close: cameras 36, 2 between, films 44
    private static let rowsTight: CGFloat = R8.round + 6 + R8.round     // (10 Dec) the camera row is 44 high now, a little air between the two rows of glass
    private var pagedCard: some View {
        // (7 Dec, Pulkit: "should we just group it till the first two rows, the preview - shutter and flip stays static")
        // only the rows swipe; the shutter row, Edit and the dots stay where your thumb is. The swipe lives in its own small
        // view, so a moving finger redraws only the rows and not the whole camera screen
        VStack(spacing: bothPages ? 12 : 14) {       // (10 Dec, Pulkit: "add some distance... (20px)") 14 here makes 20 from the film pill to the shutter's ring
            // (7 Dec, Pulkit: "i want the card/box to end below the filter row") the dark card holds only the rows; the shutter
            // row and Edit sit on the black below it
            // (7 Dec, Pulkit picked B) Camera | Looks are tabs along the card's top: the card says what it holds
            // (7 Dec, Pulkit: "whole card slides") each page is a whole card — box, title and rows — and a sideways swipe
            // anywhere on it slides the whole card away and the other one in, like windows; the rows take taps only
            StackBreak { cardPager }
            // (7 Dec, "not working") the rows are all sliders that keep a sideways finger for themselves, so the swipe between
            // windows comes from the still part under them: swipe across the shutter row or Edit row and the rows above turn
            // (7 Dec, Pulkit: "it would make a lot of sense") Edit, the wand and Camera | Looks sit right under the card they
            // change; the shutter row goes last, nearest the thumb
            VStack(spacing: 16) {
            // (7 Dec, Pulkit picked 3) Save and the wand moved up into the card's header; this row is gone
            bottomRow
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { v in
                let dx = v.translation.width, dy = v.translation.height
                guard abs(dx) > 50, abs(dx) > abs(dy) * 1.5, !recording else { return }
                let goal = dx < 0 ? 1 : 0
                guard goal != cardPage else { return }
                tick(); cardPage = goal                        // the pager glides the rows across
            })
            .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
    }
    /// (7 Dec) one whole card: its title line, its rows, its box
    private func cardWindow(_ p: Int) -> some View {
        VStack(spacing: 10) {
            if headerShown(p) { cardHeader(p) }             // (8 Dec) one page and nothing to show on its title line: no line
            StackBreak { cardRows(p) }
        }
        // (9 Dec, Pulkit: "spacing and padding") with no box the rows take the box's room: no inset at the sides, so the names run
        // to the picture's edges (where the fades are), and a little even air above and below. Was 12 at the sides, 8 top, 12 bottom.
        // (9 Dec, Pulkit's screenshot: Provia 100F's pill cut flat at the right end) a few points at the sides so the chosen
        // pill at either end of the row keeps its whole shape, edit sign and rim included
        .padding(.vertical, bothPages ? 6 : 2).padding(.horizontal, 4)
        // (9 Dec, Pulkit: "remove the big Liquid Glass fill from the two rows") no card behind the camera and film rows: they sit
        // on the black. The card was a dark fill (white 0.04) with a faint rim (white 0.08, 1 pt), radius 32. Its rounded
        // clip cut the pill at the row's ends, so it only clips now when two pages can slide (with looks on).
        .clipShape(RoundedRectangle(cornerRadius: bothPages ? 32 : 0, style: .continuous))
    }
    /// one window's rows: camera and film, or the looks
    @ViewBuilder private func cardRows(_ p: Int) -> some View {
        if p == 0 {
            VStack(spacing: bothPages ? 8 : 6) {
                cameraRow.padding(.horizontal, 4).frame(height: R8.round)   // (10 Dec, Pulkit's sketch) two glass pills; they were bare orange names, 36 high, with faded ends
                // (13 Dec, Pulkit: "no point a pill and a thumbnail here") developing a photo, the thumbnails under the card pick the film
                if !developing { StackBreak { filmCapsuleBody(fadeEnds: true) } }      // (8 Dec, Pulkit: "bottom pill will be like this") no capsule behind the films either, as the cameras
            }
            .frame(height: bothPages ? 100 : (developing ? R8.round : Self.rowsTight))
        } else {
            lookFramesRow.frame(height: 100)
        }
    }
    /// (7 Dec) the chosen look's recipe, and whether you have changed it since
    private var lookRecipeNow: Recipe? { ringItems.first { $0.id == lookNowID }?.recipe }
    private var lookEdited: Bool {
        guard let r = lookRecipeNow else { return false }
        return RecipeCode.values(RecipeCode.apply(r.vals, to: look)) != RecipeCode.values(look) || r.film != film.id
    }
    private var lookEditPill: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                Circle().fill(R8.selectedPillColour)
                Circle().strokeBorder(R8.accent.opacity(0.35), lineWidth: 1)
                Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .semibold)).foregroundStyle(R8.accent)
            }
            .frame(width: 26, height: 26)
            if lookEdited {
                Circle().fill(R8.accent).frame(width: 7, height: 7)
                    .overlay(Circle().strokeBorder(.black, lineWidth: 1))
                    .offset(x: 1, y: -1)
            }
        }
        .contentShape(Circle().inset(by: -8))
        .onTapGesture { openEdit() }
        .onLongPressGesture(minimumDuration: 0.2, maximumDistance: 30, perform: {}, onPressingChanged: { down in
            guard lookEdited, let r = lookRecipeNow else { return }
            if down { Haptics.compare(); cam.renderer?.look = RecipeCode.apply(r.vals, to: look) } else { cam.renderer?.look = look }
        })
        .accessibilityElement().accessibilityLabel(lookEdited ? "Edit your version. Hold to see the look as it came" : "Edit this look")
        .accessibilityAddTraits(.isButton)
    }
    /// (7 Dec, Pulkit: "show a + b = night out") what a look is made of: film + camera, then its changes with their numbers
    @ViewBuilder private var recipeLine: some View {
        if let r = lookRecipeNow {
            let filmName = Films.all.first { $0.id == r.film }?.name ?? r.film
            let camName = r.cam.flatMap { c in Cameras.usable.first { $0.id == c }?.name }
            let changes = r.vals.sorted { $0.key < $1.key }.compactMap { k, v in Self.ingredient[k].map { "\($0) \(v)" } }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    recipePill(filmName) { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showTweak = false; cardPage = 0 } }
                    if let camName {
                        Text("+").font(R8.small).foregroundStyle(R8.text.opacity(0.5))
                        recipePill(camName) { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showTweak = false; cardPage = 0 } }
                    }
                    Spacer(minLength: 0)
                }
                if !changes.isEmpty {
                    Text("+ " + changes.joined(separator: ", ")).font(.footnote).foregroundStyle(R8.text.opacity(0.6))
                }
            }
        }
    }
    private func recipePill(_ name: String, _ go: @escaping () -> Void) -> some View {
        Button { tick(); go() } label: {
            Text(name).font(R8.small).foregroundStyle(R8.accent)
                .padding(.horizontal, 12).frame(height: 28)
                .background(Capsule().fill(R8.selectedPillColour))
        }
        .buttonStyle(GlassPress())
    }
    static let ingredient: [String: String] = [
        "df": "diffusion", "bl": "bloom", "ha": "halo", "gr": "grain", "fi": "warmth", "co": "dark corners", "fl": "flicker",
        "wo": "wobble", "du": "dust", "sm": "smudge", "we": "wear", "gl": "halation", "cy": "cyan", "ma": "magenta", "ye": "yellow",
        "pu": "push", "pc": "colour punch", "ag": "expired", "by": "bleach bypass", "cr": "cross process", "ro": "roll-off",
        "ed": "edge outline", "se": "colour smear", "lb": "lens bend", "lf": "fringing", "ls": "soft edges", "lp": "purple fringing", "og": "old glass", "st": "star filter", "pm": "rainbow streaks",
        "sh": "shadow colour", "sa": "shadow strength", "lh": "light colour", "la": "light strength",
    ]
    /// (7 Dec) a row swiped on past its end turns the card: past the last on Camera goes to Looks, past the first on Looks back
    private func cardPastEnd(_ d: Int) {
        guard !recording, bothPages else { return }
        let goal = d > 0 ? 1 : 0
        guard goal != cardPage else { return }
        tick(); withAnimation(.spring(response: 0.17, dampingFraction: 1.0)) { cardPage = goal }
    }
    /// (8 Dec, Pulkit: "it should directly take us into the deeper settings") the chosen film (or its slider sign) opens every
    /// setting at once, titled with the camera and film as a recipe; Undo there goes back up to 30 steps
    private func openFullSettings() { lookUndo = []; lookRedo = []; lastUndoMark = .distantPast; showTweak = false; showMore = true }
    /// (10 Dec, Pulkit: Undo should also undo a film change) the film you were on is one step, with the settings as they were
    private func recordFilmUndo(_ oldID: String) {
        guard showMore, !undoing else { return }
        lookRedo = []
        if Date().timeIntervalSince(lastUndoMark) < 0.15, var last = lookUndo.popLast() {      // the film brought its own colour: one step, not two
            if last.film == nil { last.film = oldID }
            lookUndo.append(last)
        } else {
            lookUndo.append(UndoStep(look: look, film: oldID))
            if lookUndo.count > 30 { lookUndo.removeFirst(lookUndo.count - 30) }
        }
        lastUndoMark = Date()
    }
    private func recordUndo(_ old: Look) {
        guard showMore, !undoing else { return }
        lookRedo = []
        if Date().timeIntervalSince(lastUndoMark) > 0.7 {           // one drag of a slider is one step
            lookUndo.append(UndoStep(look: old, film: nil))
            if lookUndo.count > 30 { lookUndo.removeFirst(lookUndo.count - 30) }
        }
        lastUndoMark = Date()
    }
    private func undoSetting() {
        guard let prev = lookUndo.popLast() else { return }
        undoing = true
        lookRedo.append(UndoStep(look: look, film: film.id))
        if let id = prev.film, let i = Films.index(of: id), i != filmIndex { filmIndex = i }      // (10 Dec, Pulkit: yes) a film change is undone too
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { look = prev.look }
        lastUndoMark = .distantPast
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { undoing = false }
        tick()
    }
    private func redoSetting() {
        guard let next = lookRedo.popLast() else { return }
        undoing = true
        lookUndo.append(UndoStep(look: look, film: film.id))
        if let id = next.film, let i = Films.index(of: id), i != filmIndex { filmIndex = i }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { look = next.look }
        lastUndoMark = .distantPast
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { undoing = false }
        tick()
    }
    private func openEdit() {
        guard !recording else { say("Stop recording to edit."); return }
        tick(); withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { openFullSettings() }
    }
    private func lookTitleCard(_ n: String) -> some View {
        VStack(spacing: 10) {
            Text(n).font(.title2.weight(.semibold)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.75), radius: 8, y: 1)
                .allowsHitTesting(false)
            if lookBefore != nil {
                Button { undoLook() } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward").font(R8.small).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 30)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                }
                .buttonStyle(GlassPress())
            }
        }
        .rotationEffect(turnAngle)
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
        .id(n)
    }
    /// (7 Dec, quality of life) the grid, the level and the self-timer's count, drawn over the picture (one view, so the
    /// picture's long chain of layers stays quick for the compiler)
    @ViewBuilder private var pictureHelpers: some View {
        ZStack {
            if gridOn && !showMore && !developing && !cleanScreen { ThirdsGrid() }
            if levelOn && !showMore && !developing && !recording && !cleanScreen { LevelLine(turn: phoneTurn.value) }
            if let n = countdown { countdownNumber(n) }
            if qolOn && !showMore && !developing && !cleanScreen { qolPicture }
        }
    }
    /// (8 Dec, QoL) on the picture: the focus glow and ruler, the brightness graph, the roll counter
    @ViewBuilder private var qolPicture: some View {
        ZStack {
            if focusOpen, let g = focusGlow {
                Image(uiImage: g).resizable().scaledToFill().allowsHitTesting(false).transition(.opacity)
            }
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    if rollLen > 0 { rollCounter }
                    Spacer(minLength: 0)
                    if graphOn { brightnessGraph }
                }
                .padding(.horizontal, 12).padding(.top, readoutOn ? 44 : 12)
                Spacer(minLength: 0)
                if focusOpen { focusRuler.padding(.horizontal, 64).padding(.bottom, 64).transition(.opacity) }
            }
        }
        .task(id: focusOpen) {
            while focusOpen && !Task.isCancelled {
                let g = await Task.detached(priority: .userInitiated) { [cam] in cam.focusEdges() }.value
                focusGlow = g
                try? await Task.sleep(nanoseconds: 220_000_000)
            }
            focusGlow = nil
        }
        .task(id: graphOn) {
            while graphOn && !Task.isCancelled {
                let b = await Task.detached(priority: .utility) { [cam] in cam.brightness() }.value
                withAnimation(.easeOut(duration: 0.25)) { graph = b }
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
        }
    }
    private var focusRuler: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Near").font(R8.small).foregroundStyle(R8.text.opacity(0.6))
                Spacer()
                Button(focusManual ? "Auto" : "Focus") {
                    guard focusManual else { return }
                    focusManual = false; cam.setManualFocus(nil); tick(); say("Focus: auto")
                }
                .font(R8.small.weight(.semibold)).foregroundStyle(R8.accent)
                Spacer()
                Text("Far").font(R8.small).foregroundStyle(R8.text.opacity(0.6))
            }
            RulerSlider(value: Binding(get: { focusPos }, set: { v in focusPos = v; focusManual = true; cam.setManualFocus(v) }), lo: 0)
                .frame(height: 22)
                .accessibilityElement().accessibilityLabel("Focus").accessibilityValue(focusManual ? "\(Int(focusPos * 100))" : "Auto")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .containerGlass(Capsule())
    }
    private var brightnessGraph: some View {
        HStack(alignment: .bottom, spacing: 1) {
            ForEach(Array(graph.enumerated()), id: \.offset) { _, v in
                Capsule().fill(R8.text.opacity(0.85)).frame(width: 2, height: max(1, CGFloat(v) * 34))
            }
        }
        .frame(width: 128, height: 36, alignment: .bottom)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .containerGlass(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    /// a roll of film: how much is left. Hold it to load a new roll.
    private var rollCounter: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let live = recording ? max(0, ctx.date.timeIntervalSince(recStart) - pausedTotal) : 0
            let left = max(0, Double(rollLen) - rollUsed - live)
            HStack(spacing: 6) {
                Text(left > 0 ? "\(Self.clock(left)) left" : "Roll finished").font(R8.small.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(left > 0 ? R8.text : R8.accent)
                Text("of \(Self.clock(Double(rollLen)))").font(R8.small).foregroundStyle(R8.text.opacity(0.55))
            }
            .padding(.horizontal, 12).frame(height: 32)
            .containerGlass(Capsule())
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            guard !recording else { return }
            rollUsed = 0; Haptics.notch(); say("New roll loaded")
        }
        .accessibilityLabel("Roll counter").accessibilityHint("Hold to load a new roll")
    }
    private var lockLayer: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.001).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) { lockHint = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { withAnimation(.easeIn(duration: 0.3)) { lockHint = false } }
                }
                .onLongPressGesture(minimumDuration: 0.6) {
                    withAnimation(.easeOut(duration: 0.2)) { screenLocked = false; lockHint = false }
                    Haptics.notch(); say("Screen open")
                }
            if lockHint {
                HStack(spacing: 8) {
                    Image(systemName: "lock.iphone").font(R8.iconSmall).foregroundStyle(R8.accent)
                    Text("Locked · hold to open").font(R8.body).kerning(R8.bodyKern).foregroundStyle(R8.text)
                }
                .padding(.horizontal, 18).frame(height: R8.round).containerGlass(Capsule())
                .padding(.bottom, 160).allowsHitTesting(false).transition(.opacity)
            }
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { withAnimation(.easeIn(duration: 0.3)) { lockHint = false } } }
    }
    /// (8 Dec, QoL) the roll counter: a clip's length is taken off the roll; the clip stops by itself when the roll runs out
    @State private var rollToken = 0
    private func rollTrack(_ on: Bool) {
        guard qolOn, rollLen > 0 else { return }
        rollToken += 1
        if on {
            let left = Double(rollLen) - rollUsed
            if left <= 0.5 {
                DispatchQueue.main.async { if recording { shutterTap() }; say("Roll finished. Hold the counter to load a new roll") }
                return
            }
            let t = rollToken
            DispatchQueue.main.asyncAfter(deadline: .now() + left) {
                guard rollToken == t, recording else { return }
                shutterTap(); say("Roll finished. Hold the counter to load a new roll")
            }
        } else {
            rollUsed = min(Double(rollLen), rollUsed + max(0, Date().timeIntervalSince(recStart) - pausedTotal))
        }
    }
    static func clock(_ s: Double) -> String { let t = Int(s.rounded()); return String(format: "%d:%02d", t / 60, t % 60) }
    private func countdownNumber(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 96, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 10)
            .rotationEffect(turnAngle)
            .contentTransition(.numericText(countsDown: true))
            .allowsHitTesting(false)
    }
    private func shareRecipe(_ id: String) -> Recipe? {
        if id == Self.mineKey {
            guard let d = UserDefaults.standard.data(forKey: "mineLook") else { return nil }
            return try? JSONDecoder().decode(Recipe.self, from: d)
        }
        let item = ringItems.first { $0.id == id }
        return item?.recipe
    }
    @ViewBuilder private func favMenu(_ id: String) -> some View {
        if id != Self.mineKey {
            let fav = lookFront.split(separator: ",").contains(Substring(id))
            Button(fav ? "Remove from favourites" : "Favourite: show first", systemImage: fav ? "star.slash" : "star") { toggleFavourite(id) }
        }
        // (7 Dec, quality of life) send a look to a friend: the recipe link, which opens it in their Reel 8
        if let r = shareRecipe(id), let u = RecipeCode.link(r) {
            ShareLink(item: u, subject: Text(r.name), message: Text("My Reel 8 look: \(r.name)")) { Label("Share this look", systemImage: "square.and.arrow.up") }
        }
    }
    /// (7 Dec, quality of life) before a clip: a gentle word when space or battery is low, so a clip doesn't cut off halfway
    private func lowWarning() {
        let mb = Recorder.freeMB()
        UIDevice.current.isBatteryMonitoringEnabled = true
        let b = UIDevice.current.batteryLevel, charging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
        var w: [String] = []
        if mb < 2000 { w.append("space for about \(max(1, Int(Double(mb) / 180))) min of video") }      // about 3 MB a second
        if b >= 0 && b < 0.15 && !charging { w.append("battery at \(Int((b * 100).rounded()))%") }
        if !w.isEmpty { say("Low: " + w.joined(separator: ", ")) }
    }

    /// (7 Dec) the wand, as a small pill beside Edit: three looks that suit the light come first and the first goes on;
    /// tapped again, every look is back
    private var wandPill: some View {
        let on = suggested != nil
        return Button {
            guard !recording else { return }
            tick()
            if on { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { suggested = nil }; return }
            readScene { seen in                                    // (7 Dec) what's in the picture, then the light
                let pick = sceneLooks(seen)
                guard !pick.ids.isEmpty else { say("No suggestion for this light yet."); return }
                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { suggested = pick.ids; lookCentre = pick.ids.first }
                say(pick.why)
            }
        } label: {
            // (8 Dec, Pulkit picked 2) a small glass circle, 36 across, the sign only; our selected lens under it while the
            // suggestions are on
            Image(systemName: "wand.and.stars").font(R8.iconSmall).foregroundStyle(R8.accent)
                .frame(width: 36, height: 36)
                .background { if on { LensBody(press: 0).padding(3) } }
                .containerGlass(Circle())
                .frame(width: 40, height: R8.round)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(on ? "Show every look" : "Suggest looks for this light")
    }
    /// (7 Dec) Camera | Looks: both names, the one showing lit in our selected pill. Tapping changes the rows above;
    /// a swipe across the shutter row still works
    private func headerSwitch(_ p: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { i in
                let on = p == i
                HStack(spacing: 6) {
                    Image(systemName: i == 0 ? "camera" : "swatchpalette").font(R8.iconSmall)
                    if on && switchWords {
                        Text(i == 0 ? "Camera" : "Looks").font(R8.body).kerning(R8.bodyKern).fixedSize()
                            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
                    }
                }
                .foregroundStyle(on ? R8.accent : R8.text.opacity(0.55))
                .padding(.horizontal, on && switchWords ? 12 : 0)
                .frame(minWidth: 30, minHeight: 30)
                .background { if on { LensBody(press: 0) } }
                .accessibilityElement().accessibilityLabel(i == 0 ? "Camera and film" : "Looks")
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .frame(height: 36)
        .containerGlass(Capsule())
        .frame(height: R8.round)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !recording else { say("Stop recording to change this."); return }
            switchWords = true
            tick(); withAnimation(.spring(response: 0.17, dampingFraction: 1.0)) { cardPage = p == 0 ? 1 : 0 }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: switchWords)
    }
    /// (7 Dec, Pulkit picked 3) the card's header: a quiet title (Camera or Looks) with two small dots, tapped or swiped to
    /// change; Save (once something has changed) and, on Looks, the wand on the right
    private func cardHeader(_ p: Int) -> some View {
        HStack(spacing: 8) {
            // (8 Dec, Pulkit picked 2, "with the liquid glass") Camera | Looks: two signs in a small glass capsule, 36 high,
            // the page that shows on our selected lens, its sign orange; it says its name for a few seconds after a turn
            if bothPages { headerSwitch(p) }
            Spacer(minLength: 0)
            // (8 Dec, Pulkit: "exchange places of save and wand") the wand first, Save at the far right
            if p == 1 { wandPill.transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .trailing))) }
            if Self.looksOn && canQuickSave && !recording { quickSavePill.transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .trailing))) }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: cardPage)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: canQuickSave)
    }
    /// (7 Dec) the card's two tabs: our type, the chosen one orange with a short orange line under it that slides across
    @Namespace private var tabNS

    /// counts camera and film changes made in the panel while the looks are on the main screen
    private func noteGearChange() {
        guard showTweak, mainShows == "looks", !gearAsked else { return }
        gearChanges += 1
    }
    private var gearAskPanel: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { answerGear(false) }
            VStack(alignment: .leading, spacing: 0) {
                Text("Keep camera and film on the main screen?").font(.headline)
                Text("You change them often. The button beside the shutter swaps back to looks any time.")
                    .font(.subheadline).foregroundStyle(R8.text.opacity(0.55)).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button { answerGear(false) } label: {
                        Text("Not now").font(.body.weight(.medium)).foregroundStyle(R8.text)
                            .frame(maxWidth: .infinity).frame(height: R8.round).background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                    Button { answerGear(true) } label: {
                        Text("Keep them").font(.body.weight(.semibold)).foregroundStyle(R8.accent)
                            .frame(maxWidth: .infinity).frame(height: R8.round).background(Capsule().fill(R8.selectedPillColour))
                    }
                }
                .buttonStyle(GlassPress())
                .padding(.top, 18)
            }
            .foregroundStyle(R8.text)
            .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 18)
            .barGlass(RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous))
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
        .transition(.opacity)
    }
    private func answerGear(_ yes: Bool) {
        gearAsked = true; tick()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { gearAsk = false; if yes { mainShows = "gear" } }
    }

    private var lookPillRow: some View {
        HStack(spacing: 12) {
            // (6 Dec, Pulkit: "bring the gallery and flip icons closer to the pill, consistent spacing") the three sit
            // together, 12 apart, as one group in the middle
            if Self.oneMode { Spacer(minLength: 0) }
            shotsButton
            Button {
                guard !recording else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { openFullSettings() }; tick()   // Pro: every setting
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3").font(R8.iconRow).foregroundStyle(R8.accent)
                    pillWords
                }
                .foregroundStyle(R8.text)
                .padding(.horizontal, 18).frame(maxWidth: Self.oneMode ? nil : .infinity).frame(height: R8.round)
                .containerGlass(Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(GlassPress())
            .tipAnchor("wmore")
            .layoutPriority(1)                                                  // the words win over the gaps beside it
            .accessibilityLabel("\(ringNowName). Change")
            flipButton
            if Self.oneMode { Spacer(minLength: 0) }
        }
        .frame(height: R8.round)
    }

    /// (6 Dec, Pulkit: "tape moon and reel 8 feels out of touch") how the look and its camera sit together in the pill
    static let pillStyle = 3
    @ViewBuilder private var pillWords: some View {
        let look = Text(ringNowName).font(R8.body).kerning(R8.bodyKern)
        switch Self.oneMode ? Self.pillStyle : 0 {
        case 1:                                                                  // one line, one size, a dot between
            HStack(spacing: 6) {
                look.lineLimit(1)
                Text("·").font(R8.body).foregroundStyle(R8.text.opacity(0.4))
                Text(camera.name).font(R8.body).kerning(R8.bodyKern).foregroundStyle(R8.text.opacity(0.6)).lineLimit(1)
            }
        case 2:                                                                  // two lines: the look, its camera under it
            VStack(alignment: .leading, spacing: 0) {
                look.lineLimit(1)
                Text(camera.name).font(R8.small).foregroundStyle(R8.text.opacity(0.55)).lineLimit(1)
            }
        case 3:                                                                  // the camera as a small tag
            HStack(spacing: 8) {
                look.lineLimit(1).fixedSize()
                Text(camera.name).font(R8.small).foregroundStyle(R8.text.opacity(0.75)).lineLimit(1).fixedSize()   // never "Sup…"
                    .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(R8.text.opacity(0.12)))
            }
        default:
            look.lineLimit(1)
        }
    }

    static let colourLooks = true                          // (6 Dec) colours on the look circles until each look has its picture
    static let circles = false   // (7 Dec, Pulkit's wife: the pills, "it's unique") back to the pills; true = the round looks under a fixed ring

    /// the fixed ring in the middle of the looks: the shutter. It breathes while filming; the shot effects play on it.
    private func glassRing(_ d: CGFloat) -> some View {
        // (7 Dec, Pulkit: the disc "looks like a brown blob" mid-swipe) a ring of our glass with a clear middle
        DrawnGlass(shape: Circle(), fill: R8.selectedPillColour, bright: true)
            .frame(width: d, height: d)
            .mask(Circle().strokeBorder(lineWidth: 6))
            .opacity(recording && !paused ? (ringPulse ? 0.45 : 1) : 1)          // it breathes while filming
            .scaleEffect(shutterDip ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.5), value: shutterDip)
            .allowsHitTesting(false)
    }
    private func shutterRing(_ d: CGFloat) -> some View {
        Circle().strokeBorder(R8.accent, lineWidth: 3)
            .opacity(Self.oneMode ? 0 : (recording && !paused ? (ringPulse ? 0.3 : 1) : 1))   // one mode: the glass ring instead
            .frame(width: d, height: d)
            .overlay { FrameFX(w: d, h: d, recording: false, step: stepPrint > 0, bursting: bursting, burstCount: burstCount,
                               burstSpin: burstSpin, done: burstDone, blink: fxBlink, pulse: fxPulse) }
            .scaleEffect(shutterDip ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.5), value: shutterDip)
            .allowsHitTesting(false)
    }

    /// (6 Dec, Pulkit's B) the cameras, by name, at the top of the look's panel: the one place a camera is chosen
    // (7 Dec, Pulkit: "scrubbing doesn't work while shifting from reel 8 <> super 8 <> 16mm <> Plastic cam") the cameras
    // as the same strip as the films: drag along it and it ticks through them, tap one, settles on the nearest
    // (10 Dec, Pulkit: "i would ideally like them clubbed under film, once pressed they split into three. if i then press on
    // instant, then they collapse again") 8mm, 16mm and 35mm stand on the camera row as one name, Film, while another
    // camera is in use. Picking Film goes to the film camera used last (8mm the first time) and the three open out;
    // picking any other camera folds them back into Film.
    private static let filmCams: Set<String> = ["super8", "16mm", "reel"]
    private var filmCamOn: Bool { Self.filmCams.contains(camID) }
    private func filmCamCount(_ cams: [ReelCamera]) -> Int { cams.prefix { Self.filmCams.contains($0.id) }.count }
    private func camPicked(_ i: Int, _ cams: [ReelCamera]) -> ReelCamera {
        if filmCamOn { UserDefaults.standard.set(camID, forKey: "filmCamLast") }          // remembered as the row is left
        guard !filmCamOn, i < filmCamCount(cams) else { return cams[i] }
        let last = UserDefaults.standard.string(forKey: "filmCamLast") ?? "super8"
        return cams.first { $0.id == last && Self.filmCams.contains($0.id) } ?? cams[0]
    }
    // (10 Dec, Pulkit's sketch, "a for now") two glass pills. On a film camera: 8mm, 16mm and 35mm in the first, the chosen
    // one in the lens, and the other cameras in the second with none chosen. On another camera: the first pill is just
    // "Film" (a tap goes to the film camera used last), and the second holds the others with the chosen one in the lens.
    // The second pill takes the rest of the row; its names slide sideways inside it when they do not all fit.
    // (12 Dec, Pulkit: "keep the 8mm, 16mm etc row fill less - like the way it was earlier ... instead of pills, lets
    // separate them by xx, yy, zz | aa, bb, cc") no glass behind the cameras: the film cameras, a thin line, then the others,
    // all plain names; the one in use in orange with its sign, as on 8 Dec. Kept from the pills: a tap or a scrub picks,
    // locked while recording, the others slide and fade at their ends, swiping past the end turns the card.
    private var cameraRow: some View {
        let cams = Cameras.usable, n = filmCamCount(cams)
        let film = Array(cams.prefix(n)), rest = Array(cams.dropFirst(n))
        // (12 Dec, Pulkit: "8mm, 16mm, 35mm can collapse into 'film' if they are not selected. the spacing should be
        // dynamic") on another camera the three fold into one word, "Film" (a tap goes back to the film camera used last);
        // the line and the other cameras move left into the room it gives back
        return HStack(spacing: 0) {
            if filmCamOn {
                FilmScrubber(names: film.map { $0.name }, icons: film.map { $0.icon },
                             index: Binding(get: { film.firstIndex { $0.id == camID } ?? 0 },
                                            set: { i in if film.indices.contains(i), film[i].id != camID { _ = camPicked(i, cams); switchTo(film[i]); noteGearChange() } }),
                             locked: recording, onLocked: { say("Stop recording to change camera.") }, label: "Film camera",
                             plain: true)
                    .frame(width: FilmScrubber.plainWidth(film.map { $0.name }), height: R8.round)
                    .transition(.opacity)
            } else {
                Button {
                    guard !recording else { say("Stop recording to change camera."); return }
                    tick(); switchTo(camPicked(0, cams)); noteGearChange()
                } label: {
                    Text("Film").font(R8.body).kerning(R8.bodyKern).foregroundStyle(R8.text)
                        .padding(.horizontal, 14).frame(height: R8.round).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Film cameras")
                .transition(.opacity)
            }
            Rectangle().fill(R8.text.opacity(0.28)).frame(width: 1, height: 16).padding(.horizontal, 4)
                .accessibilityHidden(true)
            FilmScrubber(names: rest.map { $0.name }, icons: rest.map { $0.icon },
                         index: Binding(get: { rest.firstIndex { $0.id == camID } ?? 0 },
                                        set: { i in if rest.indices.contains(i), rest[i].id != camID { _ = camPicked(n + i, cams); switchTo(rest[i]); noteGearChange() } }),
                         locked: recording, onLocked: { say("Stop recording to change camera.") },
                         onPastEnd: showTweak ? nil : { d in cardPastEnd(d) }, label: "Other cameras", plain: true, none: filmCamOn)
                .frame(maxWidth: .infinity).frame(height: R8.round)
                .mask(Self.edgeFade(left: !filmCamOn && (rest.firstIndex { $0.id == camID } ?? 0) > 1, right: true).padding(.vertical, -16))
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: filmCamOn)
    }

    /// Depth 2: four sliders that matter, Reset, Save as mine, and the way to every setting.
    private var tweakPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(Self.looksOn ? lookNowName + (lookEdited ? " · edited" : "") : "\(camera.name) · \(film.name)").font(.headline)   // (8 Dec) the look stays on when you change it; looks off: the camera and film you are on
                Spacer()
                Button("Reset") { resetAsk = true; tick() }
                .font(.subheadline.weight(.medium)).foregroundStyle(R8.accent).disabled(recording)
                .alert("Reset all settings?", isPresented: $resetAsk) {
                    Button("Reset", role: .destructive) { resetTweaks(); if !recording { say("Settings reset") } }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("The sliders go back to how they started.") }
                Button { withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { showTweak = false }; tick() } label: {
                    Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02))
                        .modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .buttonStyle(GlassPress()).accessibilityLabel("Done").padding(.leading, 8)
            }
            if Self.looksOn { recipeLine }      // (7 Dec) what this look is made of
            // (6 Dec, one mode) Pro's films, with the plus that adds more, at the top of the panel: the same capsule as Pro's row
            // (7 Dec, Pulkit: "same fade out effect as we have on the main screen pills") the rows fade at their ends here too
            // (8 Dec, Pulkit: "i think we should remove this") the camera and film rows no longer repeat here: they are picked
            // on the card; this panel only fine-tunes the pair named in its title
            if Self.lutsOn, let l = luts.first(where: { $0.id == lutNow }) { lutControls(l) }
            // (6 Dec, Pulkit: "screen to be 50-50") the four sliders two by two, so the panel takes half the screen
            // and the picture keeps the other half
            Grid(horizontalSpacing: 20, verticalSpacing: 6) {
                GridRow {
                    tweakSlider("Warmth", value: $look.filter, range: -1...1, left: "Cool", right: "Warm")
                    tweakSlider("Grain", value: Binding(get: { (look.grain + 1) / 2 }, set: { look.grain = $0 * 2 - 1 }),   // (8 Dec, Pulkit: "either it is 0 or 100") 0 none, 50 the film's own, 100 twice
                                range: 0...1, left: "None", right: "More", rest: 0.5)
                }
                GridRow {
                    tweakSlider("Halation", value: $look.glow, range: 0...1, left: "None", right: "Strong")
                    tweakSlider("Fade", value: $look.lab.age, range: 0...1, left: "None", right: "Faded")
                }
            }
            HStack(spacing: 10) {
                if Self.looksOn {
                    Button { newLookName = ""; namingLook = true } label: {
                        Label("Save as mine", systemImage: "bookmark").font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity).frame(height: R8.round)
                            .containerGlass(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
                    }
                    .buttonStyle(GlassPress())
                }
                Button {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showTweak = false; showMore = true }; tick()
                } label: {
                    HStack(spacing: 4) { Text("All settings"); Image(systemName: "chevron.right").font(R8.iconSmall) }
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity).frame(height: R8.round)
                        .containerGlass(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
                }
                .buttonStyle(GlassPress())
            }
            .padding(.top, 2)
        }
        .foregroundStyle(R8.text)
        .padding(16)
        .containerGlass(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .alert("Name your look", isPresented: $namingLook) {
            TextField("Name", text: $newLookName)
            Button("Save") { saveLook() }
            Button("Cancel", role: .cancel) {}
        }
    }
    /// (7 Dec, Pulkit: LUTs) the LUT in use: how strong, and "Flat" for LUTs made for log footage (they look washed out
    /// without it); a long press on the name takes the LUT off the phone
    private func lutControls(_ l: UserLut) -> some View {
        HStack(spacing: 12) {
            Label(l.name, systemImage: "camera.filters").font(R8.small).lineLimit(1).frame(maxWidth: 120, alignment: .leading)
                .contextMenu {
                    Button("Take off") { lutNow = "" }
                    Button("Delete LUT", role: .destructive) { LutStore.delete(l.id); luts = LutStore.all(); lutNow = "" }
                }
            Slider(value: $lutAmt, in: 0...1).tint(R8.accent).accessibilityLabel("LUT strength")
            Button { lutFlat.toggle(); tick() } label: {
                Text("Flat").font(R8.small).foregroundStyle(lutFlat ? R8.accent : R8.text)
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(Capsule().fill(lutFlat ? R8.selectedPillColour : Color.white.opacity(0.08)))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel(lutFlat ? "Flat on: for log LUTs" : "Flat off")
        }
    }
    /// (6 Dec, Pulkit: "this is not consistent slider") the same row as every slider in settings: name, the value in
    /// orange once it moves, and the ruler with its round knob, ticks, catch at zero and double-tap to put back.
    private func tweakSlider(_ name: String, value: Binding<Float>, range: ClosedRange<Float>, left: String, right: String, rest: Float = 0) -> some View {
        let v = value.wrappedValue, lo = range.lowerBound
        let n = Int((v * 100).rounded())
        let dead = name == "Halation" && Films.stopsHalation(film.id)     // (12 Dec) this film stops halation: greyed, says so
        let text = dead ? "Not on this film" : lo < 0 ? (n == 0 ? "Normal" : n > 0 ? "\(right) \(n)" : "\(left) \(-n)") : (n == 0 ? "None" : "\(n)")   // (8 Dec, Pulkit: "grain shows none, but there's grain") the middle of a two-sided slider is the film's own amount, not none, as in Settings
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.subheadline).lineLimit(1)
                Spacer()
                Text(text).font(dead ? .footnote : .footnote.monospaced()).lineLimit(1).minimumScaleFactor(0.8)
                    .contentTransition(.numericText(value: Double(v)))
                    .animation(.snappy(duration: 0.2), value: v)
                    .foregroundStyle(dead ? R8.text.opacity(0.45) : abs(v) < 0.005 ? R8.text.opacity(0.35) : R8.accent)
            }
            RulerSlider(value: value, lo: lo,
                        reset: { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { value.wrappedValue = rest }; tick() })
                .frame(height: 22)
                .opacity(dead ? 0.3 : 1).allowsHitTesting(!dead)
                .accessibilityElement()
                .accessibilityLabel(name)
                .accessibilityValue(text)
                .accessibilityAdjustableAction { d in
                    let step: Float = d == .increment ? 0.05 : -0.05
                    value.wrappedValue = min(1, max(lo, ((v + step) * 100).rounded() / 100))
                }
        }
        .frame(height: 56, alignment: .bottom)
    }
    /// (8 Dec) mina's colour moved into the film itself: the sliders Pulkit set by hand on Reel 8 + mina go back to 0, once,
    /// the first time that pair is on, so the colour is not doubled. (The first try ran only at launch, when mocha was on.)
    /// (10 Dec, Pulkit: "If exposure and contrast are tweaked in cortado, then it should be filter specific, not global.
    /// Same with internal settings. If I have changed the value of cyan magenta etc, it reflects everywhere") each film
    /// on each camera keeps its own sliders. Picking another film puts this one's away and brings that one's back (or
    /// the camera's own start the first time). What belongs to the camera's body (wobble, flicker, dust, corners, frame,
    /// lens) and the shot's switches stay as they are. With a look on, the look's settings stay (a film picked inside
    /// a look only changes what is underneath).
    private static let bodyKeys: Set<String> = ["wo", "fl", "du", "co", "lb", "lf", "ls", "lp"]
    private func swapFilmLook(to newID: String) {
        guard newID != film.id, lookRecipeNow == nil else { return }
        let d = UserDefaults.standard
        var mine = look; mine.compare = false
        if let data = try? JSONEncoder().encode(mine) { d.set(data, forKey: "filmLook.\(camID).\(film.id)") }
        var next: Look
        if let data = d.data(forKey: "filmLook.\(camID).\(newID)"), let l = try? JSONDecoder().decode(Look.self, from: data) { next = l }
        else { next = RecipeCode.apply(camera.vals ?? [:], to: Look()); next.ev = 0; next.contrast = 0
            // (11 Dec, Pulkit picked "B") a real-film lamp stock starts as loaded indoors: no 85 filter, so daylight shows blue
            // (11 Dec 19:40, back with today's colour) a real-film lamp stock starts as loaded indoors: no 85 filter
            // (13 Dec night, his 500T lamp photo: blacks purple, the lab pulling blue x2) since the 12 Dec rebuild the lamp films are
            // shown by their own name (500T, 200T), not as "500T_B", so this missed them and they started with the 85 filter on:
            // shot under lamps the film came out deep orange and the lab pulled it back hard, turning the darks purple
            if FilmRenderer.tungsten.contains(Films.pairB[newID] ?? newID) { next.lab.no85 = true } }
        for f in RecipeCode.floats where Self.bodyKeys.contains(f.key) { next[keyPath: f.path] = mine[keyPath: f.path] }
        next.lab.border = mine.lab.border; next.leak = mine.leak; next.autoExposure = mine.autoExposure; next.compare = false
        if showMore && !undoing {                    // one Undo step: the film you were on, with its sliders as they were
            lookUndo.append(UndoStep(look: mine, film: film.id))
            if lookUndo.count > 30 { lookUndo.removeFirst(lookUndo.count - 30) }
            lookRedo = []; lastUndoMark = Date()
        }
        undoing = true                               // the swap itself is not a second step
        look = next
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { undoing = false }
    }
    private func moveMinaColour() {
        let key = "ownColourMoved2.400H"
        guard !UserDefaults.standard.bool(forKey: key), Films.all.indices.contains(filmIndex), Films.all[filmIndex].id == "400H", camID == "reel" else { return }
        UserDefaults.standard.set(true, forKey: key)
        if abs(look.cyan - 0.72) < 0.02, abs(look.magenta - 0.52) < 0.02 {
            look.cyan = 0; look.magenta = 0; look.yellow = 0; look.filter = 0; look.lab.punch = 0
        }
    }
    /// (8 Dec, Pulkit: "on reel 8 <> mina I press reset, why am I taken to plastic cam <> islands?") Reset never changes
    /// the camera or the film you are on. With a look on: the look's own settings, on this camera's body. With no look:
    /// this camera's own starting settings. (Before, with no look it went back to the last saved "Mine", camera and all.)
    private func resetTweaks() {
        guard !recording else { return }
        let start = RecipeCode.apply(camera.vals ?? [:], to: look)
        if Self.looksOn, lookNowID != Self.mineKey, let r = ringItems.first(where: { $0.id == lookNowID })?.recipe {
            let body: Set<String> = ["wo", "fl", "du", "co", "lb", "lf", "ls", "lp"]
            var l = RecipeCode.apply(r.vals, to: look)
            if (r.cam ?? camID) != camID {
                for f in RecipeCode.floats where body.contains(f.key) { l[keyPath: f.path] = start[keyPath: f.path] }
                l.lab.border = start.lab.border
            }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = l }
            if let i = Films.index(of: r.film), i != filmIndex { filmIndex = i }
            UserDefaults.standard.set(r.id.uuidString, forKey: "recipeNow")
        } else {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = start }
        }
    }
    /// (7 Dec, Pulkit: quick save on the main screen, "on the left side of camera and looks") shown only once something
    /// has changed: a look you've edited, or your own settings moved from where they start
    private var canQuickSave: Bool {
        if lookRecipeNow != nil { return lookEdited }
        return !RecipeCode.values(look).isEmpty
    }
    @State private var saveWord = true
    private var quickSavePill: some View {
        // (8 Dec, Pulkit picked 2: "save disappears leaving only the icon") a small glass capsule, 36 high: the sign and
        // "Save", then after 2 s only the sign in a circle
        Button { quickSave() } label: {
            HStack(spacing: 6) {
                Image(systemName: "bookmark").font(R8.iconSmall).foregroundStyle(R8.accent)
                if saveWord {
                    Text("Save").font(R8.body).kerning(R8.bodyKern).foregroundStyle(R8.text).fixedSize()
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
                }
            }
            .padding(.horizontal, saveWord ? 12 : 0)
            .frame(minWidth: 36, minHeight: 36)
            .containerGlass(Capsule())
            .frame(height: R8.round)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Save these settings as a new look")
        .onAppear { saveWord = true }
        .task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { saveWord = false }
        }
    }
    /// one tap: the camera, film and settings become a new look, named after what it started from ("Ember 1")
    private func quickSave() {
        guard !recording else { return }
        let base = (lookRecipeNow?.name ?? film.name).capitalized
        let taken = Set(RecipeBox.load().map { $0.name })
        var k = 1
        while taken.contains("\(base) \(k)") { k += 1 }
        let r = Recipe(name: "\(base) \(k)", film: film.id, vals: RecipeCode.values(look), cam: camID)
        var all = RecipeBox.load(); all.insert(r, at: 0); RecipeBox.save(Array(all.prefix(RecipeBox.most)))
        Haptics.shutter()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            savedLooks = RecipeBox.load()
            recipeNow = r.id.uuidString
            lookCentre = recipeNow
        }
        say("Saved as \(r.name) in Looks")
    }
    private func saveLook() {
        let name = RecipeCode.clean(newLookName)
        guard !name.isEmpty else { return }
        let r = Recipe(name: name, film: film.id, vals: RecipeCode.values(look), cam: camID)
        var all = RecipeBox.load(); all.insert(r, at: 0); RecipeBox.save(Array(all.prefix(RecipeBox.most)))
        savedLooks = RecipeBox.load()
        recipeNow = r.id.uuidString
        lookCentre = recipeNow
        say("Saved. It is with the circles now")
    }

    private var qolWatch: some View {
        Color.clear
            // (8 Dec) Edit opened on a photo being developed closes with it
            .onChange(of: developing) { _, d in if !d && showTweak { showTweak = false } }
            // (7 Dec, quality of life) a new shot: for four seconds the gallery button offers Undo
            .task(id: "\(lookCentre ?? lookNowID) \(frameDrag == nil)") {
                if lookEditShown { withAnimation(.easeOut(duration: 0.15)) { lookEditShown = false } }
                guard frameDrag == nil else { return }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { lookEditShown = true }
            }
            .onChange(of: shots.list.first?.id) { _, _ in
                guard let f = shots.list.first, f.date > Date().addingTimeInterval(-6) else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { undoShot = f }
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if undoShot?.id == f.id { withAnimation(.easeOut(duration: 0.25)) { undoShot = nil } } }
            }
            // (7 Dec, quality of life) battery saver: Low Power Mode, or under 20% and not charging, lightens the film's work
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in saverCheck() }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in saverCheck() }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in DispatchQueue.main.async { saverCheck() } }
            .task { UIDevice.current.isBatteryMonitoringEnabled = true; saverCheck(); Place.shared.start() }
    }
    private func saverCheck() {
        let d = UIDevice.current, b = d.batteryLevel, charging = d.batteryState == .charging || d.batteryState == .full
        FilmRenderer.saver = ProcessInfo.processInfo.isLowPowerModeEnabled || (b >= 0 && b < 0.2 && !charging)
    }
    /// (7 Dec, quality of life) hold the gallery button: the last shot, big, without opening the gallery
    private func peekImage(_ s: Shot) -> UIImage? {
        if s.isPhoto, let im = ShotPage.screenSized(s.url) { return im }     // (8 Dec, bug check) not full size: same kind of memory spike as the import crash
        return s.thumb
    }
    private var shotsButton: some View {
        Button {
            // (5 Dec) while filming this is the pause button: Shots cannot open then (the clip went on behind the card)
            guard !recording else { pauseTap(); return }
            showShots = true
        } label: {
            Group {
                if recording {
                    Image(systemName: paused ? "play" : "pause").font(R8.iconFont).foregroundStyle(paused ? R8.accent : R8.text)
                        .contentTransition(.symbolEffect(.replace))
                }
                else if let first = shots.list.first, let t = first.thumb {
                    // (6 Dec, Pulkit: "preview thumbnail looks bigger") the picture sits inside the glass ring, 36 in 44,
                    // as the chosen pill's lens sits in its strip, so it reads the same size as the flip button
                    Image(uiImage: t).resizable().scaledToFill().frame(width: 36, height: 36).clipShape(Circle())
                        .id(first.id)                                                    // a new shot pops in
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                else { Circle().strokeBorder(R8.text, lineWidth: 1.5).frame(width: 20, height: 20) }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.55), value: shots.list.first?.id)
            .frame(width: 44, height: 44).clipShape(Circle()).containerGlass(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(recording ? (paused ? "Go on filming" : "Pause") : "Gallery")      // (11 Dec, audit) it had no name
        // (6 Dec, Pulkit's screenshot: an empty ring) the newest shot's small picture is asked for here too, not only
        // when Gallery closes, so the button always shows it
        .task(id: shots.list.first?.id) { if let f = shots.list.first, f.thumb == nil { shots.wantThumb(f) } }
        // (8 Dec, Pulkit: "what's the point of having undo once the photo is clicked") the Undo pill is off; long-press the
        // gallery button to delete the last shot
        .contextMenu {
            if let f = shots.list.first, !recording {
                Button("Open gallery", systemImage: "photo.on.rectangle") { showShots = true }
                Button("Delete", systemImage: "trash", role: .destructive) { shots.delete(f); say("Moved to Recently deleted") }
            }
        } preview: {
            if let f = shots.list.first, let im = peekImage(f) {
                Image(uiImage: im).resizable().scaledToFit().frame(maxWidth: 360, maxHeight: 480)
            } else { Color.black.frame(width: 1, height: 1) }
        }
        .accessibilityLabel(recording ? (paused ? "Go on recording" : "Pause recording") : "Open clips and photos")
    }
    private func doubleTapped() {
        if developing && !showMore { devZoomOpen(at: 2.5); return }      // (13 Dec) developing: a double tap looks closer
        if !developing && !showMore && !switching { flipCam() }
    }
    /// (13 Dec) the first pinch on a photo being developed: the film's picture is taken once, then the pinch carries on in it
    private func devPinch(_ s: CGFloat, _ end: Bool) {
        if dzImg != nil { dzScale = min(8, max(1, dzBase * s)); if end { dzBase = dzScale; if dzScale < 1.05 { devZoomClose() } }; return }
        if s > 1.05 { devZoomOpen(at: min(8, s)) }
    }
    private func devZoomOpen(at s: CGFloat) {
        guard !dzBusy, dzImg == nil, let r = cam.renderer else { return }
        dzBusy = true
        Task { @MainActor in
            let im = await r.grab()
            dzBusy = false
            guard developing, let im else { return }
            dzScale = s; dzBase = s; dzSeenBig = false
            withAnimation(.easeOut(duration: 0.2)) { dzImg = im }
        }
    }
    private func devZoomClose() {
        withAnimation(.easeOut(duration: 0.2)) { dzImg = nil }
        dzScale = 1; dzBase = 1; dzSeenBig = false
    }
    private func devZoomView(_ z: UIImage, w: CGFloat, h: CGFloat) -> some View {
        // (13 Dec, "can be much better") the Photos-style zoom: grows around your fingers, glides, bounces; double tap in and out
        ZStack(alignment: .topTrailing) {
            Color.black
            ZoomableImage(image: z, startZoom: dzBase, onZoom: { zz in
                dzScale = zz
                if zz > 1.05 { dzSeenBig = true } else if dzSeenBig && zz < 1.01 { devZoomClose() }   // zoomed all the way out: back to the film
            })
            Text(String(format: "%.1f×", dzScale)).font(R8.small).foregroundStyle(R8.text)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .padding(12).allowsHitTesting(false)
        }
        .frame(width: w, height: h).clipped()
        .transition(.opacity)
    }
    private func flipCam() {
        turnPicture(wait: 0.45) { cam.flip() }; tick()                           // (5 Dec) also while filming: the clip carries on with the other camera
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { flipTurns += 1 }
    }
    private var flipButton: some View {
        Button {
            flipCam()
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath").font(R8.iconFont).foregroundStyle(R8.text)
                .rotationEffect(.degrees(flipTurns * 180) + turnAngle)
                .frame(width: 44, height: 44).containerGlass(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Turn to the other camera")
    }

    private var bottomRow: some View {
        HStack(spacing: 30) {             // was 40 with an 80 wide shutter: the side buttons stay where they were
            shotsButton
            shutter
            flipButton
        }
        .frame(height: 80)
        .padding(.top, 12)               // (14 Dec) more room between the film pill and the shutter (was about 22)
        .frame(maxWidth: .infinity)
    }

    /// The Figma: a 76 dark ring, the 60 orange button with a soft shadow; while recording it becomes a small square.
    private var shutter: some View {
        Button(action: shutterTap) {
            ZStack {
                // the orange button sits on its glass ring (the glass is behind it, never over it)
                // (10 Dec) an orb of drifting light in the film's colours was tried here (ShutterOrb, ShutterFX.swift) and put
                // away (Pulkit: "it just doesn't feel right... let's revert to our old shutter. maybe we'll pick this later")
                RoundedRectangle(cornerRadius: recording ? 8 : 33, style: .continuous)
                    .fill(burstFlash ? Color.white : R8.accent)                 // a burst flash: the button goes white for a moment
                    .frame(width: recording ? 30 : 66, height: recording ? 30 : 66)
                    .shadow(color: .black.opacity(0.53), radius: 2.6, x: 4, y: 4)
                    .scaleEffect(shutterDip ? 0.84 : 1)
                    .opacity(recording && stepPrint > 0 ? 0 : 1)                // step print draws its own turning square
                    .animation(.spring(response: 0.32, dampingFraction: 0.62), value: recording)
                    .animation(.spring(response: 0.22, dampingFraction: 0.5), value: shutterDip)
                    .scaleEffect(breathe && !paused ? 0.94 : 1)                 // video: the square breathes; (5 Dec, Pulkit) still while paused, as is the ring round it
                    .frame(width: 80, height: 80)
                    .overlay {
                        ShutterFX(recording: recording && !paused, step: stepPrint > 0, bursting: bursting, burstCount: burstCount,
                                  burstSpin: burstSpin, done: burstDone, blink: fxBlink, pulse: fxPulse)
                    }
                    .containerGlass(Circle())
            }
            // (14 Dec, Pulkit: all three suggestions) the touch reaches 10 past the ring all round, so a thumb a little off
            // still shoots; the button looks the same
            .frame(width: 100, height: 100)
            .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(recording ? "Stop" : photoMode ? "Take photo" : "Record")          // (11 Dec, audit) this shutter had no name
        .tipAnchor("burst")
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            if photoMode && !bursting { burstFired = true; startBurst() }
        })
        .onChange(of: cam.torch) { _, lit in
            // the light went out by another road (the camera was flipped, say) while the button still said On
            if !lit && flashMode == 2 && !bursting { flashMode = 0 }
        }
        .onChange(of: recording) { _, on in
            paused = false; pausedTotal = 0; pauseBegan = nil       // every clip starts and ends unpaused
            if on { showTray = false }                  // (5 Dec, audit) the tray could change the film in the middle of a clip
            if !on && autoLit { autoLit = false; cam.setTorch(false) }
            if !on { cam.renderer?.turnGate() }          // (audit F) the film frame turns between clips, never as one starts       // the clip is over: Auto's light goes off
            UIApplication.shared.isIdleTimerDisabled = on        // (4 Dec) the phone must not dim and lock itself in the middle of a clip
            if on && stepPrint == 0 { withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { breathe = true } }
            else { withAnimation(.easeOut(duration: 0.2)) { breathe = false } }
        }
        .accessibilityLabel(photoMode ? "Take a photo. Hold for a night burst" : recording ? "Stop recording" : "Start recording")
    }

    private var soundOn: Bool { (UserDefaults.standard.object(forKey: "recordSound") as? Bool) ?? true }
    private var recBadge: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let s = max(0, Int((pauseBegan ?? ctx.date).timeIntervalSince(recStart) - pausedTotal))     // the clip's own length: paused time is not in it
            HStack(spacing: 6) {
                if paused { Image(systemName: "pause.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(.white) } else {
                Circle().fill(.white).frame(width: 6, height: 6)
                    .phaseAnimator([1.0, 0.25]) { dot, a in dot.opacity(a) } animation: { _ in .easeInOut(duration: 0.6) } }
                Text(String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                    .contentTransition(.numericText())
                if !paused && soundOn { MicMeter() }   // (7 Dec) the mic is hearing
            }
            .padding(.horizontal, 10).padding(.vertical, 5).background(paused ? Color(white: 0.3) : Color.red, in: Capsule())
        }
        .allowsHitTesting(false)
    }

    /// (4 Dec, Pulkit's idea) Night burst: a run of photos with the light pulsing on each, made into a loop.
    private func startBurst() {
        burstCount = 0; burstSpin = false
        withAnimation(.easeOut(duration: 0.2)) { bursting = true }
        Haptics.shutter()
        let name = film.name, hadTorch = cam.torch
        var got: [UIImage] = []
        func step(_ i: Int) {
            guard i < Burst.frames else {
                cam.setTorch(hadTorch)
                guard got.count >= 3 else { bursting = false; burstFired = false; say("Could not take the burst."); return }
                say("Making your loop")
                burstSpin = true
                Burst.make(got) { url in
                    withAnimation(.easeOut(duration: 0.25)) { bursting = false }
                    burstFired = false
                    if url != nil {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { burstDone = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { withAnimation(.easeOut(duration: 0.25)) { burstDone = false } }
                    }
                    if let url { shots.addClip(url, film: name, fps: 8); say("Saved the burst to Gallery") } else { say("Could not keep the burst.") }
                }
                return
            }
            cam.setTorch(true)
            withAnimation(.easeOut(duration: 0.04)) { flash = true }            // the screen flashes too (it is the light for selfies)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                cam.renderer?.takePhoto { img in
                    DispatchQueue.main.async {
                        if let img { got.append(img) }
                        burstCount = i + 1; fxPulse += 1; burstFlash = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { burstFlash = false }
                        cam.setTorch(false)
                        withAnimation(.easeIn(duration: 0.08)) { flash = false }
                        tick()
                        DispatchQueue.main.asyncAfter(deadline: .now() + Burst.gap - 0.10) { step(i + 1) }
                    }
                }
            }
        }
        step(0)
    }

    private func shutterTap() { shutterTap(timed: false) }
    /// (7 Dec, quality of life) with the self-timer on, the shot (or the clip's start) waits, counting down on the picture;
    /// a second press while it counts calls it off
    private func shutterTap(timed: Bool) {
        if countdown != nil { countToken += 1; withAnimation(.easeOut(duration: 0.2)) { countdown = nil }; say("Timer stopped"); return }
        if !timed && timerSecs > 0 && !recording && !bursting && !burstFired && !switching {
            countToken += 1
            let t = countToken
            func step(_ n: Int) {
                guard t == countToken else { return }
                if n == 0 { withAnimation(.easeOut(duration: 0.15)) { countdown = nil }; shutterTap(timed: true); return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { countdown = n }
                Haptics.tick()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { step(n - 1) }
            }
            step(timerSecs)
            return
        }
        // (8 Dec, Pulkit: "a simulation of people running into bugs") stress test: one press, and the app works itself hard
        // until the switch is turned off or the shutter is pressed again
        if stressTest && !timed && !developing { if stressRunning { stressRunning = false; say("Stress test stopping") } else { runStress() }; return }
        // (8 Dec, Pulkit: "a simulation for testing the realism of our camera presets") one press: every camera, the same view
        if realismCheck && !timed && !developing && !recording && !devRunning && !stressRunning { runRealism(); return }
        // (10 Dec, Pulkit: "yes" to a hidden test chart) one press: a drawn chart takes the camera's place, as a photo brought
        // in to be developed does. Pick the camera and film, tick to save, and the saved picture is what gets measured.
        if testChart && !timed && !developing && !recording && !devRunning && !stressRunning {
            testChart = false
            guard let r = cam.beginDevelop(TestChart.image()) else { say("Test chart: could not open"); return }
            FilmRenderer.chartClean = true
            developRatio = r; developSaved = false
            withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { developing = true }
            say("Test chart: pick camera and film, then tick to save")
            return
        }
        // (8 Dec) developer session: one press, and the app shoots its own sequence
        if devSession && !stressRunning && !recording && !bursting && !switching && !developing { runDevSession(); return }
        if !shootHintSeen { withAnimation(.easeOut(duration: 0.3)) { shootHintSeen = true } }
        if burstFired { burstFired = false; return }          // the finger lifting after a burst is not a photo
        if bursting { return }
        if stylesOn && easyStyle == "burst" && !switching { startBurst(); return }     // (6 Dec) Burst in Easy: one press
        if switching { return }                               // (5 Dec, audit) mid camera change: the shot would be taken with the camera half set up
        if photoMode {
            HitchWatch.shared.tag = "shutter: photo"
            let tp = CACurrentMediaTime()
            defer { HitchWatch.step("press", (CACurrentMediaTime() - tp) * 1000) }
            // (13 Dec, his upright photos saved on their side) the turn was only written when it changed: after the app was
            // reopened, held upright, nothing changed, and the "sideways" from his last session stayed. Written at every shot now.
            UserDefaults.standard.set(phoneTurn.value, forKey: "shootTurn")
            Haptics.shutter()
            fxBlink += 1; fxPulse += 1
            shutterDip = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { shutterDip = false }
            withAnimation(.easeOut(duration: 0.05)) { flash = true }
            withAnimation(.easeIn(duration: 0.25).delay(0.05)) { flash = false }
            let name = film.name
            // Auto, and it is dark: the light comes on, the camera gets a moment to settle to it, the photo is taken, the light goes off
            let lit = flashMode == 1 && !cam.torch && cam.isDark
            if lit { cam.setTorch(true) }
            // (8 Dec, QoL) the front camera has no light: in the dark the whole screen turns white for the shot
            let sflash = qolOn && screenFlash && cam.front && cam.isDark
            let wasBright = UIScreen.main.brightness
            if sflash { screenFlashOn = true; UIScreen.main.brightness = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + (lit || sflash ? 0.35 : 0)) {
                // (13 Dec, Pulkit: "yes") a full-detail still where the camera can (CameraModel.takeFullPhoto); else the live picture
                let got: (UIImage?, UIImage?) -> Void = { img, orig in
                    DispatchQueue.main.async {
                        if lit { cam.setTorch(false) }
                        if sflash { screenFlashOn = false; UIScreen.main.brightness = wasBright }
                        guard let img else { say("Could not take the photo."); return }
                        let t0 = CACurrentMediaTime()
                        shots.addPhoto(img, film: name, original: orig)
                        HitchWatch.step("saving", (CACurrentMediaTime() - t0) * 1000)
                        // (12 Dec) development: the film shot and the camera's own picture side by side, with the settings
                        // (13 Dec, his sideways pairs: held sideways, the saved photo is turned but the pair was not) turned as the shot is
                        let turn = UserDefaults.standard.integer(forKey: "shootTurn")
                        // (14 Dec, the photo lag) the side-by-side pair is drawn off the screen's thread; only its words are read here
                        if DevPair.on, let orig {
                            let info = DevPair.info(film: film, cam: cam, renderer: cam.renderer)
                            DispatchQueue.global(qos: .utility).async {
                                if let pair = DevPair.compose(film: Shots.upright(img, turn: turn), original: Shots.upright(orig, turn: turn), info: info) {
                                    Recorder.saveToPhotos(image: pair) { _ in }
                                }
                            }
                        }
                    }
                }
                let t1 = CACurrentMediaTime()
                defer { HitchWatch.step("asking camera", (CACurrentMediaTime() - t1) * 1000) }
                if !cam.takeFullPhoto(got) {
                    cam.renderer?.takePhoto { img in got(img, img == nil ? nil : cam.original()) }   // (7 Dec) the untouched picture, for "Change look" later
                }
            }
            return
        }
        if recording {
            HitchWatch.shared.tag = "shutter: record stop"
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { recording = false }
            Haptics.recStop()
            let name = film.name, f = fps, loop = stylesOn && easyStyle == "loop"
            loopToken += 1
            cam.stopRecording { url in DispatchQueue.main.async {
                guard let url else { say(cam.clipWasTooShort ? "Too short to keep" : "Could not keep the clip."); return }
                guard loop else { shots.addClip(url, film: name, fps: f); return }
                say("Making the loop")                       // (6 Dec) Loop: forward, then back, twice
                Boomerang.make(from: url) { out in DispatchQueue.main.async {
                    shots.addClip(out ?? url, film: name, fps: f)
                    say(out == nil ? "Kept the clip. The loop could not be made." : "Loop saved to Gallery")
                } }
            } }
        } else {
            // (12 Dec) the hidden warm-up clip is still finishing: start a moment later instead of clashing with it
            if cam.warming { DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if !recording { shutterTap(timed: true) } }; return }
            // (5 Dec, audit 2) no room, no clip: say so before starting, not after losing it
            if Recorder.freeMB() < 200 { say("Not enough space to record. Free some storage."); Haptics.reset(); Recorder.checkRoom(); return }
            // (13 Dec night) the press watch starts first, so every step below is timed
            HitchWatch.shared.tag = "shutter: record start"
            var st = CACurrentMediaTime()
            func lap(_ n: String) { let t = CACurrentMediaTime(); HitchWatch.step(n, (t - st) * 1000); st = t }
            lowWarning(); lap("warnings")
            look.compare = false
            if flashMode == 1 && !cam.torch && cam.isDark { cam.setTorch(true); autoLit = true }     // Auto: lit for this clip
            lap("torch")
            // (4 Dec) the button answers at once; the movie file is set up off to the side, so the screen never freezes
            recStart = Date()
            if HitchWatch.on { print(String(format: "REC %.3f main: press", CACurrentMediaTime())) }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { recording = true }
            lap("screen change")
            if HitchWatch.on { print(String(format: "REC %.3f main: screen told recording", CACurrentMediaTime())) }
            if stylesOn && easyStyle == "loop" {                  // a loop is two seconds: it stops by itself
                loopToken += 1
                let t = loopToken
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { if recording && loopToken == t { shutterTap() } }
            }
            Haptics.recStart()
            if HitchWatch.on { print(String(format: "REC %.3f main: haptic done", CACurrentMediaTime())) }
            // (8 Dec, a 16mm clip saved on its side) the turn was only written when it changed outside a recording, so a turn
            // seen during the last clip, or none seen since, left an old "sideways"; it is now written as the clip starts
            UserDefaults.standard.set(phoneTurn.value, forKey: "shootTurn")
            lap("haptic")
            cam.startRecording(fps: fps) { ok in
                HitchWatch.ready()
                if HitchWatch.on { print(String(format: "REC %.3f main: recorder ready", CACurrentMediaTime())) }
                if ok { recStart = Date(); cam.renderer?.flashLeak() }
                else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { recording = false }
                    say("Could not start recording.")
                }
            }
            lap("recorder asked")
        }
    }

    static let autoRecTest = false      // (12 Dec) the self-running first-recording test: on only to check
    private func runAutoRecTest() {
        guard !recording, !testing else { return }
        say("Test: recording by itself…")
        HitchWatch.shared.tag = "shutter: record start"          // the shutter summary measures the 2 s after it
        let t0 = CACurrentMediaTime()
        cam.startRecording(fps: fps) { ok in
            let ready = CACurrentMediaTime() - t0
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                cam.stopRecording { url in
                    if let url { try? FileManager.default.removeItem(at: url) }
                    DispatchQueue.main.async {
                        let line = String(format: "Test: recorder ready in %.1f s, picture stopped up to %.1f s%@", ready, HitchWatch.worstPicture / 1000, ok ? "" : " (failed)")
                        print("AUTOTEST " + line); say(line)
                    }
                }
            }
        }
    }

    // MARK: - tips that point at things (4 Dec)
    private func tipSeen(_ id: String) -> Bool { tipsSeen.split(separator: ",").contains(Substring(id)) }
    /// the tip has been read, or the thing has been used, so it need never be shown
    private func markTip(_ id: String) {
        if !tipSeen(id) { tipsSeen += (tipsSeen.isEmpty ? "" : ",") + id }
        if tipNow == id {
            withAnimation(.easeOut(duration: 0.25)) { tipNow = nil }
            queueTip(after: 12)                      // the next one waits a while: never two in a row
        }
    }
    private var tipsAllowed: Bool {
        launched && !recording && !showMore && !developing && !showFilms && !showShots && !showStepIntro && !bursting && !showTray && !showCameras
    }
    private func queueTip(after s: Double) {
        tipGen += 1
        let gen = tipGen
        DispatchQueue.main.asyncAfter(deadline: .now() + s) {
            guard gen == tipGen, tipNow == nil else { return }
            var next: String? = nil
            if Self.looksOn && photoMode && !tipSeen("burst") { next = "burst" }      // (8 Dec) its anchor sits on the looks page
            else { next = Tip.general.first(where: { !tipSeen($0) && ($0 != "films" || Self.vibeRow) }) }   // (8 Dec) no plus beside the films now: its tip would wait forever
            guard let id = next else { return }      // every tip has been seen
            guard tipsAllowed else { queueTip(after: 6); return }
            withAnimation(.easeOut(duration: 0.3)) { tipNow = id }
        }
    }
    private func tipLayer(_ anchors: [String: Anchor<CGRect>]) -> some View {
        GeometryReader { geo in
            // (6 Dec, Pulkit) the welcome first: three tips on the real screen, one after another
            if !welcomeDone, Self.lookRing, easy, launched, !recording, !showMore, !developing, !showTweak,
               welcomeStep < Tip.welcome.count, let a = anchors[Tip.welcome[welcomeStep]], let t = Tip.all[Tip.welcome[welcomeStep]] {
                TipLayer(tip: t, rect: geo[a], size: geo.size, button: welcomeStep == Tip.welcome.count - 1 ? "Start shooting" : "Next",
                         dots: (welcomeStep, Tip.welcome.count)) {
                    tick()
                    withAnimation(.easeOut(duration: 0.25)) {
                        if welcomeStep + 1 < Tip.welcome.count { welcomeStep += 1 } else { welcomeDone = true; queueTip(after: 20) }
                    }
                }
                .id(welcomeStep)
                .transition(.opacity)
            } else if let id = tipNow, tipsAllowed, welcomeDone || !easy, let a = anchors[id], let t = Tip.all[id] {
                TipLayer(tip: t, rect: geo[a], size: geo.size) { markTip(id); tick() }
                    .transition(.opacity)
            }
        }
    }
    /// using a thing counts as knowing it
    private var tipWatch: some View {
        Color.clear
            .onChange(of: showFilms) { _, on in if on { markTip("films") } }
            // (audit 7) the camera, the film drawing and the microphone rest while Shots is open (battery, heat)
            .onChange(of: showShots) { _, on in
                guard !recording else { return }
                if on { if flashMode == 2 { flashMode = 0; cam.setTorch(false) }; cam.stop() }
                else { cam.start(); if let first = shots.list.first { shots.wantThumb(first) } }
            }
            .onChange(of: showTray) { _, on in if on { markTip("films") } }
            // (12 Dec, lag measure: the chip went from ~47% to 95-166% busy the moment All settings opened, and the phone hit
            // "hot, slowed") the camera and the film drawing rest while All settings covers them, as they do for the Gallery
            .onChange(of: showAppSettings) { _, on in
                guard !recording else { return }
                if on { if flashMode == 2 { flashMode = 0; cam.setTorch(false) }; cam.stop() } else { cam.start() }
            }
            .onChange(of: showMore) { _, on in if on { markTip("settings") } }
            .onChange(of: filmIndex) { _, _ in markTip("strip") }
            .onChange(of: camID) { _, _ in markTip("camera") }
            .onChange(of: bursting) { _, on in if on { markTip("burst") } }
            .onAppear {
                if tipStep >= 3 && tipsSeen.isEmpty { tipsSeen = "strip,light,hold" }    // the three old tips were read
                queueTip(after: 2.5)
            }
    }

    private func stopIfRecording() {
        guard recording else { return }
        recording = false
        let name = film.name, f = fps
        // (5 Dec, audit 1) ask iOS for a moment to finish the movie file: without it, leaving the app mid-clip could break the clip
        var bg = UIBackgroundTaskIdentifier.invalid
        let end = { if bg != .invalid { UIApplication.shared.endBackgroundTask(bg); bg = .invalid } }
        bg = UIApplication.shared.beginBackgroundTask(withName: "Finish clip") { end() }
        cam.stopRecording { url in DispatchQueue.main.async { if let url { shots.addClip(url, film: name, fps: f) }; end() } }
    }

    private var deniedCard: some View {
        VStack(spacing: 6) {
            Text("Reel 8 needs the camera").font(.headline)
            Text("Turn on Camera for Reel 8 in Settings.").font(.subheadline).foregroundStyle(.secondary)
            // (8 Dec, QoL) straight to Reel 8's page in Settings, as Apple asks apps to do
            Button {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            } label: {
                Text("Open Settings").font(R8.body).kerning(R8.bodyKern).foregroundStyle(R8.accent)
                    .padding(.horizontal, 18).frame(height: R8.round).containerGlass(Capsule())
            }
            .buttonStyle(GlassPress()).padding(.top, 10)
        }
        .padding(28).background { R8GlassBase(shape: RoundedRectangle(cornerRadius: 24, style: .continuous)) }
    }

    /// 0 video, 1 step print, 2 photo
    private var shootMode: Int { photoMode ? 2 : stepPrint > 0 ? 1 : 0 }
    private func shootButton(_ m: Int) -> some View {
        let on = shootMode == m
        return Button {
            guard !recording, !bursting else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                photoMode = m == 2
                stepPrint = m == 1 ? max(1, stepStrength) : 0
            }
            cam.renderer?.step = stepPrint
            tick()
            withAnimation(.easeOut(duration: 0.2)) { modeNote = m }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { if modeNote == m { withAnimation(.easeOut(duration: 0.4)) { modeNote = nil } } }
            markTip("switch")
            if m == 2 && !tipSeen("burst") { queueTip(after: 0.8) }      // first time in photo: show the night burst
            if m == 1 && !stepIntroSeen { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showStepIntro = true } }
        } label: {
            Image(systemName: m == 0 ? "video" : m == 1 ? "square.on.square.dashed" : "camera").font(R8.iconSmall)
                .foregroundStyle(on ? R8.accent : R8.text)
                .frame(width: 44, height: 36)
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(m == 0 ? "Video" : m == 1 ? "Step print" : "Photo")
    }


    private func tick() { Haptics.tick() }

    // MARK: - cameras (5 Dec)
    /// The camera in use puts away what it had (its look, films, film speed and picture size) and the new one brings its own.
    private func setCamera(_ c: ReelCamera, keepLook: Bool = false) {
        guard c.id != camID, !recording else { return }
        // (8 Dec, Pulkit picked A) changing camera inside a look keeps the look: its film and its colour and feel come
        // along; the new camera brings only its own body (steadiness, flicker, dust, corners, frame, lens)
        let lookKept = keepLook ? lookRecipeNow : nil, filmKept = film.id
        var mine = look; mine.compare = false
        let oldCam = camID
        CameraStore.keep(camID, .init(look: mine, films: favs, film: film.id, fps: fps, sharp: sharpPicture))
        let k = CameraStore.load(c, base: mine, films: favs, film: film.id)
        camID = c.id
        if Self.filmCams.contains(c.id) { UserDefaults.standard.set(c.id, forKey: "filmCamLast") }   // (10 Dec) the one Film opens on next time
        favs = k.films; sharpPicture = k.sharp
        if let i = Films.index(of: k.film) { filmIndex = i }
        look = k.look
        if let r = lookKept {
            let body: Set<String> = ["wo", "fl", "du", "co", "lb", "lf", "ls", "lp"]
            var l = RecipeCode.apply(r.vals, to: k.look)
            for f in RecipeCode.floats where body.contains(f.key) { l[keyPath: f.path] = k.look[keyPath: f.path] }
            l.lab.border = k.look.lab.border
            look = l
            if let i = Films.index(of: filmKept) { filmIndex = i }
        }
        fps = k.fps; cam.setFPS(k.fps)
        // (8 Dec, QoL) each camera keeps its own zoom: put this one's away, bring the new one's back (1× the first time)
        UserDefaults.standard.set(Double(zoom), forKey: "zoomFor." + oldCam)
        let back = UserDefaults.standard.double(forKey: "zoomFor." + c.id)
        let z = min(zoomMax, max(zoomMin, back > 0 ? CGFloat(back) : 1))
        if z != zoom { zoomGoal = nil; withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { zoom = z }; cam.setZoom(z) }
        UserDefaults.standard.set("", forKey: "recipeNow")
        // (7 Dec) the instant camera takes 4:3; the shape in use before comes back when another camera is picked
        if c.id == "instant" {
            if shape != "4:3" { UserDefaults.standard.set(shape, forKey: "shapeBeforeInstant"); shape = "4:3" }
        } else if let back = UserDefaults.standard.string(forKey: "shapeBeforeInstant") {
            UserDefaults.standard.removeObject(forKey: "shapeBeforeInstant")
            if Self.shapes.contains(where: { $0.0 == back }) { shape = back }
        }
    }
    /// (5 Dec) tap the picture to focus and set the exposure there, as every camera does
    private func focusTap(_ p: CGPoint) {
        guard !developing, !showMore, !switching else { return }
        // (10 Dec, Pulkit: "pressing setting doesn't register and it triggers tap to focus") a tap that lands on the folded
        // camera-settings button but reaches the picture opens the buttons; it never focuses under them
        let onSide = Self.oneMode ? p.x < 0.2 : p.x > 0.8
        if !sideOpen, !recording, onSide, p.y > 0.88 { sideWake(); return }
        // (8 Dec, QoL) tap the square while it shows: focus and brightness lock there, "Locked" stays until the next tap
        if let f = focusAt, !focusLocked, hypot(f.x - p.x, (f.y - p.y) * 1.3) < 0.09 {
            cam.lockFocus(at: f); Haptics.notch()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { focusLocked = true }
            say("Focus and brightness locked. Tap anywhere to let go.")
            return
        }
        if focusLocked { withAnimation(.easeOut(duration: 0.2)) { focusLocked = false } }
        cam.focus(at: p)
        tick()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { focusAt = p }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {      // (8 Dec) a little longer, to give time to tap it again
            if focusAt == p && !focusLocked { withAnimation(.easeOut(duration: 0.3)) { focusAt = nil } }
        }
    }
    /// the picture follows the finger sideways; let go short of a swipe and it springs back
    private func camDragged(_ dx: CGFloat, _ ended: Bool) {
        guard canSwitchCamera, !Self.oneMode else { return }      // (6 Dec) one mode: a swipe changes the look, the picture stays put
        // (6 Dec) Easy / Pro: the picture follows the finger; toward the mode already on, it only gives a little
        let toward = Self.lookRing && !Self.oneMode && ((proMode && dx < 0) || (!proMode && dx > 0))
        if ended { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { slide.x = 0 } } else { slide.x = toward ? dx * 0.18 : dx }
    }
    /// The card is already over the picture (or is put there now): the camera changes underneath, out of sight, and
    /// when its picture is ready the card clears. No black frame, and the pause of setting the camera up is hidden.
    private func switchTo(_ c: ReelCamera, landed: Bool = false) {   // a camera picked by hand: a look in use stays on
        guard landed || (c.id != camID && !recording) else { return }
        switching = true
        var t = Transaction(); t.disablesAnimations = true
        if landed { withTransaction(t) { coverCam = c; coverShown = true; slide.x = 0 } }
        else { coverCam = c; withAnimation(.easeOut(duration: 0.18)) { coverShown = true } }
        DispatchQueue.main.asyncAfter(deadline: .now() + (landed ? 0.02 : 0.18)) {
            setCamera(c, keepLook: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                withAnimation(.easeOut(duration: 0.35)) { coverShown = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { coverCam = nil; switching = false }
            }
        }
    }
    /// Puts a saved recipe on the camera: its film and every slider. Exposure and contrast stay where they are.
    @discardableResult private func useRecipe(_ r: Recipe) -> Bool {
        guard !recording else { say("Stop recording to use a recipe."); return false }
        // (audit G) a recipe made on another camera brings that camera with it: its picture size and film speed come too
        if let c = r.cam, c != camID, let its = Cameras.usable.first(where: { $0.id == c }) { setCamera(its) }
        if let i = Films.index(of: r.film), i != filmIndex { withAnimation(.snappy) { filmIndex = i } }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { look = RecipeCode.apply(r.vals, to: look) }
        UserDefaults.standard.set(r.id.uuidString, forKey: "recipeNow")
        return true
    }
    private func say(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { if toast == s { toast = nil } } }
    }
}

/// The lens on the selected button only.
private struct LensIf: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.selectedLens() } else { content }
    }
}

/// Pressing a volume button or Camera Control takes the shot, as in Apple's Camera (iOS 18).
private struct CaptureButton: ViewModifier {
    let action: () -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onCameraCaptureEvent { e in if e.phase == .ended { action() } }
        } else { content }
    }
}

/// (4 Dec) The small message, the same on every screen: a dark pill with a little mark.
struct ToastPill: View {
    let toast: String
    var body: some View {
        HStack(spacing: 8) {
            if toast.hasPrefix("Saved") || toast.hasPrefix("Already") || toast.hasPrefix("Added") { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(R8.accent) }
            else if toast.contains("My films") { Image(systemName: "star.fill").font(.caption).foregroundStyle(R8.accent) }
            else if toast.hasPrefix("Stop") || toast.hasPrefix("Could not") || toast.hasPrefix("Allow") {
                Circle().fill(Color(red: 1, green: 0.42, blue: 0.38)).frame(width: 8, height: 8)
            }
            Text(toast).font(.subheadline.weight(.medium)).foregroundStyle(R8.text)
        }
        .padding(.horizontal, 16).frame(height: 40)
        .barGlass(Capsule())                 // the same floating glass as the islands and the Films button
    }
}

/// (4 Dec) One set of sizes for the whole app, so every screen lines up with the camera picture.
extension R8 {
    static let side: CGFloat = 12            // the camera picture's own side margin; titles, walls and buttons use it too
    static let cornerBig: CGFloat = 24       // the camera picture, an open shot, panels
    static let cornerCard: CGFloat = 14      // cards in My films and Shots
    static let round: CGFloat = 44           // every round button, and the height of every pill you can press
    /// (5 Dec) the icon in every round button: one type size and one weight, so every line is the same thickness. Only
    /// plain line icons are used (no circled, no filled ones), which keeps their sizes close without stretching any.
    static let iconFont = Font.system(size: 17, weight: .semibold)
    // (5 Dec, Pulkit: "use apple's iconography?" yes) Apple's symbols everywhere, in three sizes only and never thin.
    // (5 Dec, Pulkit: "the icons on the main screen don't look consistently thick") a symbol's line gets thinner as the
    // symbol gets smaller, and the tabs were a step lighter than the buttons, so the main screen showed three line
    // thicknesses at once. Now every icon is drawn to the same line: 17 semibold on a button or a tab, and the smaller
    // sizes a step bolder (15 and 13 bold) so their lines come out as thick as the big ones.
    static let iconTab = Font.system(size: 17, weight: .semibold)
    static let iconRow = Font.system(size: 15, weight: .bold)
    static let iconSmall = Font.system(size: 13, weight: .bold)
}


/// A reel's hub: a small disc with the spindle hole and three key slots round it.
struct ReelHub: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY), r = min(rect.width, rect.height) / 2
        p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        let hole = r * 0.34
        p.addEllipse(in: CGRect(x: c.x - hole, y: c.y - hole, width: 2 * hole, height: 2 * hole))
        for i in 0..<3 {                                   // the key slots, joined to nothing so they read as notches
            let a = Double(i) * 2 * .pi / 3 - .pi / 2
            let m = CGPoint(x: c.x + r * 0.62 * cos(a), y: c.y + r * 0.62 * sin(a))
            let w = r * 0.18, h = r * 0.34
            p.addRoundedRect(in: CGRect(x: m.x - w / 2, y: m.y - h / 2, width: w, height: h), cornerSize: CGSize(width: w / 2, height: w / 2),
                             transform: CGAffineTransform(translationX: m.x, y: m.y).rotated(by: a + .pi / 2).translatedBy(x: -m.x, y: -m.y))
        }
        return p
    }
}


/// (6 Dec) The card that slides in between Easy and Pro, as the camera cards did.
private struct ModeCard: View {
    let pro: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous).fill(Color(white: 0.07))
            .overlay {
                VStack(spacing: 10) {
                    Image(systemName: pro ? "slider.horizontal.3" : "camera.aperture").font(.system(size: 28, weight: .semibold))
                    Text(pro ? "Pro" : "Easy").font(.title3.weight(.semibold))
                    Text(pro ? "Films, cameras and every setting" : "Pick a look and shoot")
                        .font(.footnote).foregroundStyle(R8.text.opacity(0.6))
                }
                .foregroundStyle(R8.text)
            }
            .accessibilityHidden(true)
    }
}


/// (6 Dec) lets exactly one of several callers through, from any thread
final class Once: @unchecked Sendable {
    private let lock = NSLock(); private var done = false
    func take() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
}


/// (7 Dec, Pulkit: "it can move like windows") two windows side by side with a gap; the finger slides them, and on letting
/// go the nearer one settles. The drag is kept here, so only these two windows redraw while it moves.
struct WindowPager<A: View, B: View>: View {
    @Binding var page: Int
    @Binding var hinted: Bool
    var gap: CGFloat
    var onTurn: () -> Void
    let first: A
    let second: B
    @State private var dx: CGFloat = 0
    @State private var axis: Int = 0                     // 0 undecided, 1 sideways (ours), 2 up and down (not ours)
    @State private var nudge: CGFloat = 0
    @State private var at: Int?                           // (7 Dec, "the card now snaps") the page as drawn: the stored page
                                                          // changes without its animation, so the card jumped; this one glides

    // (7 Dec, Pulkit: "card swiping can be tighter... i dont want false swipes") our own drag again, not the phone's paging
    // scroll: it waits for a clear sideways move, sticks to the finger, needs a real pull (a third of the card, or a fast
    // flick that has already gone 50 pt) to turn, and snaps with a firm spring. The rows keep their own drags.
    private static var snap: Animation { .spring(response: 0.17, dampingFraction: 1.0) }   // (8 Dec, Pulkit: "9.6 tight") quick, no give
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            HStack(spacing: gap) {
                first.frame(width: w)
                second.frame(width: w)
            }
            .offset(x: -CGFloat(at ?? page) * (w + gap) + dx + nudge)
            .frame(width: w, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 14)
                .onChanged { v in
                    let x = v.translation.width, y = v.translation.height
                    if axis == 0 { axis = abs(x) > abs(y) * 1.6 ? 1 : 2 }
                    guard axis == 1 else { return }
                    let now = at ?? page
                    let away = (now == 0 && x > 0) || (now == 1 && x < 0)   // past the edge: a stiff rubber band
                    dx = away ? x * 0.05 : x
                }
                .onEnded { v in
                    defer { axis = 0 }
                    guard axis == 1 else { dx = 0; return }
                    let x = v.translation.width, fling = v.predictedEndTranslation.width
                    let pull = abs(x) > w * 0.33 || (abs(fling) > w * 0.6 && abs(x) > 50)
                    let goal = x < 0 ? 1 : 0
                    if pull && goal != (at ?? page) { onTurn(); withAnimation(Self.snap) { at = goal; dx = 0 }; page = goal }
                    else { withAnimation(Self.snap) { dx = 0 } }
                })
        }
        .onAppear {
            at = page
            guard !hinted else { return }                       // the first time: the window nudges once, to say there's another
            hinted = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { nudge = page == 1 ? 46 : -46 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { nudge = 0 } }
            }
        }
        .onChange(of: page) { _, v in                           // a turn from the title tap or a row's end glides too
            if at != v { withAnimation(Self.snap) { at = v } }
        }
    }
}

/// (7 Dec, sideways shooting) Which way up the phone is held, from the motion sensor: 0 upright, 90 on its side with the
/// top to the left, -90 with the top to the right. It changes only after a clear turn, and never while lying flat.
final class PhoneTurn: ObservableObject {
    @Published var value = 0
    private let m = CMMotionManager()
    func start() {
        guard m.isDeviceMotionAvailable, !m.isDeviceMotionActive else { return }
        m.deviceMotionUpdateInterval = 1.0 / 10
        m.startDeviceMotionUpdates(to: .main) { [weak self] d, _ in
            // (8 Dec, six of Pulkit's photos saved on their side) the turn was only read with the phone near upright
            // (|z| < 0.8) and needed 0.7 of gravity on one side to change. Tilted to frame a selfie or the view below, it
            // never saw "upright" again and kept an old sideways reading. Now the angle within the screen decides, read
            // whenever the phone is not lying flat, with a wide margin so it does not flick near 45 degrees.
            guard let self, let g = d?.gravity, hypot(g.x, g.y) > 0.3 else { return }
            let a = atan2(-g.x, -g.y) * 180 / .pi                    // 0 upright, +90 turned left, -90 turned right
            var t = self.value
            if abs(a) < 35 { t = 0 } else if a > 60 && a < 135 { t = 90 } else if a < -60 && a > -135 { t = -90 }
            if t != self.value { self.value = t }
        }
    }
    func stop() { m.stopDeviceMotionUpdates() }
}

/// (7 Dec, quality of life) The level: a line that stays level with the world, and a short mark for the phone's own level;
/// they meet and turn orange when the phone is straight. Its own sensor, so only this little view redraws.
struct LevelLine: View {
    let turn: Int
    @StateObject private var r = LevelReader()
    var body: some View {
        let dev = r.angle + Double(turn) * .pi / 180
        let d = atan2(sin(dev), cos(dev))                                  // -pi...pi
        let near = abs(d) < 0.6 * .pi / 180
        ZStack {
            Capsule().fill(near ? R8.accent : Color.white.opacity(0.85)).frame(width: 90, height: 1.5)
                .rotationEffect(.radians(-d))
            HStack(spacing: 96) {
                Capsule().fill(near ? R8.accent : Color.white.opacity(0.5)).frame(width: 18, height: 1.5)
                Capsule().fill(near ? R8.accent : Color.white.opacity(0.5)).frame(width: 18, height: 1.5)
            }
        }
        .rotationEffect(.degrees(Double(turn)))
        .shadow(color: .black.opacity(0.5), radius: 2)
        .opacity(r.flat ? 0 : 1)
        .animation(.easeOut(duration: 0.15), value: near)
        .onAppear { r.start() }
        .onDisappear { r.stop() }
        .allowsHitTesting(false)
    }
}
final class LevelReader: ObservableObject {
    @Published var angle: Double = 0
    @Published var flat = false
    private let m = CMMotionManager()
    func start() {
        guard m.isDeviceMotionAvailable else { return }
        m.deviceMotionUpdateInterval = 1.0 / 30
        m.startDeviceMotionUpdates(to: .main) { [weak self] d, _ in
            guard let self, let g = d?.gravity else { return }
            let f = abs(g.z) > 0.9
            if f != self.flat { self.flat = f }       // (13 Dec night, slowness) it was set 30 times a second, redrawing each time
            let a = atan2(g.x, -g.y)
            if abs(a - self.angle) > 0.002 { self.angle = a }
        }
    }
    func stop() { m.stopDeviceMotionUpdates() }
}

/// (7 Dec, quality of life) thirds lines over the picture
/// (7 Dec, quality of life) four small bars beside the clip's time: how loud the mic hears it
struct MicMeter: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12)) { _ in
            let l = CGFloat(CameraModel.micLevel)
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    let on = l > CGFloat(i) / 4 + 0.05
                    Capsule().fill(.white.opacity(on ? 0.95 : 0.35)).frame(width: 2.5, height: CGFloat(4 + i * 2))
                }
            }
            .frame(height: 12)
        }
        .accessibilityHidden(true)
    }
}
struct ThirdsGrid: View {
    @AppStorage("gridKind") private var kind = 0            // (7 Dec, quality of life) 0 thirds, 1 centre cross, 2 square
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            Path { p in
                if kind == 1 {
                    let c = CGPoint(x: w / 2, y: h / 2), a: CGFloat = 14
                    p.move(to: CGPoint(x: c.x - a, y: c.y)); p.addLine(to: CGPoint(x: c.x + a, y: c.y))
                    p.move(to: CGPoint(x: c.x, y: c.y - a)); p.addLine(to: CGPoint(x: c.x, y: c.y + a))
                } else if kind == 2 {
                    let side = min(w, h)
                    p.addRect(CGRect(x: (w - side) / 2, y: (h - side) / 2, width: side, height: side))
                } else {
                    for k in 1...2 {
                        let x = w * CGFloat(k) / 3, y = h * CGFloat(k) / 3
                        p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: h))
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w, y: y))
                    }
                }
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
    }
}


/// (8 Dec, crash while importing: the camera screen ran out of stack drawing the film row, 38 of its own pieces deep, each
/// carrying the whole screen with its 153 settings) a piece of the screen drawn in its own turn: SwiftUI works out a
/// separate view's insides on their own, not nested inside the screen's, so the stack starts fresh here. Looks the same.
struct StackBreak<Content: View>: View {
    let make: () -> Content
    init(@ViewBuilder _ make: @escaping () -> Content) { self.make = make }
    var body: some View { make() }
}

/// (12 Dec 14:03) the picture in the chosen shape, in the middle of the whole viewfinder room, black around it
struct PictureFit: ViewModifier {
    let size: CGSize, room: CGSize
    func body(content: Content) -> some View {
        content
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .frame(width: room.width, height: room.height)
            .background(Color.black)
    }
}

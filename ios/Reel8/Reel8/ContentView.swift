import SwiftUI
import AVKit

/// Reel 8, laid out as Pulkit's design (3 Dec): film speed and torch on top, the picture, a strip of films,
/// one row for zoom, video or photo and the picture's shape, then shots, the shutter and the camera flip.
/// On the picture: slide up or down on the left for contrast, on the right for light; hold to see it without the film's effects;
/// swipe sideways for the next film; pinch to zoom.
struct ContentView: View {
    @StateObject private var cam = CameraModel()
    @StateObject private var shots = Shots()
    @Environment(\.scenePhase) private var phase

    @State private var filmIndex = min(max(0, UserDefaults.standard.integer(forKey: "film")), Films.all.count - 1)   // kept in range if films are removed
    @State private var look: Look = {
        if let d = UserDefaults.standard.data(forKey: "look2"), var l = try? JSONDecoder().decode(Look.self, from: d) { l.compare = false; return l }
        return Look()
    }()
    // (4 Dec) the "Full" shape was tried and taken out; a phone that was switched to it goes back to 4:3
    @State private var shape: String = {
        let s = UserDefaults.standard.string(forKey: "shape") ?? "4:3"
        return s == "Full" ? "4:3" : s
    }()
    @State private var fps = 18
    @State private var photoMode = false
    @State private var zoom: CGFloat = 1
    @State private var zoomStart: CGFloat?
    @State private var zoomGoal: CGFloat?                 // as the web app: the zoom glides toward this
    @State private var zoomDrag: (x: CGFloat, z: CGFloat, moved: Bool)?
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
    @State private var fpsWord = false            // "fps" beside the speed, for two seconds after a tap
    @State private var filmsWord = true           // the word beside the films icon, for its first five seconds
    // (4 Dec) developing a photo brought in from the library: it sits where the camera's picture was
    @State private var developing = false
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
    @State private var filmFade: Double = 0        // a soft dip as the picture changes to a new film
    @State private var launched = false            // the picture fades up and the controls rise in when the app opens
    @State private var flipTurns: Double = 0       // the flip icon turns round
    // extras (3 Dec)
    @AppStorage("cartridge") private var cartridge = false            // a roll of Super 8: 3600 frames, 3:20 at 18 fps
    @AppStorage("rollUsed") private var rollUsed: Double = 0          // frames shot on this roll
    @AppStorage("photoFrame") private var photoFrame = 0
    @AppStorage("favs") private var favs = ""
    @AppStorage("filmShow") private var filmShow = "all"
    @AppStorage("tipStep") private var tipStep = 0                    // the old tip card: 3 or more means its three tips were read
    @AppStorage("tipsSeen2") private var tipsSeen = ""                 // (4 Dec) the pointing tips already seen, by name
    @State private var tipNow: String? = nil
    @State private var tipGen = 0
    @State private var rollTask: Task<Void, Never>?
    // the new design on trial (3 Dec): off by default, switched on in settings
    @AppStorage("newUI") private var newUIStored = false
    private var newUI: Bool { false }        // (3 Dec) the trial design was turned down: parked, the current design stays
    enum Panel { case none, films, adjust }
    @State private var panel: Panel = .none
    @State private var adjSel = 0
    @State private var showAdv = false
    static let rollFrames: Double = 3600
    @State private var showShots = false
    @State private var showMore = false
    @State private var saveTask: Task<Void, Never>?
    @State private var sheetSize: PresentationDetent = .fraction(0.5)
    @Namespace private var zoomNS
    private var dialShown: Bool { zoomStart != nil || zoomDrag?.moved == true }

    struct Readout: Equatable { let label: String; let value: String }
    private var film: Film { Films.all[min(max(filmIndex, 0), Films.all.count - 1)] }
    private static let orange = R8.accent
    private static let shapes: [(String, CGFloat)] = [("1:1", 1), ("4:3", 4.0 / 3.0), ("16:9", 16.0 / 9.0)]   // height over width, upright
    /// Where a picture of shape r (height over width) sits inside the camera screen, as parts of it, when all of it must show.
    private func fitRect(_ r: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect? {
        guard w > 0, h > 0, abs(r - h / w) > 0.01 else { return nil }
        if r < h / w { let fh = w * r / h; return CGRect(x: 0, y: (1 - fh) / 2, width: 1, height: fh) }
        let fw = (h / r) / w; return CGRect(x: (1 - fw) / 2, y: 0, width: fw, height: 1)
    }
    private func ratio(_ s: String) -> CGFloat { Self.shapes.first { $0.0 == s }?.1 ?? 4.0 / 3.0 }

    var body: some View {
        let _ = ScreenMeter.main += 1
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            // Pulkit's Figma (3 Dec): 8 around and between; top 54, the picture, then the footer (strip 44, row 44, shutter row 76, 8 apart)
            // Spacing (Pulkit, 3 Dec 14:06): 12 at the sides, 0 top and bottom, 12 picture to controls, 16 to the shutter row, 12 inside the picture
            VStack(spacing: 12) {
                viewfinder
                Group {
                    if newUI { newControls }
                    else if showMore {
                        // settings take the place of the buttons; the picture moves up and stays whole (3 Dec, Pulkit's idea)
                        MoreSheet(developing: developing, look: $look, cam: cam, film: film,
                                  fps: Binding(get: { fps }, set: { n in guard !recording else { return }; fps = n; cam.setFPS(n) }),
                                  shape: $shape, recording: recording, inline: true,
                                  onDone: { withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { showMore = false } })
                            .fixedSize(horizontal: false, vertical: true)    // settings take what they need; the picture takes the rest
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        GlassGroup(spacing: 0) {                 // one group, as Apple asks, so the glass is drawn together
                            VStack(spacing: 16) {
                                if developing { developHint; developRow } else { controlRow; bottomRow }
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
            if cam.denied { deniedCard.frame(maxHeight: .infinity) }
        }
        .preferredColorScheme(.dark)
        .modifier(CaptureButton { shutterTap() })            // the volume buttons and Camera Control's press take the shot
        .sheet(isPresented: $showAdv) {
            AdvancedSheet(look: $look, film: film,
                          fps: Binding(get: { fps }, set: { n in guard !recording else { return }; fps = n; cam.setFPS(n) }),
                          recording: recording, newUI: $newUIStored)
                .presentationDetents([.fraction(0.5), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.5)))
        }

        .fullScreenCover(isPresented: $showShots) {
            ShotsGallery(shots: shots, say: say, filmName: film.name, importPhoto: { photo, done in
                // (4 Dec) bring in your own photo: it takes the camera's place, to be developed with any film and every slider
                guard !recording, let r = cam.beginDevelop(photo) else { done(false); return }
                developRatio = r
                done(true)
                showShots = false
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { developing = true }
            })
        }
        .sheet(isPresented: $showFilms) { FilmPicker(cam: cam, current: film, recording: recording) }
        .sheet(isPresented: $showRecipes) { RecipesSheet(look: look, film: film, use: useRecipe) }
        // (4 Dec) a recipe link opened the app: ask first, then add it to the list and put it on the camera
        .onOpenURL { url in
            guard let r = RecipeCode.read(url.absoluteString) else { say("That link has no recipe in it."); return }
            showRecipes = false; showFilms = false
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
        .onAppear { print("Reel8 glass: " + (R8.realGlass ? "Apple Liquid Glass" : "drawn stand-in (needs Xcode 26 + iOS 26)")); ScreenMeter.shared.start(); Haptics.prepare(); cam.start()
            // (4 Dec, Pulkit) film sound, roll countdown and photo frame left the settings for now ("maybe next release"):
            // all three are off (Pulkit: "no film sound - no switch"), so nobody is left with one they cannot switch back
            UserDefaults.standard.set(false, forKey: "filmSound"); cartridge = false; photoFrame = 0
            withAnimation(.easeOut(duration: 0.9).delay(0.25)) { launched = true }   // like a projector warming up
            cam.onFilmPicked = { i in                                     // Camera Control: slide along the side button for films
                guard !recording, Films.all.indices.contains(i), i != filmIndex else { return }
                withAnimation(.snappy) { filmIndex = i }; tick()
            }
            cam.showFilm(filmIndex)
            cam.setWhiteBalance(UserDefaults.standard.integer(forKey: "whiteBalance")); cam.renderer?.step = UserDefaults.standard.integer(forKey: "stepPrint")
            // "My films" (4 Dec): a starter ten the first time; an older, longer list of stars is cut to ten
            let mine = MoreSheet.favList(favs).filter { id in Films.all.contains { $0.id == id } }
            if mine.isEmpty { favs = MoreSheet.starter.joined(separator: ",") }
            else if mine.count > MoreSheet.stackMax || mine.count != MoreSheet.favList(favs).count { favs = mine.prefix(MoreSheet.stackMax).joined(separator: ",") }
            push(); cam.setAutoExposure(look.autoExposure); cam.setShape(shape) }
        .onChange(of: look) { _, l in
            push()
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
        .onChange(of: filmIndex) { _, i in
            push(); UserDefaults.standard.set(i, forKey: "film"); cam.showFilm(i)
            filmFade = 0.4; withAnimation(.easeOut(duration: 0.35)) { filmFade = 0 }     // the new film's look fades in
        }
        .onChange(of: shape) { _, s in cam.setShape(s); UserDefaults.standard.set(s, forKey: "shape") }
        .onChange(of: zoomGoal) { _, g in
            if g != nil { glideClock.tick = { now in glide(now) }; glideClock.start() } else { glideClock.stop() }
        }
        .onChange(of: phase) { _, p in
            if p == .active { cam.start() } else if p == .background { stopIfRecording(); cam.stop() }
        }
    }

    private func push() {
        var l = look; l.halation = look.glow
        cam.renderer?.look = l; cam.renderer?.film = film
    }

    // MARK: - on the picture: film speed, (recording time), torch, as glass buttons floating over it
    private var finderControls: some View {
        Group {
            if newUI { newFinderTop } else {                       // no glass group: inside one, Apple draws the glass over the buttons' text
            HStack(alignment: .top) {
                if developing && !showMore {
                    Text("Your photo").font(.subheadline.weight(.medium)).foregroundStyle(R8.text)
                        .padding(.horizontal, 14).frame(height: R8.round).barGlass(Capsule())
                } else if !showMore && !recording && !developing {
                    // (4 Dec, Pulkit: "settings are hard to find") a button for them, top left, the twin of Films on the right
                    Button { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showMore = true }; tick() } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(R8.text)
                            .frame(width: R8.round, height: R8.round)
                            .barGlass(Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(GlassPress())
                    .accessibilityLabel("Settings")
                    .tipAnchor("settings")
                    .transition(.opacity)
                } else { Color.clear.frame(width: 44, height: 44) }      // keeps the timer centred
                Spacer()
                if recording { recBadge.padding(.top, 12).transition(.move(edge: .top).combined(with: .opacity)) }
                Spacer()
                if cartridge && !showMore { rollBadge.transition(.scale.combined(with: .opacity)) }   // film left on the roll
                VStack(alignment: .trailing, spacing: 8) {      // (4 Dec, Pulkit) the flash sits under the Films button, top right
                // (4 Dec, Pulkit) the film wall, one tap from the camera: it was buried in settings, and it is what we will sell
                if !showMore && !recording && !developing {
                    Button { showFilms = true; tick() } label: {
                        // (4 Dec, Pulkit) Liquid Glass; the word "Films" shows for five seconds, then it settles into just the icon
                        HStack(spacing: 8) {
                            Image(systemName: "film.stack").font(.system(size: 16, weight: .semibold))
                            if filmsWord { Text("Films").font(.subheadline.weight(.medium)).transition(.opacity) }
                        }
                        .foregroundStyle(R8.text)
                        .padding(.horizontal, filmsWord ? 14 : 0)
                        .frame(minWidth: R8.round).frame(height: R8.round)
                        .barGlass(Capsule())
                        .contentShape(Capsule())
                        .onAppear {
                            filmsWord = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { filmsWord = false } }
                        }
                    }
                    .buttonStyle(GlassPress())
                    .accessibilityLabel("Choose films")
                    .tipAnchor("films")
                    .transition(.opacity)
                } else if !cartridge || showMore { Color.clear.frame(width: 44, height: 44) }   // keeps the timer centred
                if !showMore && !developing { torchButton; fpsButton }
                }
            }
            }
        }
    }

    // MARK: - the picture
    private var viewfinder: some View {
        GeometryReader { g in
            let r = ratio(shape)
            // One fixed viewfinder for every shape (3 Dec): 4:3's width (the full width) and 16:9's height (all the room there is).
            // The picture fills it, so there are never bars; the clip itself keeps the chosen shape.
            let w = g.size.width, h = g.size.height
            let _ = r
            ZStack {
                PreviewView(renderer: cam.renderer,
                            onSlideBegin: { s in slideBase = s == .contrast ? look.contrast : look.ev },
                            onSlide: slid,
                            onSlideEnd: hideReadout,
                            onSwipe: { d in step(d) },
                            onHold: { on in look.compare = on; Haptics.compare(); readout = on ? Readout(label: "Without the effects", value: "Before") : nil },
                            onZoom: { s, end in
                                if zoomStart == nil { zoomStart = zoom; zoomGoal = nil }
                                let was = zoom
                                zoom = min(4, max(1, (zoomStart ?? 1) * s)); zoomHaptic(was, zoom); cam.setZoom(zoom)
                                if end { withAnimation(.easeOut(duration: 0.25).delay(0.5)) { zoomStart = nil } }
                            },
                            onTap: { })
                    .frame(width: w, height: h)
                    // developing a photo: all of it shows, at its own shape, black around it
                    .onChange(of: "\(developing) \(Int(w)) \(Int(h)) \(developRatio)") { _, _ in
                        cam.renderer?.shotRect = developing ? fitRect(developRatio, w, h) : nil
                    }
                    .overlay(alignment: .bottom) {
                        // the half-circle zoom dial is gone (3 Dec); the pill shows the zoom
                    }
                    .animation(.easeOut(duration: 0.2), value: dialShown)
                    .overlay(alignment: .top) { finderControls.padding(12) }         // 18 fps and the torch in the top corners
                    .overlay(alignment: .bottom) {                 // a soft blur and darkening rising from the foot, behind the films
                        // a plain dark fade (3 Dec): a live blur here re-blurred the moving picture every frame and made the app lag
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.35), location: 0.5),
                                               .init(color: .black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 120)
                        .opacity(newUI || showMore ? 0 : 1)                 // (4 Dec) not under the film's name: two fades stacked looked muddy
                        .allowsHitTesting(false)
                    }
                    .overlay(alignment: .bottom) {
                        if newUI { newZoom.padding(.bottom, 12) }
                        else { filmStrip.tipAnchor("strip").padding(.horizontal, 12).padding(.bottom, 12).opacity(showMore ? 0 : 1) }   // the films at the foot, no bar
                    }
                    // (4 Dec) where the two finger tips point: the right side for light, the middle for holding
                    .overlay(alignment: .trailing) { Color.clear.frame(width: 96, height: 200).tipAnchor("light").padding(.trailing, 12) }
                    .overlay { Color.clear.frame(width: 120, height: 120).tipAnchor("hold") }
                    .overlay(alignment: .bottom) {                       // (4 Dec, Pulkit) the film's name sits on the foot of the picture while settings are open
                        if showMore {
                            FilmHeader(film: film)
                                .shadow(color: .black.opacity(0.35), radius: 6)
                                .padding(.top, 72)
                                .background(                                // (4 Dec) one gentle, eased fade: no visible band where it starts
                                    LinearGradient(stops: [.init(color: .black.opacity(0), location: 0), .init(color: .black.opacity(0.04), location: 0.2),
                                                           .init(color: .black.opacity(0.14), location: 0.45), .init(color: .black.opacity(0.3), location: 0.7),
                                                           .init(color: .black.opacity(0.48), location: 1)],
                                                   startPoint: .top, endPoint: .bottom)
                                        .allowsHitTesting(false))
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .topTrailing) {                  // favourite in the top-right corner (4 Dec)
                        if showMore {
                            HStack(spacing: 10) {
                                FinderRecipes { showRecipes = true; tick() }
                                FinderStar(film: film, say: say)
                            }
                            .padding(12).transition(.opacity)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {               // favourite, reset, done up the right side (4 Dec)
                        if showMore {
                            FinderActions(look: $look,
                                          onDone: { withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { showMore = false } })
                                .padding(.trailing, 14).padding(.bottom, 16)
                                .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomTrailing)))
                        }
                    }
                    .overlay(Color.black.opacity(launched ? filmFade : 1).allowsHitTesting(false))   // fades up on opening, dips on a film change
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(Color.white.opacity(flash ? 0.7 : 0).allowsHitTesting(false))
                if let r = readout {
                    VStack(spacing: 1) {
                        Text(r.label).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                        Text(r.value).font(.system(size: 17, weight: .semibold).monospacedDigit())
                    }
                    .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 8)
                    .glass(RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: false)
                    .allowsHitTesting(false)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .frame(maxHeight: .infinity)
    }

    private func slid(_ s: PreviewUIView.Slide, _ d: Float) {
        let before = s == .contrast ? look.contrast : look.ev
        defer { slideHaptic(s, before, s == .contrast ? look.contrast : look.ev) }
        if s == .contrast {
            look.contrast = (max(-1, min(1, slideBase + d * 2)) * 20).rounded() / 20
            let n = Int((look.contrast * 100).rounded())
            readout = Readout(label: "Contrast", value: n > 0 ? "+\(n)" : n < 0 ? "−\(-n)" : "0")
        } else {
            look.ev = (max(-2, min(2, slideBase + d * 4)) * 10).rounded() / 10
            readout = Readout(label: "Light", value: look.ev > 0 ? String(format: "+%.1f", look.ev) : look.ev < 0 ? String(format: "−%.1f", -look.ev) : "0.0")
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if readout == r && !look.compare { withAnimation { readout = nil } } }
    }

    // MARK: - the films
    /// the films the strip shows: "My films" (4 Dec), the starred ones, ten at most; the one in use is always there
    private var visibleFilms: [Int] {
        let fav = Set(MoreSheet.favList(favs))
        var v = Films.all.indices.filter { fav.contains(Films.all[$0].id) }
        if v.isEmpty { v = Array(Films.all.indices) }
        if !v.contains(filmIndex) { v.append(filmIndex); v.sort() }
        return v
    }
    private func step(_ d: Int) {
        guard !recording else { say("Stop recording to change film."); return }
        let v = visibleFilms, at = v.firstIndex(of: filmIndex) ?? 0
        withAnimation(.snappy) { filmIndex = v[(at + d + v.count) % v.count] }
        tick()
    }

    /// The strip, as the Camera app's modes: drag it and let go, it settles on the film in the middle. Tap the film in use for its settings.
    private var filmStrip: some View {
        let vis = visibleFilms
        return FilmScrubber(names: vis.map { Films.all[$0].name }, icons: vis.map { Films.all[$0].icon },
                     index: Binding(get: { vis.firstIndex(of: filmIndex) ?? 0 }, set: { i in if vis.indices.contains(i) { filmIndex = vis[i] } }),
                     locked: recording,
                     onLocked: { say("Stop recording to change film.") }, onTapCurrent: { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showMore = true } })
    }

    // MARK: - zoom, video or photo, shape
    /// (4 Dec, Pulkit) the film speed, under the flash. Tap: the next speed, and for two seconds it says "fps" beside the number.
    private var fpsButton: some View {
        Button {
            guard !recording else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { fps = fps == 18 ? 24 : 18; fpsWord = true }
            cam.setFPS(fps); tick()
            let now = fps
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if fps == now { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { fpsWord = false } }
            }
        } label: {
            HStack(spacing: 5) {
                Text("\(fps)").font(.system(size: 17, weight: .semibold).width(.condensed))     // (4 Dec, Pulkit) a condensed face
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
        .accessibilityLabel("Film speed \(fps) frames a second. Press for the next speed")
    }

    private var torchButton: some View {
        Button { cam.setTorch(!cam.torch); tick() } label: {
            Image(systemName: "bolt.fill").font(.system(size: 16, weight: .regular))          // (4 Dec, Pulkit) solid, lit orange when on
                .foregroundStyle(cam.torch ? R8.accent : R8.text)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: cam.torch)
                .shadow(color: R8.accent.opacity(cam.torch ? 0.8 : 0), radius: 6)        // the bolt lights up
                .frame(width: R8.round, height: R8.round)        // a true circle, the same size as every round button
                .barGlass(Circle())                              // on the picture: the floating glass
                .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(cam.torch ? "Switch the light off" : "Switch the light on")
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
            // shapeButton        // taken off the screen for now (3 Dec); kept in the code, just in case
            zoomPills                       // on the right, taking the rest of the row
        }
        .frame(height: 44)
    }

    /// The picture's shape, at the end of the row under the films. Tap for the next shape.
    private var shapeButton: some View {
        Button(action: nextShape) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2).strokeBorder(R8.accent, lineWidth: 1)
                    .frame(width: 10, height: 10 * ratio(shape))
                Text(shape).font(R8.body).kerning(R8.bodyKern).monospacedDigit().foregroundStyle(R8.text)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 24).frame(height: 44).containerGlass(Capsule())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel("Picture shape \(shape). Next shape")
    }

    /// Tap the shape for the next one: 1:1, 4:3, 16:9, then round again.
    private func nextShape() {
        guard !recording else { say("Stop recording to change the shape."); return }
        let order = Self.shapes.map(\.0), i = order.firstIndex(of: shape) ?? 1
        withAnimation(.snappy(duration: 0.3)) { shape = order[(i + 1) % order.count] }
        tick()
    }

    /// Zoom, free flowing: the grey pill sits wherever the zoom is (anywhere from 1× to 4×, no stopping on whole numbers)
    /// and slides under the finger as you drag along the row; it shows the exact zoom. Tap a number to glide there.
    /// The numbers stay put; the one the pill covers fades away under it.
    private var zoomPills: some View {
        GeometryReader { g in
            // The pill keeps the same 4 pt inset as every selected pill, at 1× and 4× too: its centre runs from
            // 4 + half its width at 1× to the far end less the same at 4×; the numbers sit at those same stops.
            let pw: CGFloat = 52
            let first = 4 + pw / 2, last = g.size.width - 4 - pw / 2, slot = (last - first) / 3
            let cx = { (z: CGFloat) in first + slot * (z - 1) }
            let at = (zoom - 1)
            let label = abs(zoom - zoom.rounded()) < 0.05 ? "\(Int(zoom.rounded()))×" : String(format: "%.1f×", zoom)
            let zPress: CGFloat = zoomDrag?.moved == true ? 1 : 0
            ZStack(alignment: .topLeading) {
                LensBody(press: zPress).frame(width: pw, height: 36)
                    .position(x: cx(zoom), y: g.size.height / 2).allowsHitTesting(false)
                ZStack(alignment: .topLeading) {
                ForEach([1, 2, 3, 4], id: \.self) { n in
                    Text("\(n)×").font(R8.body).kerning(R8.bodyKern).monospacedDigit()
                        .foregroundStyle(R8.text.opacity(Double(max(0, min(1, (abs(CGFloat(n - 1) - at) - 0.4) / 0.4)))))   // fully hidden under the pill, so no ghost number
                        .scaleEffect(1 + 0.12 * max(0, 1 - abs(abs(CGFloat(n - 1) - at) - 0.8) / 0.6))       // lifts a little as the lens comes near
                        .offset(y: -2 * max(0, 1 - abs(abs(CGFloat(n - 1) - at) - 0.8) / 0.6))
                        .position(x: cx(CGFloat(n)), y: g.size.height / 2)
                        .accessibilityElement().accessibilityLabel("Zoom \(n) times").accessibilityAddTraits(.isButton)
                        .accessibilityAction { zoomGoal = CGFloat(n) }
                }
                Text(label).font(R8.body).kerning(R8.bodyKern).monospacedDigit().foregroundStyle(R8.accent)
                    .frame(width: pw, height: 36)
                    .position(x: cx(zoom), y: g.size.height / 2)
                    .allowsHitTesting(false)
                }
                .frame(width: g.size.width, height: g.size.height)
                .r8Lens(centre: CGPoint(x: cx(zoom), y: g.size.height / 2), half: CGSize(width: pw / 2, height: 18), press: zPress)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: zPress)
            .frame(width: g.size.width, height: g.size.height)
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if zoomDrag == nil { zoomDrag = (v.startLocation.x, zoomGoal ?? zoom, false) }
                    guard var d = zoomDrag else { return }
                    let dx = v.location.x - d.x
                    if !d.moved && abs(dx) < 6 { return }
                    d.moved = true; zoomDrag = d
                    zoomGoal = nil
                    let was = zoom
                    zoom = max(1, min(4, d.z + dx / slot))           // follows the finger: one number's width is 1×
                    zoomHaptic(was, zoom)
                    cam.setZoom(zoom)
                }
                .onEnded { v in
                    if let d = zoomDrag, !d.moved {
                        zoomGoal = CGFloat(max(1, min(4, Int(((v.location.x - first) / slot).rounded()) + 1))); tick()
                    }
                    zoomDrag = nil
                })
        }
        .frame(height: 44)
        .containerGlass(Capsule())
    }

    /// a notch each time the zoom passes 1×, 2×, 3× or 4×
    private func zoomHaptic(_ a: CGFloat, _ b: CGFloat) {
        for n in 1...4 {
            let x = CGFloat(n)
            if (a < x && b >= x) || (a > x && b <= x) { Haptics.notch(); return }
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
    private var developHint: some View {
        Text("Swipe for another film. Sliders to edit. Tick to save.")
            .font(.footnote).foregroundStyle(R8.text.opacity(0.55))
            .frame(maxWidth: .infinity).frame(height: 44)
    }
    private var developRow: some View {
        HStack(spacing: 40) {
            Button {
                cam.endDevelop(); tick()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { developing = false }
            } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(R8.text)
                    .frame(width: 44, height: 44).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Close your photo and go back to the camera")
            Button {
                Haptics.shutter(); fxPulse += 1
                let name = film.name
                cam.renderer?.takePhoto { img in
                    DispatchQueue.main.async {
                        guard let img else { say("Could not save the photo."); return }
                        shots.addPhoto(PhotoFrame.apply(img, style: photoFrame), film: name)
                        say("Saved to Shots in \(name.capitalized)")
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
            .accessibilityLabel("Save this version to Shots")
            Button { tick(); withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { showMore = true } } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 17)).foregroundStyle(R8.text)
                    .frame(width: 44, height: 44).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Edit the look")
        }
        .frame(height: 80)
        .frame(maxWidth: .infinity)
    }

    private var bottomRow: some View {
        HStack(spacing: 40) {
            Button { showShots = true } label: {
                Group {
                    if let first = shots.list.first, let t = first.thumb {
                        Image(uiImage: t).resizable().scaledToFill()
                            .id(first.id)                                                    // a new shot pops in
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                    else { Circle().strokeBorder(R8.text, lineWidth: 1.5).frame(width: 20, height: 20) }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.55), value: shots.list.first?.id)
                .frame(width: 44, height: 44).clipShape(Circle()).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Open clips and photos")
            shutter
            Button {
                guard !recording else { return }; cam.flip(); tick()
                withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { flipTurns += 1 }
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 17, weight: .regular)).foregroundStyle(R8.text)
                    .rotationEffect(.degrees(flipTurns * 180))
                    .frame(width: 44, height: 44).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Turn to the other camera")
        }
        .frame(height: 80)
        .frame(maxWidth: .infinity)
    }

    /// The Figma: a 76 dark ring, the 60 orange button with a soft shadow; while recording it becomes a small square.
    private var shutter: some View {
        Button(action: shutterTap) {
            ZStack {
                // the orange button sits on its glass ring (the glass is behind it, never over it)
                RoundedRectangle(cornerRadius: recording ? 8 : 33, style: .continuous)
                    .fill(burstFlash ? Color.white : R8.accent)                 // a burst flash: the button goes white for a moment
                    .frame(width: recording ? 30 : 66, height: recording ? 30 : 66)
                    .shadow(color: .black.opacity(0.53), radius: 2.6, x: 4, y: 4)
                    .scaleEffect(shutterDip ? 0.84 : 1)
                    .opacity(recording && stepPrint > 0 ? 0 : 1)                // step print draws its own turning square
                    .animation(.spring(response: 0.32, dampingFraction: 0.62), value: recording)
                    .animation(.spring(response: 0.22, dampingFraction: 0.5), value: shutterDip)
                    .scaleEffect(breathe ? 0.94 : 1)                            // video: the square breathes
                    .frame(width: 80, height: 80)
                    .overlay {
                        ShutterFX(recording: recording, step: stepPrint > 0, bursting: bursting, burstCount: burstCount,
                                  burstSpin: burstSpin, done: burstDone, blink: fxBlink, pulse: fxPulse)
                    }
                    .containerGlass(Circle())
            }
            .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .tipAnchor("burst")
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            if photoMode && !bursting { burstFired = true; startBurst() }
        })
        .onChange(of: recording) { _, on in
            UIApplication.shared.isIdleTimerDisabled = on        // (4 Dec) the phone must not dim and lock itself in the middle of a clip
            if on && stepPrint == 0 { withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { breathe = true } }
            else { withAnimation(.easeOut(duration: 0.2)) { breathe = false } }
        }
        .accessibilityLabel(photoMode ? "Take a photo. Hold for a night burst" : recording ? "Stop recording" : "Start recording")
    }

    private var recBadge: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let s = Int(ctx.date.timeIntervalSince(recStart))
            HStack(spacing: 6) {
                Circle().fill(.white).frame(width: 6, height: 6)
                    .phaseAnimator([1.0, 0.25]) { dot, a in dot.opacity(a) } animation: { _ in .easeInOut(duration: 0.6) }
                Text(String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 10).padding(.vertical, 5).background(Color.red, in: Capsule())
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
                    if let url { shots.addClip(url, film: name, fps: 8); say("Saved the burst to Shots") } else { say("Could not keep the burst.") }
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

    private func shutterTap() {
        if burstFired { burstFired = false; return }          // the finger lifting after a burst is not a photo
        if bursting { return }
        if photoMode {
            Haptics.shutter()
            fxBlink += 1; fxPulse += 1
            shutterDip = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { shutterDip = false }
            withAnimation(.easeOut(duration: 0.05)) { flash = true }
            withAnimation(.easeIn(duration: 0.25).delay(0.05)) { flash = false }
            let name = film.name
            cam.renderer?.takePhoto { img in
                DispatchQueue.main.async {
                    guard let img else { say("Could not take the photo."); return }
                    shots.addPhoto(PhotoFrame.apply(img, style: photoFrame), film: name)
                }
            }
            return
        }
        if recording {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { recording = false }
            Haptics.recStop()
            endRollClock()
            let name = film.name, f = fps
            cam.stopRecording { url in DispatchQueue.main.async { if let url { shots.addClip(url, film: name, fps: f) } else { say(cam.clipWasTooShort ? "Too short to keep" : "Could not keep the clip.") } } }
        } else {
            // (4 Dec) the button answers at once; the movie file is set up off to the side, so the screen never freezes
            recStart = Date()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { recording = true }
            Haptics.recStart()
            startRollClock()
            cam.startRecording(fps: fps) { ok in
                if ok { recStart = Date(); cam.renderer?.flashLeak() }
                else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { recording = false }
                    endRollClock(); say("Could not start recording.")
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
        launched && !recording && !newUI && !showMore && !developing && !showFilms && !showShots && !showStepIntro && !bursting
    }
    private func queueTip(after s: Double) {
        tipGen += 1
        let gen = tipGen
        DispatchQueue.main.asyncAfter(deadline: .now() + s) {
            guard gen == tipGen, tipNow == nil else { return }
            var next: String? = nil
            if photoMode && !tipSeen("burst") { next = "burst" }
            else { next = Tip.general.first(where: { !tipSeen($0) }) }
            guard let id = next else { return }      // every tip has been seen
            guard tipsAllowed else { queueTip(after: 6); return }
            withAnimation(.easeOut(duration: 0.3)) { tipNow = id }
        }
    }
    private func tipLayer(_ anchors: [String: Anchor<CGRect>]) -> some View {
        GeometryReader { geo in
            if let id = tipNow, tipsAllowed, let a = anchors[id], let t = Tip.all[id] {
                TipLayer(tip: t, rect: geo[a], size: geo.size) { markTip(id); tick() }
                    .transition(.opacity)
            }
        }
    }
    /// using a thing counts as knowing it
    private var tipWatch: some View {
        Color.clear
            .onChange(of: showFilms) { _, on in if on { markTip("films") } }
            .onChange(of: showMore) { _, on in if on { markTip("settings") } }
            .onChange(of: filmIndex) { _, _ in markTip("strip") }
            .onChange(of: bursting) { _, on in if on { markTip("burst") } }
            .onAppear {
                if tipStep >= 3 && tipsSeen.isEmpty { tipsSeen = "strip,light,hold" }    // the three old tips were read
                queueTip(after: 2.5)
            }
    }

    // MARK: - the roll (cartridge countdown)
    private var rollLeft: Double { max(0, (Self.rollFrames - rollUsed) / Double(fps)) }          // seconds left at this speed
    private func startRollClock() {
        guard cartridge else { return }
        if rollLeft < 0.5 { rollUsed = 0; say("A fresh roll is in.") }
        let left = rollLeft, started = recStart
        rollTask?.cancel()
        rollTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000))
            guard !Task.isCancelled, recording, recStart == started else { return }
            shutterTap()                                   // the roll has run out: the camera stops, as a real one does
            Haptics.edge()
            say("That's the end of the roll. A fresh one is loaded.")
            rollUsed = 0
        }
    }
    private func endRollClock() {
        rollTask?.cancel(); rollTask = nil
        guard cartridge else { return }
        rollUsed = min(Self.rollFrames, rollUsed + Date().timeIntervalSince(recStart) * Double(fps))
    }
    private var rollBadge: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let shooting = recording ? ctx.date.timeIntervalSince(recStart) : 0
            let s = max(0, Int((rollLeft - shooting).rounded(.up)))
            let used = min(1, (rollUsed + shooting * Double(fps)) / Self.rollFrames)
            VStack(spacing: 1) {
                Text(String(format: "%d:%02d", s / 60, s % 60)).font(R8.speed).monospacedDigit()
                    .contentTransition(.numericText(value: Double(s)))
                    .animation(.snappy, value: s)
                Capsule().fill(R8.text.opacity(0.25)).frame(width: 26, height: 3)
                    .overlay(alignment: .leading) { Capsule().fill(s < 20 ? Color.red : R8.accent).frame(width: 26 * (1 - used), height: 3) }
            }
            .foregroundStyle(R8.text)
            .frame(width: 52, height: 44)
            .background(DrawnGlass(shape: Capsule(), fill: R8.backPillColour))
        }
        .allowsHitTesting(false)
        .accessibilityLabel("Film left on the roll")
    }

    private func stopIfRecording() {
        guard recording else { return }
        recording = false
        let name = film.name, f = fps
        cam.stopRecording { url in DispatchQueue.main.async { if let url { shots.addClip(url, film: name, fps: f) } } }
    }

    private var deniedCard: some View {
        VStack(spacing: 6) {
            Text("Reel 8 needs the camera").font(.headline)
            Text("Turn it on in Settings › Reel 8.").font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(28).glass(RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: false)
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
            markTip("switch")
            if m == 2 && !tipSeen("burst") { queueTip(after: 0.8) }      // first time in photo: show the night burst
            if m == 1 && !stepIntroSeen { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showStepIntro = true } }
        } label: {
            Image(systemName: m == 0 ? "play.rectangle.fill" : m == 1 ? "square.stack.3d.forward.dottedline.fill" : "camera.fill").font(.system(size: 13))
                .foregroundStyle(on ? R8.accent : R8.text)
                .frame(width: 44, height: 36)
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(m == 0 ? "Video" : m == 1 ? "Step print" : "Photo")
    }

    private func modeButton(video: Bool) -> some View {
        let on = video != photoMode
        return Button { guard !recording else { return }; withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { photoMode = !video }; tick() } label: {
            Image(systemName: video ? "play.rectangle.fill" : "camera.fill").font(.system(size: 13))
                .foregroundStyle(on ? R8.accent : R8.text)
                .frame(width: 44, height: 36)
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(video ? "Video" : "Photo")
    }


    private func tick() { Haptics.tick() }
    /// Puts a saved recipe on the camera: its film and every slider. Exposure and contrast stay where they are.
    @discardableResult private func useRecipe(_ r: Recipe) -> Bool {
        guard !recording else { say("Stop recording to use a recipe."); return false }
        if let i = Films.all.firstIndex(where: { $0.id == r.film }), i != filmIndex { withAnimation(.snappy) { filmIndex = i } }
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

// MARK: - the new design on trial (3 Dec). Same camera, same film, same shutter; only what is around them changes.
extension ContentView {
    /// over the picture: the torch on the left; the recording time in the middle; the speed (video) or Done (a panel open) on the right
    fileprivate var newFinderTop: some View {
        HStack(alignment: .center) {
            if panel == .adjust {
                Button { withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { look = look.resetEffects() }; Haptics.reset() } label: {
                    Text("Reset").font(.subheadline.weight(.medium)).foregroundStyle(R8.text)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(DrawnGlass(shape: Capsule(), fill: R8.backPillColour))
                }
                .buttonStyle(GlassPress())
            } else {
                Button { cam.setTorch(!cam.torch); tick() } label: {
                    Image(systemName: cam.torch ? "flashlight.on.fill" : "flashlight.off.fill").font(.system(size: 16))
                        .foregroundStyle(cam.torch ? Color.black : R8.text)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .background(DrawnGlass(shape: Circle(), fill: cam.torch ? R8.accent : R8.backPillColour))
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel(cam.torch ? "Switch the light off" : "Switch the light on")
            }
            Spacer()
            if recording { recBadge.transition(.move(edge: .top).combined(with: .opacity)) }
            Spacer()
            if panel != .none {
                Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { panel = .none }; tick() } label: {
                    Text("Done").font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(DrawnGlass(shape: Capsule(), fill: R8.backPillColour))
                }
                .buttonStyle(GlassPress())
            } else if !photoMode {
                Button { guard !recording else { say("Stop recording to change the speed."); return }; withAnimation(.snappy) { fps = fps == 18 ? 24 : 18 }; cam.setFPS(fps); tick() } label: {
                    Text("\(fps) fps").font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(R8.text.opacity(recording ? 0.5 : 1))
                        .contentTransition(.numericText(value: Double(fps)))
                        .padding(.horizontal, 12).frame(height: 36)
                        .background(DrawnGlass(shape: Capsule(), fill: R8.backPillColour))
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Film speed \(fps). Press to change")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .frame(height: 44)
    }

    /// zoom on the picture: four steps on a dark see-through capsule, the chosen one in a lighter circle
    fileprivate var newZoom: some View {
        HStack(spacing: 2) {
            ForEach([1, 2, 3, 4], id: \.self) { n in
                let on = abs(zoom - CGFloat(n)) < 0.5
                Button { zoomGoal = CGFloat(n); tick() } label: {
                    Text(on ? (abs(zoom - zoom.rounded()) < 0.05 ? "\(n)×" : String(format: "%.1f", zoom)) : "\(n)")
                        .font(.system(size: on ? 13 : 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(on ? R8.accent : R8.text)
                        .frame(width: 36, height: 36)
                        .background { if on { Circle().fill(Color.white.opacity(0.14)) } }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zoom \(n) times")
            }
        }
        .padding(.horizontal, 4)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .opacity(panel == .none ? 1 : 0.0)
        .allowsHitTesting(panel == .none)
    }

    /// under the picture: film and Adjust (or the open panel), Photo / Video, then shots, shutter, flip
    fileprivate var newControls: some View {
        VStack(spacing: 12) {
            ZStack {
                switch panel {
                case .none: newMain.transition(.move(edge: .bottom).combined(with: .opacity))
                case .films: newFilms.transition(.move(edge: .bottom).combined(with: .opacity))
                case .adjust: newAdjust.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(height: 132, alignment: .bottom)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: panel)
            bottomRow
        }
    }

    fileprivate var newMain: some View {
        VStack(spacing: 16) {
            if recording {
                VStack(spacing: 8) {
                    if cartridge {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            let s = max(0, Int((rollLeft - ctx.date.timeIntervalSince(recStart)).rounded(.up)))
                            Text("\(film.name.capitalized) · \(s / 60):\(String(format: "%02d", s % 60)) left on this roll")
                                .font(.footnote).foregroundStyle(R8.text.opacity(0.8)).monospacedDigit()
                        }
                    } else {
                        Text(film.name.capitalized).font(.footnote).foregroundStyle(R8.text.opacity(0.8))
                    }
                }
                .frame(height: 44)
            } else {
                HStack(spacing: 8) {
                    Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { panel = .films }; tick() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: film.icon).font(.system(size: 14)).foregroundStyle(R8.accent)
                            Text(film.name.capitalized).font(.subheadline.weight(.medium)).foregroundStyle(R8.text)
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(R8.text.opacity(0.6))
                        }
                        .padding(.horizontal, 16).frame(height: 44)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                    .buttonStyle(GlassPress())
                    .accessibilityLabel("Film: \(film.name). Choose another")
                    Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { panel = .adjust }; tick() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "slider.horizontal.3").font(.system(size: 14)).foregroundStyle(R8.text)
                            Text("Adjust").font(.subheadline.weight(.medium)).foregroundStyle(R8.text)
                            if look.resetEffects() != look { Circle().fill(R8.accent).frame(width: 6, height: 6) }
                        }
                        .padding(.horizontal, 16).frame(height: 44)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                    .buttonStyle(GlassPress())
                }
            }
            HStack(spacing: 24) {
                ForEach([false, true], id: \.self) { video in
                    let on = video != photoMode
                    Button { guard !recording else { return }; withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { photoMode = !video }; tick() } label: {
                        Text(video ? "Video" : "Photo").font(.footnote.weight(on ? .semibold : .regular))
                            .foregroundStyle(on ? R8.accent : R8.text.opacity(0.6))
                            .frame(minWidth: 44, minHeight: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
            .opacity(recording ? 0 : 1)
        }
    }

    /// Films: the family chips, the chosen film's line with its star, then a row of films to tap
    fileprivate var newFilms: some View {
        let fam: [(String, String)] = [("all", "All"), ("favs", "Favourites")] + Films.families.filter { $0.0 != "all" }
        let vis = visibleFilms
        let fav = MoreSheet.favList(favs).contains(film.id)
        return VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(fam.indices, id: \.self) { j in
                        let f = fam[j], on = filmShow == f.0
                        Button { withAnimation(.snappy) { filmShow = f.0 }; tick() } label: {
                            Text(f.1).font(.footnote.weight(.medium)).foregroundStyle(on ? Color.black : R8.text)
                                .padding(.horizontal, 12).frame(height: 30)
                                .background(Capsule().fill(on ? R8.accent : Color.white.opacity(0.1)))
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 30)
            HStack(spacing: 8) {
                Text(film.name.capitalized).font(.footnote.weight(.semibold)).foregroundStyle(R8.text)
                Text(film.about).font(.footnote).foregroundStyle(R8.text.opacity(0.6)).lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    var l = MoreSheet.favList(favs)
                    if let i = l.firstIndex(of: film.id) { l.remove(at: i) } else { l.append(film.id) }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { favs = l.joined(separator: ",") }; tick()
                } label: {
                    Image(systemName: fav ? "star.fill" : "star").font(.system(size: 15))
                        .foregroundStyle(fav ? R8.accent : R8.text.opacity(0.7))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(fav ? "Remove from My films" : "Add to My films")
            }
            .frame(height: 24)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(vis, id: \.self) { i in
                            let f = Films.all[i], on = i == filmIndex
                            Button { guard !recording else { say("Stop recording to change film."); return }; withAnimation(.snappy) { filmIndex = i }; tick() } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: f.icon).font(.system(size: 16))
                                        .foregroundStyle(on ? R8.accent : R8.text)
                                        .frame(width: 44, height: 44)
                                        .background(Circle().fill(Color.white.opacity(on ? 0.16 : 0.08)))
                                        .overlay(Circle().strokeBorder(on ? R8.accent : Color.clear, lineWidth: 2))
                                    Text(f.name).font(.caption2).foregroundStyle(on ? R8.accent : R8.text.opacity(0.7)).lineLimit(1)
                                }
                                .frame(width: 56)
                            }
                            .buttonStyle(.plain)
                            .id(i)
                        }
                    }
                }
                .onAppear { proxy.scrollTo(filmIndex, anchor: .center) }
            }
            .frame(height: 62)
        }
    }

    /// Adjust: one ruler for the chosen effect, then the five effects and Advanced
    fileprivate var newAdjust: some View {
        let q = NewUI.quick[min(adjSel, NewUI.quick.count - 1)]
        let v = look[keyPath: q.key]
        return VStack(spacing: 12) {
            HStack {
                Text(q.name).font(.footnote.weight(.semibold)).foregroundStyle(R8.text)
                Spacer()
                Text(NewUI.value(v, lo: q.lo)).font(.footnote.monospacedDigit()).foregroundStyle(abs(v) < 0.005 ? R8.text.opacity(0.5) : R8.accent)
                    .contentTransition(.numericText(value: Double(v)))
                    .animation(.snappy(duration: 0.2), value: v)
            }
            RulerSlider(value: Binding(get: { look[keyPath: q.key] }, set: { look[keyPath: q.key] = $0 }), lo: q.lo)
                .frame(height: 22)
                .accessibilityElement().accessibilityLabel(q.name).accessibilityValue(NewUI.value(v, lo: q.lo))
            HStack(spacing: 0) {
                ForEach(NewUI.quick.indices, id: \.self) { i in
                    let e = NewUI.quick[i], on = i == adjSel, changed = abs(look[keyPath: e.key]) > 0.005
                    Button { withAnimation(.snappy) { adjSel = i }; tick() } label: {
                        VStack(spacing: 4) {
                            Image(systemName: e.icon).font(.system(size: 16))
                                .foregroundStyle(on ? Color.black : R8.text)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(on ? R8.accent : Color.white.opacity(0.1)))
                                .overlay(alignment: .topTrailing) { if changed && !on { Circle().fill(R8.accent).frame(width: 7, height: 7) } }
                            Text(e.name).font(.caption2).foregroundStyle(on ? R8.accent : R8.text.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                Button { showAdv = true; tick() } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "ellipsis").font(.system(size: 16)).foregroundStyle(R8.text)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                        Text("Advanced").font(.caption2).foregroundStyle(R8.text.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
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
    static let round: CGFloat = 44           // every round button
}

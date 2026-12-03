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
    @State private var shape = UserDefaults.standard.string(forKey: "shape") ?? "4:3"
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
    @AppStorage("tipStep") private var tipStep = 0                    // first-time tips: 0, 1, 2 shown; 3 done
    @State private var rollTask: Task<Void, Never>?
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
    private func ratio(_ s: String) -> CGFloat { Self.shapes.first { $0.0 == s }?.1 ?? 4.0 / 3.0 }

    var body: some View {
        let _ = ScreenMeter.main += 1
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            // Pulkit's Figma (3 Dec): 8 around and between; top 54, the picture, then the footer (strip 44, row 44, shutter row 76, 8 apart)
            // Spacing (Pulkit, 3 Dec 14:06): 12 at the sides, 0 top and bottom, 12 picture to controls, 16 to the shutter row, 12 inside the picture
            VStack(spacing: 12) {
                viewfinder
                VStack(spacing: 16) {
                    controlRow
                    bottomRow
                }
                .opacity(launched ? 1 : 0)
                .offset(y: launched ? 0 : 24)
            }
            .padding(.horizontal, 12)
            if let toast {
                Text(toast).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .glass(Capsule(), interactive: false)
                    .padding(.top, 120).transition(.opacity).allowsHitTesting(false)
            }
            if cam.denied { deniedCard.frame(maxHeight: .infinity) }
        }
        .preferredColorScheme(.dark)
        .modifier(CaptureButton { shutterTap() })            // the volume buttons and Camera Control's press take the shot
        .sheet(isPresented: $showMore) {
            // half height (3 Dec), so the live picture stays in sight above and every change shows as it is made
            MoreSheet(look: $look, cam: cam, film: film,
                      fps: Binding(get: { fps }, set: { n in guard !recording else { return }; fps = n; cam.setFPS(n) }),
                      shape: $shape, recording: recording)
                .presentationDragIndicator(.hidden)              // no grab line (Pulkit, 3 Dec)
                .presentationBackgroundInteraction(.enabled)
                .presentationBackground(Color.black)
        }
        .fullScreenCover(isPresented: $showShots) { ShotsGallery(shots: shots, say: say) }
        .onAppear { print("Reel8 glass: " + (R8.realGlass ? "Apple Liquid Glass" : "drawn stand-in (needs Xcode 26 + iOS 26)")); ScreenMeter.shared.start(); Haptics.prepare(); cam.start()
            withAnimation(.easeOut(duration: 0.9).delay(0.25)) { launched = true }   // like a projector warming up
            cam.onFilmPicked = { i in                                     // Camera Control: slide along the side button for films
                guard !recording, Films.all.indices.contains(i), i != filmIndex else { return }
                withAnimation(.snappy) { filmIndex = i }; tick()
            }
            cam.showFilm(filmIndex)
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
        Group {                       // no glass group: inside one, Apple draws the glass over the buttons' text
            HStack(alignment: .top) {
                Button { guard !recording else { return }; withAnimation(.snappy) { fps = fps == 18 ? 24 : 18 }; cam.setFPS(fps); tick() } label: {
                    VStack(spacing: -1) {
                        Text("\(fps)").font(R8.speed).kerning(0.11).monospacedDigit().contentTransition(.numericText(value: Double(fps)))
                        Text("fps").font(R8.b1)
                    }
                    .foregroundStyle(R8.text)
                    .frame(width: 44, height: 44)
                    .background(DrawnGlass(shape: Circle(), fill: R8.backPillColour))   // drawn, not live glass: over the moving picture live glass is costly
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Film speed \(fps). Press to change")
                Spacer()
                if recording { recBadge.padding(.top, 12).transition(.move(edge: .top).combined(with: .opacity)) }
                Spacer()
                if cartridge { rollBadge.transition(.scale.combined(with: .opacity)) }   // film left on the roll
                else { Color.clear.frame(width: 44, height: 44) }   // keeps the timer centred now the torch has moved to the row below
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
                        .allowsHitTesting(false)
                    }
                    .overlay(alignment: .bottom) { filmStrip.padding(.horizontal, 12).padding(.bottom, 12) }   // the films at the foot, no bar
                    .overlay(alignment: .bottom) {                       // first-time tips, once
                        if launched && tipStep < 3 && !recording {
                            tipCard.padding(.horizontal, 12).padding(.bottom, 72)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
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
    /// the films the strip shows (Settings › More): all, favourites or one family; the one in use is always there
    private var visibleFilms: [Int] {
        let fav = Set(MoreSheet.favList(favs))
        var v = Films.all.indices.filter { i in
            let f = Films.all[i]
            switch filmShow { case "all": return true; case "favs": return fav.contains(f.id); default: return f.family == filmShow }
        }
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
                     onLocked: { say("Stop recording to change film.") }, onTapCurrent: { showMore = true })
    }

    // MARK: - zoom, video or photo, shape
    private var torchButton: some View {
        Button { cam.setTorch(!cam.torch); tick() } label: {
            Image(systemName: cam.torch ? "bolt.fill" : "bolt").font(.system(size: 16, weight: .regular))
                .foregroundStyle(cam.torch ? R8.accent : R8.text)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: cam.torch)
                .shadow(color: R8.accent.opacity(cam.torch ? 0.8 : 0), radius: 6)        // the bolt lights up
                .frame(width: 44, height: 44)
                .containerGlass(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(cam.torch ? "Switch the light off" : "Switch the light on")
    }

    private var controlRow: some View {
        HStack(spacing: 8) {
            torchButton                     // the torch, far left, next to video or photo (3 Dec)
            ZStack(alignment: .leading) {
                LensBody(press: 0).frame(width: 44, height: 36).offset(x: photoMode ? 44 : 0)    // the glass under the chosen one
                HStack(spacing: 0) {
                    modeButton(video: true)
                    modeButton(video: false)
                }
                .r8Lens(centre: CGPoint(x: photoMode ? 66 : 22, y: 18), half: CGSize(width: 22, height: 18), press: 0)
            }
            .padding(4).frame(width: 96, height: 44).containerGlass(Capsule())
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
                .frame(width: 48, height: 48).clipShape(Circle()).containerGlass(Circle())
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
                    .frame(width: 48, height: 48).containerGlass(Circle())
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
                    .fill(R8.accent)
                    .frame(width: recording ? 30 : 66, height: recording ? 30 : 66)
                    .shadow(color: .black.opacity(0.53), radius: 2.6, x: 4, y: 4)
                    .scaleEffect(shutterDip ? 0.84 : 1)
                    .animation(.spring(response: 0.32, dampingFraction: 0.62), value: recording)
                    .animation(.spring(response: 0.22, dampingFraction: 0.5), value: shutterDip)
                    .frame(width: 80, height: 80)
                    .containerGlass(Circle())
            }
            .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(photoMode ? "Take a photo" : recording ? "Stop recording" : "Start recording")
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

    private func shutterTap() {
        if photoMode {
            Haptics.shutter()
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
            cam.stopRecording { url in DispatchQueue.main.async { if let url { shots.addClip(url, film: name, fps: f) } else { say("Could not keep the clip.") } } }
        } else if cam.startRecording(fps: fps) {
            recStart = Date()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { recording = true }
            Haptics.recStart()
            cam.renderer?.flashLeak()
            startRollClock()
        } else { say("Could not start recording.") }
    }

    // MARK: - first-time tips
    private static let tips: [(String, String)] = [
        ("Pick a film", "Swipe the film names. Tap the one in the middle for its settings."),
        ("Light and contrast", "Slide up or down on the picture: the right side for light, the left side for contrast."),
        ("See the difference", "Hold the picture to see it without the film's effects."),
    ]
    private var tipCard: some View {
        let t = Self.tips[min(tipStep, Self.tips.count - 1)]
        return VStack(alignment: .leading, spacing: 8) {
            Text("Tip \(tipStep + 1) of 3").font(.caption).foregroundStyle(R8.text.opacity(0.5))
            Text(t.0).font(.headline).foregroundStyle(R8.text)
            Text(t.1).font(.subheadline).foregroundStyle(R8.text.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { tipStep += 1 }; tick() } label: {
                    Text(tipStep < 2 ? "Next" : "Got it").font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                        .padding(.horizontal, 16).frame(height: 36).background(Capsule().fill(MoreSheet.chosen))
                }
                .buttonStyle(GlassPress())
                if tipStep < 2 {
                    Button("Skip") { withAnimation(.easeOut(duration: 0.25)) { tipStep = 3 } }
                        .font(.subheadline).foregroundStyle(R8.text.opacity(0.6))
                }
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(white: 0.05).opacity(0.94)))
        .id(tipStep)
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

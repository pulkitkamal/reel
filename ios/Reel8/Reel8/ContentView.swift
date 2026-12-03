import SwiftUI

/// Reel 8, laid out as Pulkit's design (3 Dec): film speed and torch on top, the picture, a strip of films,
/// one row for zoom, video or photo and the picture's shape, then shots, the shutter and the camera flip.
/// On the picture: slide up or down on the left for contrast, on the right for light; hold to see it without the film's effects;
/// swipe sideways for the next film; pinch to zoom.
struct ContentView: View {
    @StateObject private var cam = CameraModel()
    @StateObject private var shots = Shots()
    @Environment(\.scenePhase) private var phase

    @State private var filmIndex = UserDefaults.standard.integer(forKey: "film")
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
    final class GlideClock { var t = Date() }
    @State private var recording = false
    @State private var recStart = Date()
    @State private var readout: Readout?
    @State private var slideBase: Float = 0
    @State private var toast: String?
    @State private var flash = false
    @State private var showShots = false
    @State private var showMore = false
    @Namespace private var zoomNS
    private var dialShown: Bool { zoomStart != nil || zoomDrag?.moved == true }

    struct Readout: Equatable { let label: String; let value: String }
    private var film: Film { Films.all[min(max(filmIndex, 0), Films.all.count - 1)] }
    private static let orange = FilmScrubber.accent
    private static let shapes: [(String, CGFloat)] = [("1:1", 1), ("4:3", 4.0 / 3.0), ("16:9", 16.0 / 9.0)]   // height over width, upright
    private func ratio(_ s: String) -> CGFloat { Self.shapes.first { $0.0 == s }?.1 ?? 4.0 / 3.0 }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 8) {
                topBar
                viewfinder
                filmStrip
                controlRow
                bottomRow
            }
            .padding(.horizontal, 8)
            if let toast {
                Text(toast).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .glass(Capsule(), interactive: false)
                    .padding(.top, 120).transition(.opacity).allowsHitTesting(false)
            }
            if cam.denied { deniedCard.frame(maxHeight: .infinity) }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showMore) { MoreSheet(look: $look, cam: cam).presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
        .fullScreenCover(isPresented: $showShots) { ShotsGallery(shots: shots, say: say) }
        .onAppear { cam.start(); push(); cam.setAutoExposure(look.autoExposure); cam.setShape(shape) }
        .onChange(of: look) { _, l in
            push()
            var keep = l; keep.compare = false
            if let d = try? JSONEncoder().encode(keep) { UserDefaults.standard.set(d, forKey: "look2") }
        }
        .onChange(of: look.autoExposure) { _, on in cam.setAutoExposure(on) }
        .onChange(of: filmIndex) { _, i in push(); UserDefaults.standard.set(i, forKey: "film") }
        .onChange(of: shape) { _, s in cam.setShape(s); UserDefaults.standard.set(s, forKey: "shape") }
        .onReceive(Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()) { now in glide(now) }
        .onChange(of: phase) { _, p in
            if p == .active { cam.start() } else if p == .background { stopIfRecording(); cam.stop() }
        }
    }

    private func push() {
        var l = look; l.halation = look.glow
        cam.renderer?.look = l; cam.renderer?.film = film
    }

    // MARK: - top: film speed, (recording time), torch
    private var topBar: some View {
        HStack {
            Button { guard !recording else { return }; fps = fps == 18 ? 24 : 18; cam.setFPS(fps); tick() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(fps)").font(.system(size: 17, weight: .semibold)).monospacedDigit()
                    Text("fps").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                }
                .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 36)
                .glass(Capsule())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("\(fps) frames a second")
            Spacer()
            if recording { recBadge }
            Spacer()
            Button { cam.setTorch(!cam.torch); tick() } label: {
                Image(systemName: cam.torch ? "bolt.fill" : "bolt.slash").font(.system(size: 15, weight: .medium))
                    .foregroundStyle(cam.torch ? Self.orange : .white)
                    .frame(width: 36, height: 36)
                    .glass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel(cam.torch ? "Torch on" : "Torch off")
        }
        .padding(.horizontal, 8)
        .frame(height: 44)
    }

    // MARK: - the picture
    private var viewfinder: some View {
        GeometryReader { g in
            let r = ratio(shape)
            let w = min(g.size.width, g.size.height / r), h = w * r
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.04))
                PreviewView(renderer: cam.renderer,
                            onSlideBegin: { s in slideBase = s == .contrast ? look.contrast : look.ev },
                            onSlide: slid,
                            onSlideEnd: hideReadout,
                            onSwipe: { d in step(d) },
                            onHold: { on in look.compare = on; readout = on ? Readout(label: "Without the effects", value: "Before") : nil },
                            onZoom: { s, end in
                                if zoomStart == nil { zoomStart = zoom; zoomGoal = nil }
                                zoom = min(4, max(1, (zoomStart ?? 1) * s)); cam.setZoom(zoom)
                                if end { withAnimation(.easeOut(duration: 0.25).delay(0.5)) { zoomStart = nil } }
                            },
                            onTap: { })
                    .frame(width: w, height: h)
                    .overlay(alignment: .bottom) {
                        if dialShown { ZoomDial(zoom: zoom).frame(width: w, height: min(h * 0.4, 150)).transition(.opacity) }
                    }
                    .animation(.easeOut(duration: 0.2), value: dialShown)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        if s == .contrast {
            look.contrast = (max(-1, min(1, slideBase + d * 2)) * 20).rounded() / 20
            let n = Int((look.contrast * 100).rounded())
            readout = Readout(label: "Contrast", value: n > 0 ? "+\(n)" : n < 0 ? "−\(-n)" : "0")
        } else {
            look.ev = (max(-2, min(2, slideBase + d * 4)) * 10).rounded() / 10
            readout = Readout(label: "Light", value: look.ev > 0 ? String(format: "+%.1f", look.ev) : look.ev < 0 ? String(format: "−%.1f", -look.ev) : "0.0")
        }
    }
    private func show(_ a: String, _ b: String) { readout = Readout(label: a, value: b); hideReadout() }
    private func hideReadout() {
        let r = readout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if readout == r && !look.compare { withAnimation { readout = nil } } }
    }

    // MARK: - the films
    private func step(_ d: Int) {
        guard !recording else { say("Stop recording to change film."); return }
        withAnimation(.snappy) { filmIndex = (filmIndex + d + Films.all.count) % Films.all.count }
        tick()
    }

    /// The strip, as the Camera app's modes: drag it and let go, it settles on the film in the middle. Tap the film in use for its settings.
    private var filmStrip: some View {
        FilmScrubber(names: Films.all.map(\.name), index: $filmIndex, locked: recording,
                     onLocked: { say("Stop recording to change film.") }, onTapCurrent: { showMore = true })
    }

    // MARK: - zoom, video or photo, shape
    private var controlRow: some View {
        HStack(spacing: 8) {
            zoomPills
            HStack(spacing: 0) {
                modeButton(video: true)
                modeButton(video: false)
            }
            .padding(3).background(LiquidGlass(shape: Capsule(), strength: 0.35))

            Button(action: nextShape) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2.5).strokeBorder(Self.orange, lineWidth: 1.5)
                        .frame(width: shape == "16:9" ? 9 : shape == "1:1" ? 12 : 11, height: shape == "1:1" ? 12 : shape == "16:9" ? 16 : 15)
                    Text(shape).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 13).frame(height: 40).background(LiquidGlass(shape: Capsule(), strength: 0.35))
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Picture shape \(shape). Next shape")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Tap the shape for the next one: 1:1, 4:3, 16:9, then round again.
    private func nextShape() {
        guard !recording else { say("Stop recording to change the shape."); return }
        let order = Self.shapes.map(\.0), i = order.firstIndex(of: shape) ?? 1
        withAnimation(.snappy(duration: 0.3)) { shape = order[(i + 1) % order.count] }
        tick()
    }

    /// As the web app: tap a number to glide there; drag along the numbers to zoom smoothly (the whole row is 1× to 4×),
    /// stopping on whole numbers when close. The number nearest the zoom lights up and shows the exact zoom.
    private var zoomPills: some View {
        GeometryReader { g in
            let near = Int(max(1, min(4, (zoomGoal ?? zoom).rounded())))
            HStack(spacing: 0) {
                ForEach([1, 2, 3, 4], id: \.self) { n in
                    let on = n == near
                    // as the Camera app: plain numbers; the one in use sits in a glass circle with the exact zoom and ×
                    Text(on ? (abs(zoom - CGFloat(n)) >= 0.05 ? String(format: "%.1f×", zoom) : "\(n)×") : "\(n)")
                        .font(.system(size: on ? 12 : 13, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(on ? Self.orange : .white.opacity(0.9))
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .background {
                            if on {
                                LiquidGlass(shape: Circle(), strength: 1).frame(width: 34, height: 34)
                                    .matchedGeometryEffect(id: "zoomLens", in: zoomNS)
                            }
                        }
                        .accessibilityElement().accessibilityLabel("Zoom \(n) times").accessibilityAddTraits(.isButton)
                        .accessibilityAction { zoomGoal = CGFloat(n); tick() }
                }
            }
            .padding(3)
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: near)
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if zoomDrag == nil { zoomDrag = (v.startLocation.x, zoomGoal ?? zoom, false) }
                    guard var d = zoomDrag else { return }
                    let dx = v.location.x - d.x
                    if !d.moved && abs(dx) < 8 { return }
                    d.moved = true; zoomDrag = d
                    var z = max(1, min(4, d.z + dx / g.size.width * 3))
                    let r = z.rounded(); if abs(z - r) < 0.07 { z = r }
                    if z == r && z != (zoomGoal ?? zoom) { tick() }
                    zoomGoal = z
                }
                .onEnded { v in
                    if let d = zoomDrag, !d.moved {
                        zoomGoal = CGFloat(max(1, min(4, Int(v.location.x / (g.size.width / 4)) + 1))); tick()
                    }
                    zoomDrag = nil
                })
        }
        .frame(height: 40)
        .background(LiquidGlass(shape: Capsule(), strength: 0.35))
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
        HStack {
            Button { showShots = true } label: {
                Group {
                    if let t = shots.list.first?.thumb { Image(uiImage: t).resizable().scaledToFill() }
                    else { Image(systemName: "photo.on.rectangle").font(.system(size: 15, weight: .medium)).foregroundStyle(.white) }
                }
                .frame(width: 46, height: 46).clipShape(Circle())
                .glass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Your shots")
            Spacer()
            shutter
            Spacer()
            Button { guard !recording else { return }; cam.flip(); tick() } label: {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 46, height: 46).glass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Front or back camera")
        }
        .padding(.horizontal, 36)
        .frame(height: 88)
    }

    /// As the Camera app: a glass collar, then a white ring (fine ticks in video), then the button.
    private var shutter: some View {
        Button(action: shutterTap) {
            ZStack {
                LiquidGlass(shape: Circle(), strength: 0.7).frame(width: 86, height: 86)
                if photoMode { Circle().strokeBorder(.white, lineWidth: 3.5).frame(width: 74, height: 74) }
                else { TickRing().frame(width: 74, height: 74) }
                RoundedRectangle(cornerRadius: recording ? 7 : 30, style: .continuous)
                    .fill(Self.orange)
                    .frame(width: recording ? 28 : 60, height: recording ? 28 : 60)
                    .animation(.snappy(duration: 0.22), value: recording)
            }
            .contentShape(Circle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(photoMode ? "Take a photo" : recording ? "Stop recording" : "Start recording")
    }

    private var recBadge: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let s = Int(ctx.date.timeIntervalSince(recStart))
            Text(String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60))
                .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 5).background(Color.red, in: Capsule())
        }
        .allowsHitTesting(false)
    }

    private func shutterTap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if photoMode {
            withAnimation(.easeOut(duration: 0.05)) { flash = true }
            withAnimation(.easeIn(duration: 0.25).delay(0.05)) { flash = false }
            let name = film.name
            cam.renderer?.takePhoto { img in
                DispatchQueue.main.async {
                    guard let img else { say("Could not take the photo."); return }
                    shots.addPhoto(img, film: name)
                }
            }
            return
        }
        if recording {
            recording = false
            let name = film.name, f = fps
            cam.stopRecording { url in DispatchQueue.main.async { if let url { shots.addClip(url, film: name, fps: f) } else { say("Could not keep the clip.") } } }
        } else if cam.startRecording(fps: fps) {
            recStart = Date(); recording = true
            cam.renderer?.flashLeak()
        } else { say("Could not start recording.") }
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
            Image(systemName: video ? "video.fill" : "camera.fill").font(.system(size: 14, weight: .medium))
                .foregroundStyle(on ? Self.orange : .white.opacity(0.9))
                .frame(width: 42, height: 34)
                .background { if on { LiquidGlass(shape: Capsule(), strength: 1).matchedGeometryEffect(id: "modeLens", in: zoomNS) } }
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(video ? "Video" : "Photo")
    }


    private func tick() { UISelectionFeedbackGenerator().selectionChanged() }
    private func say(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { if toast == s { toast = nil } } }
    }
}

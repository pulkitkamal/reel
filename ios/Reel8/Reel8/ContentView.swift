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
    private static let orange = R8.accent
    private static let shapes: [(String, CGFloat)] = [("1:1", 1), ("4:3", 4.0 / 3.0), ("16:9", 16.0 / 9.0)]   // height over width, upright
    private func ratio(_ s: String) -> CGFloat { Self.shapes.first { $0.0 == s }?.1 ?? 4.0 / 3.0 }

    var body: some View {
        // The whole screen is picture (3 Dec): the shot sharp in its place, the same scene softened and dimmed all around it,
        // and every control floating on it in glass.
        // The reader keeps to the safe area so it can tell where the status bar and the home bar are; what it holds then spreads
        // to the whole screen.
        GeometryReader { g in
            let top = g.safeAreaInsets.top, bottom = g.safeAreaInsets.bottom
            let size = CGSize(width: g.size.width + g.safeAreaInsets.leading + g.safeAreaInsets.trailing, height: g.size.height + top + bottom)
            let shot = shotFrame(size, top: top, bottom: bottom), open = openArea(size, top: top, bottom: bottom)
            ZStack(alignment: .topLeading) {
                Color.black
                finder.frame(width: shot.width, height: shot.height)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .offset(x: shot.minX, y: shot.minY)
                shotOverlays(open.size)
                    .frame(width: open.width, height: open.height)
                    .offset(x: open.minX, y: open.minY)
                // 18 fps and the torch: just above the film strip
                finderControls
                    .padding(.horizontal, 12)
                    .frame(width: size.width)
                    .offset(y: open.maxY - 44 - 4)
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    filmStrip
                    controlRow
                    bottomRow
                }
                .padding(.horizontal, 8)
                .padding(.top, top + 4).padding(.bottom, max(bottom, 8) + 4)
                .frame(width: size.width, height: size.height)
                if let toast {
                    Text(toast).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .glass(Capsule(), interactive: false)
                        .frame(width: size.width).padding(.top, top + 70).transition(.opacity).allowsHitTesting(false)
                }
                if cam.denied { deniedCard.frame(width: size.width, height: size.height) }
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .onAppear { place(shot, in: size) }
            .onChange(of: shot) { _, r in place(r, in: size) }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showMore) { MoreSheet(look: $look, cam: cam).presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
        .fullScreenCover(isPresented: $showShots) { ShotsGallery(shots: shots, say: say) }
        .onAppear { print("Reel8 glass: " + (R8.realGlass ? "Apple Liquid Glass" : "drawn stand-in (needs Xcode 26 + iOS 26)")); cam.start(); push(); cam.setAutoExposure(look.autoExposure); cam.setShape(shape) }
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

    // MARK: - on the picture: film speed, (recording time), torch, as glass buttons floating over it
    private var finderControls: some View {
        GlassGroup(spacing: 8) {
            HStack(alignment: .top) {
                Button { guard !recording else { return }; fps = fps == 18 ? 24 : 18; cam.setFPS(fps); tick() } label: {
                    VStack(spacing: -1) {
                        Text("\(fps)").font(R8.speed).kerning(0.11).monospacedDigit()
                        Text("fps").font(R8.b1)
                    }
                    .foregroundStyle(R8.text)
                    .frame(width: 44, height: 44)
                    .containerGlass(Circle())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Film speed \(fps). Press to change")
                Spacer()
                if recording { recBadge.padding(.top, 12) }
                Spacer()
                Button { cam.setTorch(!cam.torch); tick() } label: {
                    Image(systemName: cam.torch ? "bolt.fill" : "bolt").font(.system(size: 16, weight: .regular))
                        .foregroundStyle(cam.torch ? R8.accent : R8.text)
                        .frame(width: 44, height: 44)
                        .containerGlass(Circle())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel(cam.torch ? "Switch the light off" : "Switch the light on")
            }
        }
    }

    // MARK: - the picture
    private static let footerHeight: CGFloat = 48 + 8 + 44 + 8 + 80     // film strip, control row, shutter row

    /// The viewfinder (3 Dec): edge to edge, the full width of the screen (4:3's width) and as tall as a 16:9 picture,
    /// starting under the status bar. The picture always fills it; the controls float over its lower part.
    private func shotFrame(_ size: CGSize, top: CGFloat, bottom: CGFloat) -> CGRect {
        let w = size.width - 16, h = min(w * 16 / 9, size.height - top - 8 - max(bottom, 8))
        return CGRect(x: 8, y: top + 8, width: w, height: h)
    }
    /// The part of the screen between the top and the controls, for the zoom dial, the readings and 18 fps / torch.
    private func openArea(_ size: CGSize, top: CGFloat, bottom: CGFloat) -> CGRect {
        let to = size.height - max(bottom, 8) - 4 - Self.footerHeight - 8
        let box = shotFrame(size, top: top, bottom: bottom)
        return CGRect(x: box.minX, y: box.minY, width: box.width, height: max(0, min(to, box.maxY) - box.minY))
    }
    private func place(_ r: CGRect, in size: CGSize) {
        cam.renderer?.shotRect = CGRect(x: 0, y: 0, width: 1, height: 1)     // the picture fills the viewfinder
    }

    /// The live picture over the whole screen. Its gestures work anywhere the controls are not.
    private var finder: some View {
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
    }

    /// What sits on the shot itself: the zoom dial at its foot, the photo flash, and the contrast / light reading.
    private func shotOverlays(_ s: CGSize) -> some View {
        ZStack {
            Color.white.opacity(flash ? 0.7 : 0)
            if dialShown {
                ZoomDial(zoom: zoom).frame(width: s.width, height: min(s.height * 0.4, 150))
                    .padding(.bottom, 56).frame(maxHeight: .infinity, alignment: .bottom).transition(.opacity)
            }
            if let r = readout {
                VStack(spacing: 1) {
                    Text(r.label).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.7))
                    Text(r.value).font(.headline.monospacedDigit())
                }
                .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 8)
                .glass(RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: dialShown)
        .clipped()
        .allowsHitTesting(false)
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
            HStack(spacing: 0) {
                modeButton(video: true)
                modeButton(video: false)
            }
            .padding(4).frame(width: 96, height: 44).containerGlass(Capsule())
            shapeButton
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
            let inner = g.size.width - 8, slot = inner / 4
            let cx = { (z: CGFloat) in 4 + slot * (z - 1 + 0.5) }          // centre of the pill for a zoom
            let at = (zoom - 1)
            let label = abs(zoom - zoom.rounded()) < 0.05 ? "\(Int(zoom.rounded()))×" : String(format: "%.1f×", zoom)
            ZStack(alignment: .topLeading) {
                ForEach([1, 2, 3, 4], id: \.self) { n in
                    Text("\(n)×").font(R8.body).kerning(R8.bodyKern).monospacedDigit()
                        .foregroundStyle(R8.text.opacity(Double(min(1, abs(CGFloat(n - 1) - at) * 1.6))))
                        .position(x: cx(CGFloat(n)), y: g.size.height / 2)
                        .accessibilityElement().accessibilityLabel("Zoom \(n) times").accessibilityAddTraits(.isButton)
                        .accessibilityAction { zoomGoal = CGFloat(n) }
                }
                Text(label).font(R8.body).kerning(R8.bodyKern).monospacedDigit().foregroundStyle(R8.accent)
                    .padding(.horizontal, 12).frame(minWidth: 46).frame(height: 36)
                    .selectedLens()
                    .position(x: cx(zoom), y: g.size.height / 2)
                    .allowsHitTesting(false)
            }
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
                    zoom = max(1, min(4, d.z + dx / slot))           // follows the finger: one number's width is 1×
                    cam.setZoom(zoom)
                }
                .onEnded { v in
                    if let d = zoomDrag, !d.moved {
                        zoomGoal = CGFloat(max(1, min(4, Int((v.location.x - 4) / slot) + 1))); tick()
                    }
                    zoomDrag = nil
                })
        }
        .frame(height: 44)
        .containerGlass(Capsule())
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
                    if let t = shots.list.first?.thumb { Image(uiImage: t).resizable().scaledToFill() }
                    else { Circle().strokeBorder(R8.text, lineWidth: 1.5).frame(width: 20, height: 20) }
                }
                .frame(width: 48, height: 48).clipShape(Circle()).containerGlass(Circle())
            }
            .buttonStyle(GlassPress())
            .accessibilityLabel("Open clips and photos")
            shutter
            Button { guard !recording else { return }; cam.flip(); tick() } label: {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 17, weight: .regular)).foregroundStyle(R8.text)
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
                    .animation(.snappy(duration: 0.22), value: recording)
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
            Image(systemName: video ? "play.rectangle.fill" : "camera.fill").font(.system(size: 13))
                .foregroundStyle(on ? R8.accent : R8.text)
                .frame(width: 44, height: 36)
                .modifier(LensIf(on: on))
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

/// The lens on the selected button only.
private struct LensIf: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.selectedLens() } else { content }
    }
}

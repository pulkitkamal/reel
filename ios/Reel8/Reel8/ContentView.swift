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
    @State private var choosingShape = false
    @State private var fps = 18
    @State private var photoMode = false
    @State private var zoom: CGFloat = 1
    @State private var zoomStart: CGFloat?
    @State private var recording = false
    @State private var recStart = Date()
    @State private var readout: Readout?
    @State private var slideBase: Float = 0
    @State private var toast: String?
    @State private var flash = false
    @State private var showShots = false
    @State private var showMore = false

    struct Readout: Equatable { let label: String; let value: String }
    private var film: Film { Films.all[min(max(filmIndex, 0), Films.all.count - 1)] }
    private static let orange = Color(red: 1, green: 0.55, blue: 0.0)
    private static let panel = Color(white: 0.085)
    private static let chip = Color(white: 0.17)
    private static let shapes: [(String, CGFloat)] = [("1:1", 1), ("4:3", 4.0 / 3.0), ("16:9", 16.0 / 9.0)]   // height over width, upright
    private func ratio(_ s: String) -> CGFloat { Self.shapes.first { $0.0 == s }?.1 ?? 4.0 / 3.0 }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 10) {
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
                    .background(.ultraThinMaterial, in: Capsule())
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
        HStack(alignment: .top) {
            Button { guard !recording else { return }; fps = fps == 18 ? 24 : 18; cam.setFPS(fps); tick() } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(fps)").font(.system(size: 30, weight: .bold).width(.compressed)).monospacedDigit()
                    Text("fps").font(.system(size: 15))
                }
                .foregroundStyle(.white).padding(.leading, 12)
            }
            .accessibilityLabel("\(fps) frames a second")
            Spacer()
            if recording { recBadge.padding(.top, 8) }
            Spacer()
            Button { cam.setTorch(!cam.torch); tick() } label: {
                VStack(spacing: 6) {
                    Image(systemName: cam.torch ? "bolt.fill" : "bolt").font(.system(size: 20, weight: .regular))
                    Text("torch").font(.system(size: 15))
                }
                .foregroundStyle(cam.torch ? Self.orange : .white).padding(.trailing, 8)
            }
            .accessibilityLabel(cam.torch ? "Torch on" : "Torch off")
        }
        .frame(height: 56)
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
                                if zoomStart == nil { zoomStart = zoom }
                                zoom = min(4, max(1, (zoomStart ?? 1) * s)); cam.setZoom(zoom)
                                if end { zoomStart = nil }
                            },
                            onTap: { if choosingShape { withAnimation(.snappy) { choosingShape = false } } })
                    .frame(width: w, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(Color.white.opacity(flash ? 0.7 : 0).allowsHitTesting(false))
                    .overlay(Color.black.opacity(choosingShape ? 0.45 : 0).allowsHitTesting(false))
                if choosingShape { shapeChooser(width: min(g.size.width, g.size.height / ratio("16:9")), room: g.size) }
                if let r = readout {
                    VStack(spacing: 1) {
                        Text(r.label).font(.caption2).foregroundStyle(.secondary)
                        Text(r.value).font(.title3.weight(.medium).monospacedDigit())
                    }
                    .foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 9)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .allowsHitTesting(false)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .frame(maxHeight: .infinity)
    }

    /// While choosing: the three shapes drawn over the picture; tap one.
    private func shapeChooser(width w: CGFloat, room: CGSize) -> some View {
        ZStack {
            ForEach(Self.shapes.reversed(), id: \.0) { s in
                let h = w * s.1
                Button { withAnimation(.snappy) { shape = s.0; choosingShape = false }; tick() } label: {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(s.0 == shape ? Color.white : Color.white.opacity(0.45), lineWidth: s.0 == shape ? 1.5 : 1)
                        .background(Color.white.opacity(0.001))
                        .overlay(alignment: .bottomLeading) {
                            Text(s.0).font(.system(size: 14)).foregroundStyle(.white.opacity(0.85)).padding(.leading, 16).padding(.bottom, 14)
                        }
                        .frame(width: w, height: min(h, room.height))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shape \(s.0)")
            }
        }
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

    /// The strip: every film by name, the one in use in the middle; tap one to use it, tap the one in use for its settings.
    private var filmStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(Films.all.enumerated()), id: \.offset) { i, f in
                        let on = i == filmIndex
                        Button {
                            if on { showMore = true } else { guard !recording else { say("Stop recording to change film."); return }; withAnimation(.snappy) { filmIndex = i }; tick() }
                        } label: {
                            Text(f.name).font(.system(size: 17, weight: on ? .medium : .regular))
                                .foregroundStyle(on ? Self.orange : .white.opacity(0.75))
                                .padding(.horizontal, on ? 22 : 12).frame(height: 40)
                                .background { if on { Capsule().fill(Self.chip).overlay(Capsule().strokeBorder(.white.opacity(0.14))) } }
                        }
                        .buttonStyle(.plain)
                        .id(i)
                        .accessibilityLabel(on ? "\(f.name), in use. Its settings" : f.name)
                    }
                }
                .padding(.horizontal, 6)
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                         .init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            .frame(height: 52)
            .background(Self.panel, in: Capsule())
            .onAppear { proxy.scrollTo(filmIndex, anchor: .center) }
            .onChange(of: filmIndex) { _, i in withAnimation(.snappy) { proxy.scrollTo(i, anchor: .center) } }
        }
    }

    // MARK: - zoom, video or photo, shape
    private var controlRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach([1, 2, 3, 4], id: \.self) { z in
                    let on = abs(zoom - CGFloat(z)) < 0.05
                    Button { zoom = CGFloat(z); cam.rampZoom(zoom); tick() } label: {
                        Text("\(z)×").font(.system(size: 17)).foregroundStyle(on ? Self.orange : .white)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background { if on { Capsule().fill(Self.chip).overlay(Capsule().strokeBorder(.white.opacity(0.14))) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Zoom \(z) times")
                }
            }
            .padding(4).background(Self.panel, in: Capsule())

            HStack(spacing: 0) {
                modeButton(video: true)
                modeButton(video: false)
            }
            .padding(4).background(Self.panel, in: Capsule())

            Button { guard !recording else { return }; withAnimation(.snappy) { choosingShape.toggle() }; tick() } label: {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).strokeBorder(Self.orange, lineWidth: 1.8)
                        .frame(width: shape == "16:9" ? 11 : shape == "1:1" ? 15 : 13, height: shape == "1:1" ? 15 : 20)
                    Text(shape).font(.system(size: 17)).foregroundStyle(.white)
                }
                .padding(.horizontal, 16).frame(height: 52).background(choosingShape ? Self.chip : Self.panel, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Picture shape \(shape). Change it")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func modeButton(video: Bool) -> some View {
        let on = video != photoMode
        return Button { guard !recording else { return }; withAnimation(.snappy) { photoMode = !video }; tick() } label: {
            Image(systemName: video ? "play.rectangle.fill" : "camera.fill").font(.system(size: 18))
                .foregroundStyle(on ? Self.orange : .white)
                .frame(width: 48, height: 44)
                .background { if on { Capsule().fill(Self.chip).overlay(Capsule().strokeBorder(.white.opacity(0.14))) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(video ? "Video" : "Photo")
    }

    // MARK: - shots, shutter, flip
    private var bottomRow: some View {
        HStack {
            Button { showShots = true } label: {
                Group {
                    if let t = shots.list.first?.thumb { Image(uiImage: t).resizable().scaledToFill() }
                    else { Circle().strokeBorder(.white, lineWidth: 2).padding(13) }
                }
                .frame(width: 48, height: 48).background(Self.panel).clipShape(Circle())
            }
            .accessibilityLabel("Your shots")
            Spacer()
            shutter
            Spacer()
            Button { guard !recording else { return }; cam.flip(); tick() } label: {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 19, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 48, height: 48).background(Self.panel, in: Circle())
            }
            .accessibilityLabel("Front or back camera")
        }
        .padding(.horizontal, 60)
        .frame(height: 96)
    }

    private var shutter: some View {
        Button(action: shutterTap) {
            ZStack {
                Circle().fill(Color(white: 0.13)).frame(width: 90, height: 90)
                    .overlay(Circle().strokeBorder(.white.opacity(0.08)))
                RoundedRectangle(cornerRadius: recording ? 9 : 34, style: .continuous)
                    .fill(Self.orange)
                    .frame(width: recording ? 34 : 68, height: recording ? 34 : 68)
                    .animation(.snappy(duration: 0.22), value: recording)
            }
        }
        .accessibilityLabel(photoMode ? "Take a photo" : recording ? "Stop recording" : "Start recording")
    }

    private var recBadge: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let s = Int(ctx.date.timeIntervalSince(recStart))
            Text(String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60))
                .font(.system(size: 16, weight: .medium).monospacedDigit()).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 4).background(Color.red, in: RoundedRectangle(cornerRadius: 6))
        }
        .allowsHitTesting(false)
    }

    private func shutterTap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if choosingShape { withAnimation(.snappy) { choosingShape = false } }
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
        .padding(28).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func tick() { UISelectionFeedbackGenerator().selectionChanged() }
    private func say(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { if toast == s { toast = nil } } }
    }
}

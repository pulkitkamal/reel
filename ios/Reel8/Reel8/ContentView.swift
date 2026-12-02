import SwiftUI

/// Reel 8, Apple's way: it works like the iPhone camera. Three moments:
/// shooting, changing film (the next film slides in over the live picture) and shaping the look (one pad, one slider).
struct ContentView: View {
    @StateObject private var cam = CameraModel()
    @StateObject private var shots = Shots()
    @Environment(\.scenePhase) private var phase

    enum Mode { case shoot, films, shape }
    @State private var mode: Mode = .shoot
    @State private var filmIndex = UserDefaults.standard.integer(forKey: "film")
    @State private var look: Look = {
        if let d = UserDefaults.standard.data(forKey: "look2"), var l = try? JSONDecoder().decode(Look.self, from: d) { l.compare = false; return l }
        return Look()
    }()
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
    // changing film
    @State private var split: CGFloat = 1          // where the next film starts, as a share of the width (1 = none)
    @State private var splitLeft = false
    @State private var candidate: Int?

    struct Readout: Equatable { let label: String; let value: String }
    private var film: Film { Films.all[min(max(filmIndex, 0), Films.all.count - 1)] }
    private func filmAt(_ i: Int) -> Film { Films.all[(i + Films.all.count) % Films.all.count] }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, vh = w * 4 / 3
            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()
                VStack(spacing: 0) {
                    if mode != .shape { topBar.frame(height: 56).transition(.opacity) }
                    viewfinder(w: w).frame(width: w, height: vh)
                    ZStack {
                        switch mode {
                        case .shoot: shootControls
                        case .films: filmControls
                        case .shape: shapeControls
                        }
                    }
                    .frame(maxHeight: .infinity)
                    .animation(.snappy(duration: 0.25), value: mode)
                }
                if recording { recBadge.padding(.top, 14) }
                if let toast {
                    Text(toast).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.top, 56 + vh * 0.12).transition(.opacity).allowsHitTesting(false)
                }
                if cam.denied { deniedCard.frame(maxHeight: .infinity) }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(mode == .shape)
        .sheet(isPresented: $showMore) { MoreSheet(look: $look, cam: cam).presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
        .fullScreenCover(isPresented: $showShots) { ShotsGallery(shots: shots, say: say) }
        .onAppear { cam.start(); push(); cam.setAutoExposure(look.autoExposure) }
        .onChange(of: look) { _, l in
            push()
            var keep = l; keep.compare = false
            if let d = try? JSONEncoder().encode(keep) { UserDefaults.standard.set(d, forKey: "look2") }
        }
        .onChange(of: look.autoExposure) { _, on in cam.setAutoExposure(on) }
        .onChange(of: filmIndex) { _, i in push(); UserDefaults.standard.set(i, forKey: "film") }
        .onChange(of: phase) { _, p in
            if p == .active { cam.start() } else if p == .background { stopIfRecording(); cam.stop() }
        }
    }

    private func push() {
        var l = look; l.halation = look.glow
        cam.renderer?.look = l; cam.renderer?.film = film
    }

    // MARK: - top bar: film speed, film, the look
    private var topBar: some View {
        HStack {
            Button { guard !recording else { return }; fps = fps == 18 ? 24 : 18; cam.setFPS(fps); tick() } label: {
                HStack(spacing: 4) { Text("\(fps)").fontWeight(.semibold); Text("fps").foregroundStyle(.secondary) }
                    .font(.subheadline.monospacedDigit()).padding(.horizontal, 13).frame(height: 32)
                    .background(Color(white: 0.11), in: Capsule())
            }
            .accessibilityLabel("\(fps) frames a second")
            Spacer()
            Button { withAnimation(.snappy) { mode = mode == .films ? .shoot : .films } } label: {
                HStack(spacing: 6) {
                    Text(film.name).fontWeight(.medium)
                    Image(systemName: "chevron.down").font(.caption.weight(.bold)).rotationEffect(.degrees(mode == .films ? 180 : 0))
                }
                .font(.subheadline).padding(.horizontal, 14).frame(height: 32)
                .background(mode == .films ? Color.white.opacity(0.22) : Color(white: 0.11), in: Capsule())
            }
            .accessibilityLabel("Film: \(film.name). Change film")
            Spacer()
            Button { withAnimation(.snappy) { mode = .shape } } label: {
                Image(systemName: "sun.max.fill").font(.system(size: 15))
                    .frame(width: 32, height: 32).background(Color(white: 0.11), in: Circle())
            }
            .accessibilityLabel("Shape the look")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
    }

    // MARK: - the picture
    private func viewfinder(w: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            PreviewView(renderer: cam.renderer,
                        onSlideBegin: { s in slideBase = s == .contrast ? look.contrast : look.ev },
                        onSlide: slid,
                        onSlideEnd: hideReadout,
                        onSwipe: { d in
                            guard mode == .shoot else { return }
                            guard !recording else { say("Stop recording to change film."); return }
                            filmIndex = (filmIndex + d + Films.all.count) % Films.all.count
                            show("Film", film.name)
                        },
                        onHold: { on in look.compare = on; readout = on ? Readout(label: "Without the film", value: "Before") : nil },
                        onZoom: { s, end in
                            if zoomStart == nil { zoomStart = zoom }
                            zoom = min(5, max(1, (zoomStart ?? 1) * s)); cam.setZoom(zoom)
                            if end { zoomStart = nil }
                        },
                        onTap: { if mode == .shape { withAnimation(.snappy) { mode = .shoot } } },
                        onHDrag: { dx, end in if mode == .films { filmDrag(dx, end, w) } })
                .overlay(Color.white.opacity(flash ? 0.7 : 0).allowsHitTesting(false))

            if mode == .films && split < 1 { divider(w: w) }
            if mode == .shoot { zoomPills.padding(.bottom, 14) }
            if let r = readout {
                VStack(spacing: 1) {
                    Text(r.label).font(.caption2).foregroundStyle(.secondary)
                    Text(r.value).font(.title3.weight(.medium).monospacedDigit())
                }
                .foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 9)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
            }
        }
        .clipped()
    }

    private func divider(w: CGFloat) -> some View {
        let x = split * w
        return ZStack {
            Rectangle().fill(.white).frame(width: 1.5).shadow(color: .black.opacity(0.4), radius: 5)
            Image(systemName: "chevron.left.chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 42, height: 42).background(.ultraThinMaterial, in: Circle())
        }
        .frame(maxHeight: .infinity)
        .position(x: x, y: w * 2 / 3)
        .allowsHitTesting(false)
    }

    /// While choosing: drag left and the next film slides in from the right; drag right and the one before slides in from the left.
    private func filmDrag(_ dx: CGFloat, _ end: Bool, _ w: CGFloat) {
        guard !recording else { return }
        let f = min(1, abs(dx) / w)
        if end {
            if f > 0.35, let c = candidate {
                withAnimation(.easeOut(duration: 0.2)) { split = splitLeft ? 1 : 0 }
                filmIndex = (c + Films.all.count) % Films.all.count; tick()
            }
            split = 1; candidate = nil; cam.renderer?.preview = nil
            return
        }
        let left = dx > 0
        let c = filmIndex + (left ? -1 : 1)
        candidate = c; splitLeft = left
        split = left ? f : 1 - f
        cam.renderer?.preview = (filmAt(c), Float(split), left)
    }

    private var zoomPills: some View {
        HStack(spacing: 6) {
            ForEach([1, 2, 3], id: \.self) { z in
                let near = max(1, min(3, Int(zoom.rounded())))
                let on = near == z
                Text(on ? (abs(zoom - CGFloat(z)) < 0.05 ? "\(z)×" : String(format: "%.1f", zoom)) : "\(z)")
                    .font(.system(size: on ? 13 : 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(on ? Color.yellow : .white)
                    .frame(width: on ? 40 : 34, height: on ? 40 : 34)
                    .background(Color.black.opacity(on ? 0.7 : 0.5), in: Circle())
                    .onTapGesture { zoom = CGFloat(z); cam.rampZoom(zoom); tick() }
                    .accessibilityLabel("Zoom \(z) times").accessibilityAddTraits(.isButton)
            }
        }
        .padding(4)
        .background(.ultraThinMaterial.opacity(0.6), in: Capsule())
        // slide along the row to zoom smoothly
        .gesture(DragGesture(minimumDistance: 6)
            .onChanged { v in
                if zoomStart == nil { zoomStart = zoom }
                zoom = min(5, max(1, (zoomStart ?? 1) + v.translation.width / 60))
                cam.setZoom(zoom)
            }
            .onEnded { _ in zoomStart = nil })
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

    // MARK: - shooting
    private var shootControls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 26) {
                modeWord("PHOTO", on: photoMode) { photoMode = true }
                modeWord("VIDEO", on: !photoMode) { photoMode = false }
            }
            .padding(.top, 14)
            Spacer(minLength: 8)
            HStack {
                Button { showShots = true } label: {
                    Group {
                        if let t = shots.list.first?.thumb { Image(uiImage: t).resizable().scaledToFill() }
                        else { Color(white: 0.11) }
                    }
                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .accessibilityLabel("Your shots")
                Spacer()
                shutter
                Spacer()
                Button { guard !recording else { return }; cam.flip(); tick() } label: {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 19, weight: .medium)).foregroundStyle(.white)
                        .frame(width: 48, height: 48).background(Color(white: 0.11), in: Circle())
                }
                .accessibilityLabel("Front or back camera")
            }
            .padding(.horizontal, 36)
            Spacer(minLength: 8)
        }
    }

    private func modeWord(_ t: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { guard !recording else { return }; withAnimation(.snappy) { act() }; tick() } label: {
            Text(t).font(.system(size: 13, weight: .semibold)).kerning(0.8).foregroundStyle(on ? Color.yellow : .white.opacity(0.6))
        }
    }

    private var shutter: some View {
        Button(action: shutterTap) {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 76, height: 76)
                RoundedRectangle(cornerRadius: recording ? 7 : 31, style: .continuous)
                    .fill(photoMode ? Color.white : Color.red)
                    .frame(width: recording ? 30 : 62, height: recording ? 30 : 62)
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
            recStart = Date(); recording = true; mode = .shoot
            cam.renderer?.flashLeak()
        } else { say("Could not start recording.") }
    }

    private func stopIfRecording() {
        guard recording else { return }
        recording = false
        let name = film.name, f = fps
        cam.stopRecording { url in DispatchQueue.main.async { if let url { shots.addClip(url, film: name, fps: f) } } }
    }

    // MARK: - changing film
    private var filmControls: some View {
        let showing = candidate.map { split < 0.5 && !splitLeft || split > 0.5 && splitLeft ? filmAt($0) : film } ?? film
        let idx = Films.all.firstIndex(of: showing) ?? 0
        return VStack(spacing: 4) {
            Text(showing.name).font(.title2.weight(.semibold)).foregroundStyle(.white).padding(.top, 16)
            Text(showing.about).font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 7) {
                ForEach(Films.all.indices, id: \.self) { i in
                    Circle().fill(.white.opacity(i == idx ? 1 : 0.3)).frame(width: 6, height: 6)
                }
            }
            .padding(.top, 12)
            Spacer(minLength: 6)
            Button { withAnimation(.snappy) { mode = .shoot } } label: {
                Text("Done").font(.subheadline.weight(.semibold)).foregroundStyle(.yellow)
                    .padding(.horizontal, 18).frame(height: 34).background(Color(white: 0.11), in: Capsule())
            }
            Text("Swipe across the picture").font(.caption).foregroundStyle(.secondary).padding(.top, 8)
            Spacer(minLength: 6)
        }
    }

    // MARK: - shaping the look
    private var shapeControls: some View {
        VStack(spacing: 10) {
            Text(film.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.top, 12)
            HStack(spacing: 16) {
                Text("Clean").font(.caption).foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                LookPad(wear: Binding(get: { look.wear }, set: { look.setWear($0) }), light: $look.ev)
                Text("Worn").font(.caption).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            }
            Text("Darker  ↕  Brighter").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Text("Glow").font(.subheadline.weight(.medium)).foregroundStyle(.white)
                Slider(value: $look.glow, in: 0...1).tint(.white)
                Text("\(Int((look.glow * 100).rounded()))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
            }
            .padding(.horizontal, 34)
            HStack {
                Button("More") { showMore = true }.foregroundStyle(.white)
                Spacer()
                Button("Done") { withAnimation(.snappy) { mode = .shoot } }.fontWeight(.semibold).foregroundStyle(.yellow)
            }
            .font(.subheadline).padding(.horizontal, 34)
            Spacer(minLength: 0)
        }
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

/// The pad: left to right, clean to worn; up and down, brighter and darker. Double tap to centre it.
struct LookPad: View {
    @Binding var wear: Float
    @Binding var light: Float          // exposure, -2 ... +2
    private let size: CGFloat = 148

    var body: some View {
        let x = CGFloat(wear) * size, y = CGFloat(0.5 - light / 4) * size
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(white: 0.11))
            LinearGradient(colors: [.blue.opacity(0.08), .clear, .orange.opacity(0.14)], startPoint: .leading, endPoint: .trailing)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            Canvas { ctx, sz in
                for i in 0..<9 { for j in 0..<9 {
                    let p = CGPoint(x: 14 + CGFloat(i) * (sz.width - 28) / 8, y: 14 + CGFloat(j) * (sz.height - 28) / 8)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(.white.opacity(0.25)))
                } }
            }
            Circle().fill(.white).frame(width: 22, height: 22).shadow(color: .black.opacity(0.5), radius: 4, y: 1)
                .position(x: min(max(x, 14), size - 14), y: min(max(y, 14), size - 14))
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { v in
            wear = Float(min(max(v.location.x / size, 0), 1))
            light = (Float(0.5 - min(max(v.location.y / size, 0), 1)) * 4 * 10).rounded() / 10
        })
        .simultaneousGesture(TapGesture(count: 2).onEnded { wear = 0.5; light = 0 })
        .sensoryFeedback(.selection, trigger: Int(wear * 10) + Int(light * 10) * 100)
        .accessibilityElement().accessibilityLabel("Look pad")
        .accessibilityValue("Wear \(Int(wear * 100)), light \(String(format: "%.1f", light))")
    }
}

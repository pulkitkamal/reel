import SwiftUI

extension Color {
    static let ink = Color(red: 246/255, green: 236/255, blue: 216/255)     // #f6ecd8
    static let ink2 = Color(red: 154/255, green: 154/255, blue: 160/255)    // #9a9aa0
    static let panel = Color(red: 21/255, green: 21/255, blue: 21/255)      // #151515
    static let line = Color(red: 42/255, green: 42/255, blue: 42/255)       // #2a2a2a
    static let amber = Color(red: 1, green: 142/255, blue: 4/255)           // #ff8e04
    static let rec = Color(red: 1, green: 20/255, blue: 20/255)             // #ff1414
}

struct ContentView: View {
    @StateObject private var cam = CameraModel()
    @Environment(\.scenePhase) private var phase

    @State private var filmIndex = 0
    @State private var look = Look()
    @State private var fps = 18
    @State private var photoMode = false
    @State private var sheet: Sheet = .none
    @State private var recording = false
    @State private var recStart = Date()
    @State private var readout: (String, String)?
    @State private var slideBase: Float = 0
    @State private var zoom: CGFloat = 1
    @State private var zoomBase: CGFloat = 1
    @State private var toast: String?
    @State private var flash = false

    enum Sheet { case none, films, effects }
    private var film: Film { Films.all[filmIndex] }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 8) {
                picture
                switch sheet {
                case .films: filmStrip
                case .effects: effects
                case .none: EmptyView()
                }
                keys
                Spacer(minLength: 0)
                shutterRow
            }
            .padding(.horizontal, 4)
            if let toast {
                Text(toast).font(.system(size: 13)).foregroundStyle(Color.ink)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.panel)).transition(.opacity)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
            if cam.denied {
                Text("Reel 8 needs the camera. Turn it on in Settings › Reel 8.")
                    .multilineTextAlignment(.center).foregroundStyle(Color.ink).padding(32)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .onAppear { cam.start(); push() }
        .onChange(of: look) { _, _ in push() }
        .onChange(of: filmIndex) { _, _ in push() }
        .onChange(of: phase) { _, p in if p == .active { cam.start() } else if p == .background { stopIfRecording(); cam.stop() } }
    }

    private func push() { cam.renderer?.look = look; cam.renderer?.film = film }

    // MARK: the picture
    private var picture: some View {
        ZStack(alignment: .bottomLeading) {
            PreviewView(renderer: cam.renderer,
                        onSlideBegin: { s in slideBase = s == .contrast ? look.contrast : look.ev; sheetAway() },
                        onSlide: slid,
                        onSlideEnd: { hideReadout() },
                        onSwipe: { d in
                            guard !recording else { say("Stop recording to change film."); return }
                            filmIndex = (filmIndex + d + Films.all.count) % Films.all.count
                        },
                        onHold: { on in
                            look.compare = on
                            readout = on ? ("Without the film", "Before") : nil
                        },
                        onZoom: { s, end in
                            zoom = min(6, max(1, zoomBase * s)); cam.setZoom(zoom)
                            readout = ("Zoom", String(format: "%.1f×", zoom))
                            if end { zoomBase = zoom; hideReadout() }
                        })
                .aspectRatio(3/4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(Color.white.opacity(flash ? 0.6 : 0).clipShape(RoundedRectangle(cornerRadius: 12)).allowsHitTesting(false))

            Text(film.name)
                .font(.system(size: 30, weight: .regular)).kerning(-1.2)
                .foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 6)
                .padding(.leading, 18).padding(.bottom, 14)
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.15), value: filmIndex)

            if recording {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let s = Int(ctx.date.timeIntervalSince(recStart))
                    HStack(spacing: 6) {
                        Circle().fill(Color.rec).frame(width: 8, height: 8)
                        Text(String(format: "%d:%02d", s / 60, s % 60)).font(.system(size: 13).monospacedDigit())
                    }
                    .foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.5)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 14)
                .allowsHitTesting(false)
            }
            if let r = readout {
                VStack(spacing: 2) {
                    Text(r.0).font(.system(size: 10)).foregroundStyle(Color.ink2)
                    Text(r.1).font(.system(size: 24).italic().monospacedDigit()).foregroundStyle(.white)
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.panel.opacity(0.8)))
                .frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
            }
        }
        .aspectRatio(3/4, contentMode: .fit)
    }

    private func slid(_ s: PreviewUIView.Slide, _ d: Float) {
        if s == .contrast {
            look.contrast = (max(-1, min(1, slideBase + d * 2)) * 20).rounded() / 20
            let n = Int((look.contrast * 100).rounded())
            readout = ("Contrast", n > 0 ? "+\(n)" : n < 0 ? "−\(-n)" : "0")
        } else {
            look.ev = (max(-3, min(3, slideBase + d * 4)) * 10).rounded() / 10
            readout = ("Exposure", look.ev > 0 ? String(format: "+%.1f", look.ev) : look.ev < 0 ? String(format: "−%.1f", -look.ev) : "0.0")
        }
    }

    private func hideReadout() {
        let r = readout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if readout?.0 == r?.0 && !look.compare { withAnimation { readout = nil } } }
    }
    private func sheetAway() { }

    // MARK: films
    private var filmStrip: some View {
        ScrollViewReader { sv in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(Films.all.enumerated()), id: \.element.id) { i, f in
                        Button { filmIndex = i } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.name).font(.system(size: 13)).foregroundStyle(i == filmIndex ? Color.black : Color.ink)
                                Text(f.about).font(.system(size: 10)).lineLimit(1)
                                    .foregroundStyle(i == filmIndex ? Color.black.opacity(0.6) : Color.ink2)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10).frame(width: 150, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(i == filmIndex ? Color.amber : Color.panel))
                        }
                        .id(i)
                    }
                }
                .padding(.horizontal, 4)
            }
            .onAppear { sv.scrollTo(filmIndex, anchor: .center) }
        }
        .frame(height: 56)
    }

    // MARK: effects
    private var effects: some View {
        VStack(spacing: 10) {
            slider("Grain", $look.grain)
            slider("Halation", $look.halation)
            slider("Dark edges", $look.vignette)
            HStack(spacing: 4) {
                toggle("Gate sway", $look.weave)
                toggle("Flicker", $look.flicker)
            }
            Text("Tap a slider's name to put it back. Colour tables: spektrafilm by Andrea Volpato, CC BY-SA 4.0.")
                .font(.system(size: 10)).foregroundStyle(Color.ink2).multilineTextAlignment(.center)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.panel))
    }

    private func slider(_ name: String, _ v: Binding<Float>) -> some View {
        let def = Look()
        let back: Float = name == "Grain" ? def.grain : name == "Halation" ? def.halation : def.vignette
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name).font(.system(size: 13)).foregroundStyle(Color.ink).onTapGesture { v.wrappedValue = back }
                Spacer()
                Text("\(Int((v.wrappedValue * 100).rounded()))").font(.system(size: 13).italic().monospacedDigit()).foregroundStyle(Color.ink)
            }
            Slider(value: v, in: 0...1).tint(Color.amber)
        }
    }

    private func toggle(_ name: String, _ v: Binding<Bool>) -> some View {
        Toggle(isOn: v) { Text(name).font(.system(size: 13)).foregroundStyle(Color.ink) }
            .tint(Color.amber)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
    }

    // MARK: keys under the picture
    private var keys: some View {
        HStack {
            key("film", "film", on: sheet == .films) { sheet = sheet == .films ? .none : .films }
            key("slider.horizontal.3", "effects", on: sheet == .effects) { sheet = sheet == .effects ? .none : .effects }
            Button {
                guard !recording else { say("Stop recording first."); return }
                fps = fps == 18 ? 24 : 18; cam.setFPS(fps)
            } label: {
                VStack(spacing: 2) {
                    Text("\(fps)").font(.system(size: 22, weight: .semibold).monospacedDigit())
                    Text("fps").font(.system(size: 10))
                }.foregroundStyle(Color.ink).frame(maxWidth: .infinity)
            }
            key(photoMode ? "camera" : "video", photoMode ? "photo" : "video", on: false) {
                guard !recording else { return }
                photoMode.toggle()
            }
        }
        .padding(.vertical, 6)
    }

    private func key(_ icon: String, _ name: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 20))
                Text(name).font(.system(size: 10))
            }
            .foregroundStyle(on ? Color.amber : Color.ink).frame(maxWidth: .infinity)
        }
    }

    // MARK: shutter
    private var shutterRow: some View {
        HStack {
            Color.clear.frame(width: 64, height: 64)
            Spacer()
            Button(action: shutter) {
                ZStack {
                    Circle().stroke(Color.ink, lineWidth: 4).frame(width: 78, height: 78)
                    if photoMode {
                        Circle().fill(Color.ink).frame(width: 64, height: 64)
                    } else if recording {
                        RoundedRectangle(cornerRadius: 6).fill(Color.rec).frame(width: 30, height: 30)
                    } else {
                        Circle().fill(Color.rec).frame(width: 64, height: 64)
                    }
                }
            }
            .accessibilityLabel(photoMode ? "Take a photo" : recording ? "Stop recording" : "Start recording")
            Spacer()
            Text(cam.hdr ? "HDR" : "").font(.system(size: 10)).foregroundStyle(Color.ink2).frame(width: 64, height: 64)
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
    }

    private func shutter() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if photoMode {
            withAnimation(.easeOut(duration: 0.05)) { flash = true }
            withAnimation(.easeIn(duration: 0.25).delay(0.05)) { flash = false }
            cam.renderer?.takePhoto { img in
                guard let img else { DispatchQueue.main.async { say("Could not take the photo.") }; return }
                Recorder.saveToPhotos(image: img) { ok in DispatchQueue.main.async { say(ok ? "Saved to Photos" : "Allow Photos in Settings to save.") } }
            }
            return
        }
        if recording {
            recording = false
            cam.stopRecording { ok in DispatchQueue.main.async { say(ok ? "Saved to Photos" : "Could not save the clip.") } }
        } else if cam.startRecording(fps: fps) {
            recStart = Date(); recording = true; sheet = .none
        } else { say("Could not start recording.") }
    }

    private func stopIfRecording() {
        if recording { recording = false; cam.stopRecording { _ in } }
    }

    private func say(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { if toast == s { toast = nil } } }
    }
}

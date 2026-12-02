import SwiftUI
import AVKit

/// The same screens as the web app: the camera, then Films, Effects, Your shots and Settings under a tab bar.
struct ContentView: View {
    @StateObject private var cam = CameraModel()
    @StateObject private var shots = Shots()
    @Environment(\.scenePhase) private var phase

    enum Tab { case camera, films, fx, shots, settings }
    enum Lab { case look, wear, extras }

    @State private var tab: Tab = .camera
    @State private var lab: Lab = .look
    @State private var fam = "all"
    @State private var filmIndex = UserDefaults.standard.integer(forKey: "film")
    @State private var look: Look = {
        if let d = UserDefaults.standard.data(forKey: "look"), var l = try? JSONDecoder().decode(Look.self, from: d) { l.compare = false; return l }
        return Look()
    }()
    @State private var undo: [UndoStep] = []
    @State private var fps = 18
    @State private var photoMode = false
    @State private var zoom: CGFloat = 1
    @State private var zoomBase: CGFloat = 1
    @State private var recording = false
    @State private var recStart = Date()
    @State private var readout: Readout?
    @State private var slideBase: Float = 0
    @State private var toast: String?
    @State private var flash = false
    @State private var hint = false
    @State private var viewing: UUID?
    @State private var shotKind = "all"

    struct UndoStep { let look: Look; let film: Int }
    struct Readout: Equatable { let label: String; let value: String }

    private var film: Film { Films.all[min(max(filmIndex, 0), Films.all.count - 1)] }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let id = viewing, shots.list.contains(where: { $0.id == id }) {
                ShotViewer(shots: shots, id: id, close: { viewing = nil }, say: say)
            } else if tab == .camera {
                cameraScreen
            } else {
                VStack(spacing: 4) {
                    switch tab {
                    case .films: picture(small: true); filmsPanel
                    case .fx: picture(small: true); fxPanel
                    case .shots: shotsScreen
                    default: settingsScreen
                    }
                    tabBar
                }
                .padding(.horizontal, 4)
            }
            if let toast {
                Text(toast).body5()
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.k2))
                    .transition(.opacity)
                    .frame(maxHeight: .infinity, alignment: .center).allowsHitTesting(false)
            }
            if cam.denied {
                VStack(spacing: 8) {
                    Text("Reel 8 needs the camera").title5()
                    Text("Turn it on in Settings › Reel 8.").body5(.t2)
                }.padding(32).background(RoundedRectangle(cornerRadius: 12).fill(Color.k2))
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .onAppear { cam.start(); push(); startHint() }
        .onChange(of: look) { _, l in
            push()
            var keep = l; keep.compare = false
            if let d = try? JSONEncoder().encode(keep) { UserDefaults.standard.set(d, forKey: "look") }
        }
        .onChange(of: look.autoExposure) { _, on in cam.setAutoExposure(on) }
        .onChange(of: filmIndex) { _, i in push(); UserDefaults.standard.set(i, forKey: "film") }
        .onChange(of: phase) { _, p in
            if p == .active { cam.start() } else if p == .background { stopIfRecording(); cam.stop() }
        }
    }

    private func push() { cam.renderer?.look = look; cam.renderer?.film = film }
    private func keepUndo() { undo.append(UndoStep(look: look, film: filmIndex)); if undo.count > 40 { undo.removeFirst() } }

    // MARK: - the picture (on the camera, and smaller above Films and Effects)
    private func picture(small: Bool) -> some View {
        ZStack(alignment: .bottomLeading) {
            PreviewView(renderer: cam.renderer,
                        onSlideBegin: { s in keepUndo(); slideBase = s == .contrast ? look.contrast : look.ev; slideLearnt() },
                        onSlide: slid,
                        onSlideEnd: hideReadout,
                        onSwipe: { d in
                            guard !recording else { say("Stop recording to change film."); return }
                            keepUndo(); filmIndex = (filmIndex + d + Films.all.count) % Films.all.count
                            showReadout("Film", Films.all[filmIndex].name)
                        },
                        onHold: { on in look.compare = on; readout = on ? Readout(label: "Without effects", value: "Before") : nil },
                        onZoom: { s, end in
                            zoom = min(4, max(1, zoomBase * s)); cam.setZoom(zoom)
                            readout = Readout(label: "Zoom", value: String(format: "%.1f×", zoom))
                            if end { zoomBase = zoom; hideReadout() }
                        },
                        onTap: { if small { withAnimation(.easeOut(duration: 0.2)) { tab = .camera } } })
                .overlay(Color.white.opacity(flash ? 0.6 : 0).allowsHitTesting(false))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // the film's name (and on the sheets its one line, undo, compare and put back)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(film.name).font(Type5.sans(small ? 24 : 32)).kerning(small ? -0.96 : -1.3).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 6)
                    if small && tab == .films { Text(film.about).body5().shadow(color: .black.opacity(0.4), radius: 4) }
                }
                .allowsHitTesting(false)
                Spacer()
                if small {
                    HStack(spacing: 18) {
                        Button { doUndo() } label: { Ic("ic_undo", color: undo.isEmpty ? .white.opacity(0.35) : .white) }.disabled(undo.isEmpty)
                            .accessibilityLabel("Undo")
                        Ic("ic_compare").gesture(DragGesture(minimumDistance: 0)
                            .onChanged { _ in if !look.compare { look.compare = true } }
                            .onEnded { _ in look.compare = false })
                            .accessibilityLabel("Hold to compare")
                        Button { keepUndo(); look = look.resetEffects(); say("Effects put back") } label: { Ic("ic_reset") }
                            .accessibilityLabel("Put the effects back")
                    }
                    .buttonStyle(Press5())
                }
            }
            .padding(.horizontal, 18).padding(.bottom, small ? 16 : 70)

            if !small { zoomRow.padding(.horizontal, 12).padding(.bottom, 12) }

            if small {
                Button { withAnimation(.easeOut(duration: 0.2)) { tab = .camera } } label: {
                    Ic("ic_back").frame(width: 44, height: 44).background(Circle().fill(Color.black.opacity(0.45)))
                }
                .buttonStyle(Press5())
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityLabel("Back to the camera")
            }

            if recording {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let s = Int(ctx.date.timeIntervalSince(recStart))
                    HStack(spacing: 6) {
                        Circle().fill(Color.rec).frame(width: 8, height: 8)
                        Text(String(format: "%d:%02d", s / 60, s % 60)).font(Type5.mono(13))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.5)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 14)
                .allowsHitTesting(false)
            }
            if hint && !small { slideHint }
            if let r = readout {
                VStack(spacing: 2) {
                    Text(r.label).small5()
                    Text(r.value).font(Type5.mono(24)).italic().foregroundStyle(.white)
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.k2.opacity(0.8)))
                .frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
            }
        }
        .frame(maxHeight: small ? UIScreen.main.bounds.height * 0.46 : .infinity)
    }

    private var slideHint: some View {
        HStack(spacing: 0) {
            ForEach(["Contrast", "Exposure"], id: \.self) { n in
                VStack(spacing: 2) {
                    Image(systemName: "arrow.up.and.down").font(.system(size: 18)).foregroundStyle(Color.ink)
                    Text(n).body5(.ink)
                    Text("slide up or down").small5(.ink.opacity(0.75))
                }
                .shadow(color: .black.opacity(0.6), radius: 4).frame(maxWidth: .infinity)
            }
        }
        .frame(maxHeight: .infinity).allowsHitTesting(false).transition(.opacity)
    }

    private func startHint() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "slid"), d.integer(forKey: "slidN") < 3 else { return }
        d.set(d.integer(forKey: "slidN") + 1, forKey: "slidN")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { withAnimation { hint = true } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) { withAnimation { hint = false } }
    }
    private func slideLearnt() { UserDefaults.standard.set(true, forKey: "slid"); if hint { withAnimation { hint = false } } }

    private func slid(_ s: PreviewUIView.Slide, _ d: Float) {
        if s == .contrast {
            look.contrast = (max(-1, min(1, slideBase + d * 2)) * 20).rounded() / 20
            let n = Int((look.contrast * 100).rounded())
            readout = Readout(label: "Contrast", value: n > 0 ? "+\(n)" : n < 0 ? "−\(-n)" : "0")
        } else {
            look.ev = (max(-3, min(3, slideBase + d * 4)) * 10).rounded() / 10
            readout = Readout(label: "Exposure", value: look.ev > 0 ? String(format: "+%.1f", look.ev) : look.ev < 0 ? String(format: "−%.1f", -look.ev) : "0.0")
        }
    }
    private func showReadout(_ a: String, _ b: String) { readout = Readout(label: a, value: b); hideReadout() }
    private func hideReadout() {
        let r = readout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if readout == r && !look.compare { withAnimation { readout = nil } } }
    }
    private func doUndo() {
        guard let u = undo.popLast() else { return }
        var l = u.look; l.compare = false; look = l; filmIndex = u.film
    }

    // MARK: - camera screen
    private var cameraScreen: some View {
        VStack(spacing: 0) {
            picture(small: false).padding(.horizontal, 4)
            keysRow.frame(height: 72)
            shutterRow.frame(height: 108)
        }
    }

    private var zoomRow: some View {
        HStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach([1, 2, 3, 4], id: \.self) { z in
                    let on = Int(zoom.rounded()) == z
                    Button { zoom = CGFloat(z); zoomBase = zoom; cam.setZoom(zoom) } label: {
                        Text("\(z)×").font(Type5.sans(13)).foregroundStyle(on ? Color.amber : .white)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(Capsule().fill(on ? Color.k3 : .clear))
                    }
                    .accessibilityLabel("Zoom \(z) times")
                }
            }
            .padding(3).background(Capsule().fill(Color.k2.opacity(0.92)))
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { p in
                    let on = photoMode == p
                    Button { if !recording { photoMode = p } } label: {
                        Ic(p ? "ic_photo" : "ic_video", size: 22, color: on ? .amber : .white)
                            .frame(width: 52, height: 36)
                            .background(Capsule().fill(on ? Color.k3 : .clear))
                    }
                    .accessibilityLabel(p ? "Photo" : "Video")
                }
            }
            .padding(3).background(Capsule().fill(Color.k2.opacity(0.92)))
        }
        .buttonStyle(Press5())
    }

    private var keysRow: some View {
        HStack {
            key("ic_film", "film") { tab = .films }
            key("ic_fx", "effects") { tab = .fx }
            Button {
                guard !recording else { say("Stop recording first."); return }
                fps = fps == 18 ? 24 : 18; cam.setFPS(fps)
            } label: {
                VStack(spacing: 0) {
                    Text("\(fps)").font(Type5.mono(26)).fontWeight(.medium).foregroundStyle(.white)
                    Text("fps").small5(.white)
                }.frame(maxWidth: .infinity)
            }
            .accessibilityLabel("\(fps) frames a second")
            key("ic_torch", "torch", on: cam.torch) { cam.setTorch(!cam.torch) }
        }
        .buttonStyle(Press5())
        .padding(.horizontal, 20)
    }

    private func key(_ icon: String, _ name: String, on: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(spacing: 6) {
                Ic(icon, color: on ? .amber : .white)
                Text(name).small5(on ? .amber : .white)
            }.frame(maxWidth: .infinity)
        }
    }

    private var shutterRow: some View {
        HStack {
            Button { tab = .shots } label: {
                ZStack {
                    Circle().fill(Color.k2).frame(width: 60, height: 60)
                    if let t = shots.list.first?.thumb {
                        Image(uiImage: t).resizable().scaledToFill().frame(width: 40, height: 40).clipShape(Circle())
                    } else {
                        Circle().stroke(Color.white, lineWidth: 1.6).frame(width: 26, height: 26)
                    }
                }
            }
            .accessibilityLabel("Your shots")
            Spacer()
            Button(action: shutter) {
                ZStack {
                    Circle().stroke(Color.ink, lineWidth: 5).frame(width: 86, height: 86)
                    if photoMode {
                        Circle().fill(Color.ink).frame(width: 70, height: 70)
                    } else if recording {
                        RoundedRectangle(cornerRadius: 8).fill(Color.rec).frame(width: 34, height: 34)
                    } else {
                        Circle().fill(Color.rec).frame(width: 70, height: 70)
                    }
                }
            }
            .accessibilityLabel(photoMode ? "Take a photo" : recording ? "Stop recording" : "Start recording")
            Spacer()
            Button { guard !recording else { return }; cam.flip() } label: {
                Ic("ic_flip", size: 22).frame(width: 60, height: 60).background(Circle().fill(Color.k2))
            }
            .accessibilityLabel("Front or back camera")
        }
        .buttonStyle(Press5())
        .padding(.horizontal, 36)
    }

    private func shutter() {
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
            cam.stopRecording { url in
                DispatchQueue.main.async {
                    if let url { shots.addClip(url, film: name, fps: f) } else { say("Could not keep the clip.") }
                }
            }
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

    // MARK: - Films
    private var filmsPanel: some View {
        let list = Array(Films.all.enumerated()).filter { fam == "all" || $0.element.family == fam }
        return VStack(spacing: 4) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("current film").small5().padding(.top, 14)
                    Text(film.name).title5().padding(.bottom, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 10) {
                        ForEach(list, id: \.element.id) { item in
                            filmCard(item.offset, item.element)
                        }
                    }
                    .padding(.bottom, 14)
                }
                .padding(.horizontal, 12)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.k2))
            HStack {
                ForEach(Films.families, id: \.0) { fk in
                    Button { fam = fk.0 } label: {
                        Text(fk.1).body5(fam == fk.0 ? .amber : .white).frame(maxWidth: .infinity, minHeight: 52)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.k2))
        }
    }

    private func filmCard(_ i: Int, _ f: Film) -> some View {
        Button { keepUndo(); filmIndex = i } label: {
            VStack(alignment: .leading, spacing: 4) {
                Color.k3.aspectRatio(4/3, contentMode: .fit)
                    .overlay(Image(f.still).resizable().scaledToFill())
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(i == filmIndex ? Color.amber : .clear, lineWidth: 2))
                    .overlay(alignment: .topTrailing) {
                        if i == filmIndex {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                                .frame(width: 20, height: 20).background(Circle().fill(Color.amber)).padding(6)
                        }
                    }
                Text(f.name).small5(i == filmIndex ? .amber : .t2)
            }
        }
        .buttonStyle(Press5())
        .accessibilityLabel(f.name + ", " + f.about)
    }

    // MARK: - Effects
    private var fxPanel: some View {
        VStack(spacing: 4) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 4) {
                    if lab == .extras {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Picture").small5().padding(.horizontal, 2).padding(.top, 2)
                            Tile5(icon: "ic_leak", name: "Light leak", on: $look.leak)
                            Tile5(icon: "ic_ae", name: "Auto exposure", on: $look.autoExposure)
                        }
                        .padding(4)
                    } else {
                        ForEach(lab == .look ? Rul.look : Rul.wear) { r in
                            Ruler(rul: r, value: Binding(get: { look[keyPath: r.key] }, set: { look[keyPath: r.key] = $0 }), onBegin: keepUndo)
                        }
                        Text("Tap a slider twice to put it back.").small5().padding(.vertical, 8)
                    }
                }
                .padding(.vertical, 8)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(lab == .extras ? Color.clear : Color.k2))
            HStack {
                labTab(.look, "ic_look", "Look")
                labTab(.wear, "ic_wear", "Wear")
                labTab(.extras, "ic_extras", "Extras")
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.k2))
        }
    }

    private func labTab(_ l: Lab, _ icon: String, _ name: String) -> some View {
        Button { lab = l } label: {
            VStack(spacing: 6) {
                Ic(icon, color: lab == l ? .amber : .white)
                Text(name).font(Type5.sans(15)).foregroundStyle(.white)
            }.frame(maxWidth: .infinity, minHeight: 72)
        }
        .buttonStyle(Press5())
    }

    // MARK: - Your shots
    private var shotsScreen: some View {
        let list = shots.list.filter { shotKind == "all" || (shotKind == "clips" && !$0.isPhoto) || (shotKind == "photos" && $0.isPhoto) || (shotKind == "saved" && $0.saved) }
        let nc = shots.list.filter { !$0.isPhoto }.count, np = shots.list.count - nc
        return VStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your shots").title5()
                Text("\(nc) \(nc == 1 ? "clip" : "clips") · \(np) \(np == 1 ? "photo" : "photos")").small5()
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.top, 24).padding(.bottom, 12)
            ScrollView(showsIndicators: false) {
                if list.isEmpty {
                    Text(shots.list.isEmpty ? "Nothing here yet. Press the shutter to take a photo or film a clip." : "Nothing here yet.")
                        .body5(.t2).multilineTextAlignment(.center).padding(40)
                } else {
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(0..<2, id: \.self) { col in
                            LazyVStack(spacing: 4) { ForEach(column(list, col)) { s in shotTile(s) } }
                        }
                    }
                }
            }
            VStack(spacing: 4) {
                HStack {
                    ForEach([("all", "All"), ("clips", "Clips"), ("photos", "Photos"), ("saved", "Saved")], id: \.0) { k in
                        Button { shotKind = k.0 } label: { Text(k.1).body5(shotKind == k.0 ? .amber : .white).frame(maxWidth: .infinity, minHeight: 40) }
                    }
                }
                Text("Your shots stay here until you delete them. Save the ones you want to Photos.").small5().padding(.bottom, 10)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.k2))
        }
    }

    /// Two columns like Pinterest: each shot goes to the shorter column.
    private func column(_ list: [Shot], _ col: Int) -> [Shot] {
        var h: [CGFloat] = [0, 0], out: [[Shot]] = [[], []]
        for s in list { let k = h[0] <= h[1] ? 0 : 1; out[k].append(s); h[k] += 1 / max(s.aspect, 0.3) }
        return out[col]
    }

    private func shotTile(_ s: Shot) -> some View {
        ZStack(alignment: .bottom) {
            Button { viewing = s.id } label: {
                Group {
                    if let t = s.thumb { Image(uiImage: t).resizable().scaledToFill() } else { Color.k3 }
                }
                .frame(maxWidth: .infinity).aspectRatio(s.aspect, contentMode: .fit).clipped()
            }
            .buttonStyle(Press5())
            HStack {
                if !s.isPhoto { Text(String(format: "%d:%02d", Int(s.secs) / 60, Int(s.secs) % 60)).font(Type5.mono(12)).foregroundStyle(.white).shadow(radius: 3) }
                Spacer()
                Button { if !s.saved { shots.save(s) { ok in say(ok ? "Saved to Photos" : "Allow Photos in Settings to save.") } } } label: {
                    Group {
                        if s.saved { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.black) }
                        else { Ic("ic_down", size: 18) }
                    }
                    .frame(width: 34, height: 34).background(Circle().fill(s.saved ? Color.amber : Color.black.opacity(0.55)))
                }
                .accessibilityLabel(s.saved ? "Saved" : "Save to Photos")
            }
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Settings
    private var settingsScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Settings").title5().padding(.horizontal, 12).padding(.top, 40).padding(.bottom, 16)
                group("Shooting") {
                    row("Camera", cam.front ? "Front" : "Back", chevron: true) { cam.flip() }
                    row("HDR picture", cam.hdr ? "On" : "Not on this phone")
                }
                group("Help") {
                    row("Slide on the picture", "Contrast · Exposure")
                    row("Hold the picture", "Compare")
                    row("Zoom", "Pinch")
                }
                group("About") {
                    row("Version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    row("Films", "\(Films.all.count)")
                    Text("Everything stays on this phone. The film colours use tables made with spektrafilm by Andrea Volpato (CC BY-SA 4.0).")
                        .small5().padding(16)
                }
            }
        }
    }

    private func group<C: View>(_ name: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).small5().padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
            c()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.k2))
    }

    private func row(_ a: String, _ b: String, chevron: Bool = false, _ act: (() -> Void)? = nil) -> some View {
        Button { act?() } label: {
            HStack {
                Text(a).body5()
                Spacer()
                Text(b).body5(.t2)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.t2) }
            }
            .padding(.horizontal, 16).frame(minHeight: 48)
            .overlay(alignment: .top) { Rectangle().fill(Color.line5).frame(height: 1).padding(.leading, 16) }
        }
        .disabled(act == nil)
    }

    // MARK: - tab bar
    private var tabBar: some View {
        HStack {
            tabBtn(.films, "ic_film", "Films")
            tabBtn(.fx, "ic_fx", "Effects")
            tabBtn(.shots, "ic_shots", "Your shots")
            tabBtn(.settings, "ic_settings", "Settings")
        }
        .frame(height: 64).padding(.bottom, 2)
    }
    private func tabBtn(_ t: Tab, _ icon: String, _ name: String) -> some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { tab = t } } label: {
            Ic(icon, color: tab == t ? .black : .white)
                .frame(width: 58, height: 50)
                .background(RoundedRectangle(cornerRadius: 10).fill(tab == t ? Color.amber : .clear))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(Press5())
        .accessibilityLabel(name)
    }

    private func say(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { if toast == s { toast = nil } } }
    }
}

/// One shot on its own screen: swipe for the next one, share, save, delete.
struct ShotViewer: View {
    @ObservedObject var shots: Shots
    @State var id: UUID
    let close: () -> Void
    let say: (String) -> Void
    @State private var player: AVPlayer?
    @State private var drag: CGFloat = 0

    private var shot: Shot? { shots.list.first { $0.id == id } }

    var body: some View {
        VStack(spacing: 4) {
            if let s = shot {
                ZStack(alignment: .top) {
                    Group {
                        if s.isPhoto, let im = UIImage(contentsOfFile: s.url.path) {
                            Image(uiImage: im).resizable().scaledToFit()
                        } else if let p = player {
                            VideoPlayer(player: p)
                        } else { Color.k1 }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.k1)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .offset(x: drag * 0.35)
                    .simultaneousGesture(DragGesture(minimumDistance: 20)
                        .onChanged { v in if abs(v.translation.width) > abs(v.translation.height) { drag = v.translation.width } }
                        .onEnded { v in
                            let dx = v.translation.width
                            withAnimation(.easeOut(duration: 0.18)) { drag = 0 }
                            if abs(dx) > 60 && abs(dx) > abs(v.translation.height) { step(dx < 0 ? 1 : -1) }
                        })
                    HStack {
                        Button(action: { player?.pause(); close() }) {
                            Ic("ic_back").frame(width: 44, height: 44).background(Circle().fill(Color.black.opacity(0.45)))
                        }
                        .accessibilityLabel("Back")
                        Spacer()
                        HStack(spacing: 22) {
                            ShareLink(item: s.url) { Ic("ic_share") }
                            Button { save(s) } label: { Ic("ic_down") }.accessibilityLabel("Save to Photos")
                            Button { remove(s) } label: { Ic("ic_delete") }.accessibilityLabel("Delete")
                        }
                        .padding(.horizontal, 18).frame(height: 44).background(Capsule().fill(Color.black.opacity(0.45)))
                    }
                    .buttonStyle(Press5())
                    .padding(12)
                }
                HStack {
                    Text(s.film + (s.isPhoto ? " · photo" : " · \(s.fps) fps")).body5()
                    Spacer()
                    Text(s.date.formatted(date: .omitted, time: .shortened)).body5(.t2)
                }
                .padding(.horizontal, 18).frame(height: 52).background(RoundedRectangle(cornerRadius: 12).fill(Color.k2))
                Button { save(s) } label: {
                    Text(s.saved ? "Saved" : "Save to Photos").font(Type5.sans(15, medium: true)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 56).background(RoundedRectangle(cornerRadius: 12).fill(Color.amber))
                }
                .buttonStyle(Press5())
            }
        }
        .padding(.horizontal, 4)
        .onAppear(perform: load)
        .onDisappear { player?.pause() }
    }

    private func neighbour(_ d: Int) -> Shot? {
        guard let i = shots.list.firstIndex(where: { $0.id == id }) else { return nil }
        let j = i + d
        return shots.list.indices.contains(j) ? shots.list[j] : nil
    }
    private func step(_ d: Int) { if let n = neighbour(d) { id = n.id; load() } }
    private func load() {
        player?.pause()
        if let s = shot, !s.isPhoto { player = AVPlayer(url: s.url) } else { player = nil }
    }
    private func remove(_ s: Shot) {
        let next = neighbour(1) ?? neighbour(-1)
        player?.pause()
        shots.delete(s)
        if let n = next { id = n.id; load() } else { close() }
    }
    private func save(_ s: Shot) {
        guard !s.saved else { return }
        shots.save(s) { ok in say(ok ? "Saved to Photos" : "Allow Photos in Settings to save.") }
    }
}

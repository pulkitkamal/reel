import SwiftUI
import AVKit

/// Your shots, like the Photos app: a grid of squares; tap one to see it, swipe between them.
struct ShotsGallery: View {
    @ObservedObject var shots: Shots
    let say: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var open: UUID?

    /// (4 Dec, Pulkit) the same wall as My films: two columns, two heights in a steady pattern
    private func masonry(_ list: [Shot]) -> [[(shot: Shot, h: CGFloat)]] {
        var cols: [[(shot: Shot, h: CGFloat)]] = [[], []]
        for (k, s) in list.enumerated() { let c = k % 2; cols[c].append((s, FilmPicker.height(row: cols[c].count, col: c))) }
        return cols
    }

    private func tile(_ s: Shot, _ h: CGFloat) -> some View {
        Button { open = s.id } label: {
            Color(white: 0.1).frame(maxWidth: .infinity).frame(height: h)
                .overlay { if let t = s.thumb { Image(uiImage: t).resizable().scaledToFill() } }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if !s.isPhoto {
                        Text(String(format: "%d:%02d", Int(s.secs) / 60, Int(s.secs) % 60))
                            .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(.white)
                            .shadow(radius: 2).padding(8)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if s.saved { Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(.white).shadow(radius: 2).padding(8) }
                }
        }
        .buttonStyle(GlassPress())
        .contextMenu {                                   // hold a tile: share, save or delete without opening it (3 Dec)
            ShareLink(item: s.url) { Label("Share", systemImage: "square.and.arrow.up") }
            if !s.saved {
                Button { shots.save(s) { ok in say(ok ? "Saved to Photos" : "Allow Photos in Settings to save.") } } label: {
                    Label("Save to Photos", systemImage: "square.and.arrow.down")
                }
            }
            Button(role: .destructive) { withAnimation(.snappy) { shots.delete(s) } } label: { Label("Delete", systemImage: "trash") }
        } preview: {
            if let t = s.thumb { Image(uiImage: t).resizable().scaledToFit().frame(maxWidth: 320) }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Shots").font(.title2.weight(.semibold))
                        Text(shots.list.count == 1 ? "1 shot" : "\(shots.list.count) shots").font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                    }
                    Spacer()
                    Button { dismiss() } label: { Text("Camera").font(.body.weight(.semibold)).foregroundStyle(R8.accent) }
                }
                .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 2)
                ScrollView {
                    if shots.list.isEmpty {
                        ContentUnavailableView("No shots yet", systemImage: "film", description: Text("Press the shutter to film a clip or take a photo."))
                            .padding(.top, 120)
                    } else {
                        let cols = masonry(shots.list)
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(0..<2, id: \.self) { c in
                                LazyVStack(spacing: 8) {
                                    ForEach(cols[c], id: \.shot.id) { e in tile(e.shot, e.h) }
                                }
                            }
                        }
                        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 48)
                    }
                }
                .mask(VStack(spacing: 0) {                          // fades into black at the top and the foot
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 28)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 56)
                })
                .ignoresSafeArea(edges: .bottom)
            }
            .foregroundStyle(R8.text)
            .background(Color.black.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $open) { id in ShotPager(shots: shots, start: id, say: say) }
        }
        .preferredColorScheme(.dark)
    }
}

/// One shot full screen; swipe sideways for the next.
struct ShotPager: View {
    @ObservedObject var shots: Shots
    @State var current: UUID
    let say: (String) -> Void
    @State private var asking = false
    @State private var chrome = true                     // tap the shot to hide everything else, full screen
    @Environment(\.dismiss) private var dismiss

    init(shots: Shots, start: UUID, say: @escaping (String) -> Void) {
        self.shots = shots; self._current = State(initialValue: start); self.say = say
    }

    private var shot: Shot? { shots.list.first { $0.id == current } }

    // (4 Dec, Pulkit) made to match the rest: the film's name and the real film it is based on, an orange Done,
    // the shot with rounded corners, and Share / Save / Delete in words under it.
    private func pill(_ title: String, _ icon: String, tint: Color = R8.text) -> some View {
        Label(title, systemImage: icon).font(.subheadline.weight(.medium)).labelStyle(.titleAndIcon)
            .foregroundStyle(tint)
            .padding(.horizontal, 14).frame(height: 38)
            .background(Capsule().fill(Color.white.opacity(0.1)))
    }

    private var header: some View {
        let film = Films.all.first { $0.name.lowercased() == (shot?.film ?? "").lowercased() }
        let stock = film.flatMap { FilmHeader.split($0.about).stock }
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text((shot?.film ?? "").capitalized).font(.title2.weight(.semibold))
                HStack(spacing: 8) {
                    if let stock {
                        Text(stock.uppercased()).font(.system(size: 10.5, weight: .medium, design: .monospaced)).kerning(0.6).foregroundStyle(R8.accent)
                    }
                    if let s = shot {
                        Text(s.isPhoto ? "Photo" : String(format: "Clip %d:%02d", Int(s.secs) / 60, Int(s.secs) % 60))
                            .font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                    }
                }
            }
            Spacer()
            Button { dismiss() } label: { Text("Done").font(.body.weight(.semibold)).foregroundStyle(R8.accent) }
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 12)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if let s = shot {
                ShareLink(item: s.url) { pill("Share", "square.and.arrow.up") }
                Button {
                    shots.save(s) { ok in say(ok ? "Saved to Photos" : "Allow Photos in Settings to save.") }
                } label: { pill(s.saved ? "Saved" : "Save", s.saved ? "checkmark" : "square.and.arrow.down", tint: s.saved ? R8.accent : R8.text) }
                .disabled(s.saved)
                .accessibilityLabel(s.saved ? "Saved to Photos" : "Save to Photos")
                Spacer(minLength: 8)
                Button { asking = true } label: { pill("Delete", "trash", tint: Color(red: 1, green: 0.42, blue: 0.38)) }
            }
        }
        .buttonStyle(GlassPress())
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
    }

    var body: some View {
        VStack(spacing: 0) {
            if chrome { header.transition(.opacity) }
            TabView(selection: $current) {
                ForEach(shots.list) { s in
                    ShotPage(shot: s, active: s.id == current).tag(s.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { chrome.toggle() } }    // tap the shot: just the shot
            if chrome { actions.transition(.opacity) }
        }
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar, .bottomBar)
        .statusBarHidden(!chrome)
        .confirmationDialog("Delete this shot?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let s = shot else { return }
                let i = shots.list.firstIndex(of: s) ?? 0
                shots.delete(s)
                if shots.list.isEmpty { dismiss() } else { current = shots.list[min(i, shots.list.count - 1)].id }
            }
        }
    }
}

private struct ShotPage: View {
    let shot: Shot
    let active: Bool
    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if shot.isPhoto, let im = UIImage(contentsOfFile: shot.url.path) {
                Image(uiImage: im).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))     // the corners follow the photo itself
            } else if let p = player {
                VideoPlayer(player: p)
                    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: p.currentItem)) { _ in
                        p.seek(to: .zero); p.play()                      // clips loop, as a projector on a loop
                    }
                    .aspectRatio(max(shot.aspect, 0.1), contentMode: .fit)   // the clip's own shape, so the rounded corners sit on the clip itself
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                Color.black
            }
        }
        .padding(.horizontal, 12)
        .onAppear {
            if !shot.isPhoto && player == nil { player = AVPlayer(url: shot.url) }
            if active { player?.play() }                         // a clip plays as soon as it is open, with its sound
        }
        .onChange(of: active) { _, a in if a { player?.play() } else { player?.pause() } }
        .onDisappear { player?.pause() }
    }
}

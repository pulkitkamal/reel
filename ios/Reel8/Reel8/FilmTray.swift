import SwiftUI

/// (5 Dec, Pulkit: "like Instagram and other apps... the card opens halfway and you can still see the screen, and make
/// an informed judgment") The plus opens this tray, not the whole film wall. It covers only the controls: the live
/// picture stays in view above it. Tap a film and the picture changes to it at once, on the real scene. The star keeps
/// a film in this camera's row. "See all" opens the full wall.
struct FilmTray: View {
    @Binding var filmIndex: Int
    let cam: CameraModel
    var recording = false
    var seeAll: () -> Void
    var importLut: (() -> Void)? = nil              // (7 Dec) the user's own LUT, from the Files app; nil: no button (next release)
    @Environment(\.dismiss) private var dismiss
    @State private var pics: [String: UIImage] = FilmPicker.kept
    @State private var busy = false                 // the small pictures are being made: films cannot be changed for those seconds
    @AppStorage("favs") private var favs = ""
    @AppStorage("gotFilms") private var got = ""
    @State private var nudge = 0
    @State private var pickedFor: String?           // "Picked for Super 8", for a moment after the wand
    static let height: CGFloat = 252

    private var currentID: String { Films.all.indices.contains(filmIndex) ? Films.all[filmIndex].id : "" }

    var body: some View {
        let mine = MoreSheet.favList(favs), full = mine.count >= MoreSheet.stackMax
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Films").font(.title3.weight(.semibold))
                    (Text(pickedFor.map { "Picked for \($0)" } ?? "\(mine.count)").foregroundStyle(R8.accent)
                     + Text(pickedFor != nil ? "" : "  in the row").foregroundStyle(R8.text.opacity(0.55)))
                        .font(.footnote)
                        .modifier(Shake(n: CGFloat(nudge)))
                }
                Spacer()
                PickForMe { name in
                    pickedFor = name
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { withAnimation(.easeOut(duration: 0.2)) { pickedFor = nil } }
                }
                if let importLut { Button(action: importLut) {
                    Label("LUT", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(R8.text)
                        .padding(.horizontal, 14).frame(height: R8.round).containerGlass(Capsule())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Import a LUT") }
                Button(action: seeAll) {
                    Text("See all").font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                        .padding(.horizontal, 16).frame(height: R8.round).containerGlass(Capsule())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("See all films")
                // (5 Dec, Pulkit) the app's own Done button, to close the tray
                Button { dismiss() } label: {
                    Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02)).modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Done")
            }
            .padding(.horizontal, R8.side + 4)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {        // all laid out at once, so it can open on the film in use
                        ForEach(FilmPicker.films.filter { FilmPicker.owned(got: got, favs: favs).contains($0.id) }, id: \.id) { f in      // the films in the app; the rest are under See all
                            card(f, on: mine.contains(f.id), full: full).id(f.id)
                        }
                    }
                    .padding(.horizontal, R8.side + 4)
                }
                // (5 Dec) a moment later, once the cards are laid out: asked at once, it did nothing and the tray opened
                // on the first films, not on the one in use
                .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { reader.scrollTo(currentID, anchor: .center) } }
            }
            .frame(height: 142)
            .allowsHitTesting(!busy)
            Spacer(minLength: 0)
        }
        .padding(.top, 24)
        .foregroundStyle(R8.text)
        .preferredColorScheme(.dark)
        .presentationDetents([.height(Self.height)])
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled(upThrough: .height(Self.height)))   // the picture above stays live and is not dimmed
        .presentationBackground(.black)
        .presentationCornerRadius(28)
        .task { await shoot() }
        .onDisappear { if busy { cam.pause(false); busy = false }; if Films.all.indices.contains(filmIndex) { cam.renderer?.film = Films.all[filmIndex] } }
    }

    /// (5 Dec, Pulkit: "we aren't showing any preview?") Films with no small picture yet get one now, from what the camera
    /// sees. The camera is switched to each film for a moment; the picture on screen is held still meanwhile (a few
    /// seconds, the first time only), so it does not flash through the films. Never while a clip is recording.
    private func shoot() async {
        let missing = FilmPicker.films.filter { pics[$0.id] == nil }
        guard !missing.isEmpty, !recording, let r = cam.renderer else { return }
        try? await Task.sleep(nanoseconds: 350_000_000)                     // the tray has finished sliding up
        if Task.isCancelled { return }
        cam.pause(true); busy = true
        for f in missing {
            if Task.isCancelled { break }
            r.film = f
            try? await Task.sleep(nanoseconds: 130_000_000)
            let im = await r.grab()
            if let small = await im?.byPreparingThumbnail(ofSize: CGSize(width: 360, height: 640)) {
                withAnimation(.easeOut(duration: 0.2)) { pics[f.id] = small }
                FilmPicker.keep(f.id, small)
            }
        }
        if Films.all.indices.contains(filmIndex) { r.film = Films.all[filmIndex] }
        try? await Task.sleep(nanoseconds: 100_000_000)                     // one frame of the right film before the screen moves again
        if busy { busy = false; cam.pause(false) }                          // the tray may have closed (and given it back) meanwhile
    }

    private func card(_ f: Film, on: Bool, full: Bool) -> some View {
        let chosen = f.id == currentID
        return Button {
            guard let i = Films.all.firstIndex(where: { $0.id == f.id }), i != filmIndex else { return }
            Haptics.tick()
            filmIndex = i                                   // the picture above shows this film straight away
        } label: {
            VStack(spacing: 6) {
                Color(white: 0.1)
                    .frame(width: 88, height: 112)
                    .overlay {
                        if let im = pics[f.id] { Image(uiImage: im).resizable().scaledToFill().transition(.opacity) }
                        else { Image(systemName: f.icon).font(.system(size: 22)).foregroundStyle(R8.text.opacity(0.3)) }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { if chosen { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(R8.accent, lineWidth: 2) } }
                Text(f.name.capitalized).font(.caption.weight(chosen ? .semibold : .regular))
                    .foregroundStyle(chosen ? R8.accent : R8.text.opacity(0.75)).lineLimit(1)
            }
            .frame(width: 88)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPress())
        .accessibilityLabel(f.name)
        .accessibilityValue(chosen ? "On the picture now" : "")
        .overlay(alignment: .topTrailing) {                 // the star: keep this film in the camera's row, or take it out
            Button {
                var s = favs
                switch MoreSheet.toggle(f.id, in: &s) {
                case .full, .last: Haptics.edge(); withAnimation(.linear(duration: 0.35)) { nudge += 1 }
                default: withAnimation(.snappy(duration: 0.2)) { favs = s }; Haptics.tick()
                }
            } label: {
                Image(systemName: on ? "star.fill" : "star").font(.system(size: 12, weight: .bold))
                    .contentTransition(.symbolEffect(.replace)).symbolEffect(.bounce, value: on)      // (5 Dec) the star fills and hops, as it does in the store
                    .foregroundStyle(on ? Color(red: 0.1, green: 0.06, blue: 0.02) : R8.text)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(on ? R8.accent : Color.black.opacity(0.5)))
                    .padding(5)
                    .contentShape(Rectangle())
            }
            .opacity(!on && full ? 0.45 : 1)
            .accessibilityLabel(on ? "Take \(f.name) out of the row" : "Keep \(f.name) in the row")
        }
    }
}

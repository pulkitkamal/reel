import SwiftUI

/// (5 Dec, Pulkit: "like Instagram and other apps... the card opens halfway and you can still see the screen, and make
/// an informed judgment") The plus opens this tray, not the whole film wall. It covers only the controls: the live
/// picture stays in view above it. Tap a film and the picture changes to it at once, on the real scene. The star keeps
/// a film in this camera's row. "See all" opens the full wall.
struct FilmTray: View {
    @Binding var filmIndex: Int
    var seeAll: () -> Void
    @AppStorage("favs") private var favs = ""
    @State private var nudge = 0
    static let height: CGFloat = 252

    private var currentID: String { Films.all.indices.contains(filmIndex) ? Films.all[filmIndex].id : "" }

    var body: some View {
        let mine = MoreSheet.favList(favs), full = mine.count >= MoreSheet.stackMax
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Films").font(.title3.weight(.semibold))
                    (Text("\(mine.count) of \(MoreSheet.stackMax)").foregroundStyle(R8.accent)
                     + Text(full ? "  Remove one to add another" : "  in this camera's row").foregroundStyle(R8.text.opacity(0.55)))
                        .font(.footnote)
                        .modifier(Shake(n: CGFloat(nudge)))
                }
                Spacer()
                Button(action: seeAll) {
                    Text("See all").font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                        .padding(.horizontal, 16).frame(height: R8.round).containerGlass(Capsule())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("See all films")
            }
            .padding(.horizontal, R8.side + 4)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {        // all laid out at once, so it can open on the film in use
                        ForEach(FilmPicker.films, id: \.id) { f in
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
                        if let im = FilmPicker.kept[f.id] { Image(uiImage: im).resizable().scaledToFill() }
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
                Image(systemName: on ? "star.fill" : "star").font(.system(size: 12, weight: .semibold))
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

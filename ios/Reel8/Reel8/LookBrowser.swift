import SwiftUI

/// (8 Dec, Pulkit: "browsing through filter sure is crazy difficult... unable to judge anything from these thumbnails",
/// picked B) One look at a time, big, on what the camera sees right now, with a line to drag between the picture as it
/// comes (left, "Before") and the look (right). The looks sit in a strip underneath, each drawn on the same held picture.
/// The camera holds still while this is open; every look is drawn by the app's own renderer, so what you see is what the
/// look does (its film, sliders and grade). Not shown here: a look's camera extras (border, date stamp, frame).
struct LookBrowser: View {
    struct Item: Identifiable { let id: String; let name: String; let about: String; let film: Film; let look: Look; let recipe: String? }
    let items: [Item]
    let startID: String
    let cam: CameraModel
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = ""
    @State private var pics: [String: UIImage] = [:]
    @State private var before: UIImage?
    @State private var split: CGFloat = 0.5
    @State private var work: Task<Void, Never>?
    @State private var held = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Looks").font(.title3.weight(.semibold)).foregroundStyle(R8.text)
                Spacer()
                Button { finish(pick: true) } label: {
                    Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02)).modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Use this look")
            }
            .padding(.horizontal, R8.side + 4).padding(.top, 8)

            bigPicture.padding(.horizontal, R8.side)

            VStack(alignment: .leading, spacing: 3) {
                Text(current?.name ?? "").font(.headline).foregroundStyle(R8.text)
                Text(current?.about ?? "").font(.footnote).foregroundStyle(R8.text.opacity(0.6)).lineLimit(1)
            }
            .padding(.horizontal, R8.side + 4)

            strip
            Spacer(minLength: 0)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear { chosen = items.contains { $0.id == startID } ? startID : (items.first?.id ?? ""); start() }
        .onDisappear { stop() }
    }

    private var current: Item? { items.first { $0.id == chosen } }

    private var bigPicture: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                Group {
                    if let im = pics[chosen] { Image(uiImage: im).resizable().scaledToFill() } else { Skeleton() }
                }
                .frame(width: w, height: h).clipped()
                if let b = before {
                    Image(uiImage: b).resizable().scaledToFill()
                        .frame(width: w, height: h).clipped()
                        .mask(alignment: .leading) { Rectangle().frame(width: max(0, w * split)) }
                }
                Rectangle().fill(R8.text).frame(width: 2, height: h).offset(x: w * split - 1)
                Circle().fill(R8.text).frame(width: 28, height: 28)
                    .overlay(Image(systemName: "chevron.left.chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.black))
                    .offset(x: w * split - 14, y: h / 2 - 14)
                label("Before").padding(10)
                HStack { Spacer(); label(current?.name ?? "").padding(10) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in split = min(1, max(0, v.location.x / max(1, w))) })
            .accessibilityElement().accessibilityLabel("Before and after. Drag to compare")
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
    }

    private func label(_ t: String) -> some View {
        Text(t).font(R8.small).foregroundStyle(R8.text).padding(.horizontal, 10).frame(height: 26).containerGlass(Capsule())
    }

    private var strip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items) { it in
                        let on = it.id == chosen
                        Button {
                            Haptics.tick(); withAnimation(.snappy) { chosen = it.id }
                        } label: {
                            VStack(spacing: 6) {
                                Group {
                                    if let im = pics[it.id] { Image(uiImage: im).resizable().scaledToFill() } else { Skeleton() }
                                }
                                .frame(width: 72, height: 96).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? R8.accent : Color.white.opacity(0.1), lineWidth: on ? 2 : 1))
                                Text(it.name).font(R8.small).foregroundStyle(on ? R8.accent : R8.text.opacity(0.8)).lineLimit(1).frame(width: 76)
                            }
                        }
                        .buttonStyle(.plain)
                        .id(it.id)
                        .accessibilityLabel(it.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(.horizontal, R8.side)
            }
            .onAppear { reader.scrollTo(chosen, anchor: .center) }
        }
    }

    /// hold the camera, then draw "Before" and every look on the held picture: the chosen one first, then outward from it
    private func start() {
        guard let r = cam.renderer else { return }
        let keepFilm = r.film, keepLook = r.look
        let at = items.firstIndex { $0.id == chosen } ?? 0
        let order = items.indices.sorted { abs($0 - at) < abs($1 - at) }
        cam.pause(true); held = true
        work = Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            var plain = keepLook; plain.compare = true
            r.look = plain; r.previewRecipe = ""
            try? await Task.sleep(nanoseconds: 170_000_000)
            if let b = await r.grab(), let small = await b.byPreparingThumbnail(ofSize: CGSize(width: 900, height: 1200)) { before = small }
            for i in order {
                guard !Task.isCancelled else { break }
                let it = items[i]
                r.film = it.film; r.look = it.look; r.previewRecipe = it.recipe ?? ""
                try? await Task.sleep(nanoseconds: 170_000_000)          // a few frames, so the look has settled
                if let im = await r.grab(), let small = await im.byPreparingThumbnail(ofSize: CGSize(width: 900, height: 1200)) {
                    pics[it.id] = small
                }
            }
            r.film = keepFilm; r.look = keepLook; r.previewRecipe = nil
        }
        restore = { r.film = keepFilm; r.look = keepLook; r.previewRecipe = nil }
    }
    @State private var restore: () -> Void = {}
    private func stop() {
        work?.cancel(); work = nil
        guard held else { return }
        held = false
        restore()
        cam.pause(false)
    }
    private func finish(pick: Bool) {
        stop()
        if pick, chosen != startID { onPick(chosen) }
        dismiss()
    }
}

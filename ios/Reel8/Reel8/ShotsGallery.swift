import SwiftUI
import AVKit
import PhotosUI
import ImageIO

/// Your shots, like the Photos app: a grid of squares; tap one to see it, swipe between them.
/// (7 Dec) a clip's length as shown: one under a second read "0:00", as if it held nothing; it shows 0:01
func clipSecs(_ s: Shot) -> Int { s.secs > 0 ? max(1, Int(s.secs.rounded())) : 0 }

struct ShotsGallery: View {
    @ObservedObject var shots: Shots
    let say: (String) -> Void
    var filmName = ""
    /// (4 Dec) bring in your own photo: hands it to the camera's film; done(true) when it is in Shots
    var importPhoto: (UIImage, @escaping (Bool) -> Void) -> Void = { _, done in done(false) }
    /// (8 Dec, QoL) bring a shot's look back onto the camera
    var useLook: ((String) -> Void)? = nil
    /// (8 Dec, QoL) many photos through the camera and film you are on, each kept as a new shot
    var developMany: (([UIImage]) -> Void)? = nil
    @State private var pickedMany: [PhotosPickerItem] = []
    @State private var picked1: PhotosPickerItem?
    @State private var importing = false
    @Environment(\.dismiss) private var dismiss
    @State private var open: UUID?
    // (4 Dec, Pulkit) Select: pick several shots, then share, save or delete them together
    @State private var selecting = false
    @State private var picked: Set<UUID> = []
    @State private var askDelete = false
    @State private var showGone = false
    // (4 Dec) messages show here too: before, they appeared on the camera screen hidden behind this one
    @State private var note: String?
    private func tell(_ s: String) {
        withAnimation { note = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { if note == s { note = nil } } }
    }
    private var chosen: [Shot] { shots.list.filter { picked.contains($0.id) } }

    // (5 Dec, Pulkit: "filter by, sort by, date of shoot, type of film used") one button, one menu
    /// (7 Dec, quality of life) a film counter: how many shots were taken today
    private var todayCount: Int { shots.list.filter { Calendar.current.isDateInToday($0.date) }.count }
    @State private var space = ""                   // (5 Dec, audit 12) how much room the shots take, beside their count
    @State private var oldestFirst = false
    @State private var kind = 0                     // 0 all, 1 photos, 2 clips
    @State private var when = 0                     // 0 any time, 1 today, 2 the last 7 days, 3 this month
    @State private var filmPick = ""                // "" every film
    private var filtering: Bool { kind != 0 || when != 0 || !filmPick.isEmpty }
    private var filmsUsed: [String] {
        var seen = Set<String>(), out: [String] = []
        for s in shots.list { let k = s.film.lowercased(); if !k.isEmpty && seen.insert(k).inserted { out.append(k) } }
        return out.sorted()
    }
    private var shown: [Shot] {
        let cal = Calendar.current, now = Date()
        let list = shots.list.filter { s in
            if kind == 1 && !s.isPhoto { return false }
            if kind == 2 && s.isPhoto { return false }
            if !filmPick.isEmpty && s.film.lowercased() != filmPick { return false }
            switch when {
            case 1: return cal.isDateInToday(s.date)
            case 2: return s.date > now.addingTimeInterval(-7 * 86400)
            case 3: return cal.isDate(s.date, equalTo: now, toGranularity: .month)
            default: return true
            }
        }
        return oldestFirst ? list.sorted { $0.date < $1.date } : list.sorted { $0.date > $1.date }
    }
    private func clearFilters() { withAnimation(.snappy(duration: 0.2)) { kind = 0; when = 0; filmPick = "" } }
    private var filterMenu: some View {
        Menu {
            Picker("Sort by", selection: $oldestFirst) {
                Label("Newest first", systemImage: "arrow.down").tag(false)
                Label("Oldest first", systemImage: "arrow.up").tag(true)
            }
            Picker("Show", selection: $kind) {
                Text("Photos and clips").tag(0); Text("Photos only").tag(1); Text("Clips only").tag(2)
            }
            Menu(when == 0 ? "Date: any time" : ["", "Date: today", "Date: last 7 days", "Date: this month"][when]) {
                Picker("Date", selection: $when) {
                    Text("Any time").tag(0); Text("Today").tag(1); Text("Last 7 days").tag(2); Text("This month").tag(3)
                }
            }
            Menu(filmPick.isEmpty ? "Film: all" : "Film: \(filmPick.capitalized)") {
                Picker("Film", selection: $filmPick) {
                    Text("All films").tag("")
                    ForEach(filmsUsed, id: \.self) { f in Text(f.capitalized).tag(f) }
                }
            }
            if filtering { Button(role: .destructive) { clearFilters() } label: { Label("Show everything", systemImage: "xmark") } }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(filtering || oldestFirst ? R8.accent : R8.text)
                .frame(width: 46, height: R8.round).contentShape(Rectangle())
        }
        .accessibilityLabel(filtering ? "Sort and filter, some shots hidden" : "Sort and filter")
    }
    // (6 Dec, Pulkit: his wife found choosing and sharing hard) words, not icons; hold a shot to start; drag across shots
    @State private var frames: [UUID: CGRect] = [:]          // where each shot sits, for picking by dragging across them
    @State private var dragAdds: Bool?                       // dragging picks (true) or un-picks (false), from the first shot touched
    @State private var dragSeen: Set<UUID> = []
    @State private var justHeld: UUID?
    @State private var titleGone = false                     // (8 Dec) the big title has scrolled under the top row
    private func pillIcon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 16, weight: .medium)).foregroundStyle(R8.text)
            .frame(width: 46, height: R8.round).contentShape(Rectangle())
    }
    private func wordPill(_ title: String, tint: Color = R8.text) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
            .padding(.horizontal, 16).frame(height: R8.round).containerGlass(Capsule())
            .contentShape(Capsule())
    }
    private func shotAt(_ p: CGPoint) -> UUID? { frames.first { $0.value.contains(p) }?.key }
    private func pickAlong(_ a: CGPoint, _ b: CGPoint) {
        guard selecting else { return }
        for p in [a, b] {
            guard let id = shotAt(p), !dragSeen.contains(id) else { continue }
            if dragAdds == nil { dragAdds = !picked.contains(id) }
            dragSeen.insert(id)
            withAnimation(.snappy(duration: 0.12)) { if dragAdds == true { picked.insert(id) } else { picked.remove(id) } }
            Haptics.tick()
        }
    }
    private func stopSelecting() { withAnimation(.snappy(duration: 0.2)) { selecting = false; picked = [] } }
    private func pill(_ title: String, _ icon: String, tint: Color = R8.text) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(R8.iconTab).frame(height: 22)
            Text(title).font(.system(size: 10.5))
        }
        .foregroundStyle(tint)
        .frame(width: 64, height: 60).contentShape(Rectangle())        // (7 Dec) five fit: Share, Save, Edit, Crop or Trim, Delete
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
    }

    /// (4 Dec, Pulkit) the same wall as My films: two columns, two heights in a steady pattern
    private func masonry(_ list: [Shot]) -> [[(shot: Shot, h: CGFloat)]] {
        var cols: [[(shot: Shot, h: CGFloat)]] = [[], []]
        for (k, s) in list.enumerated() { let c = k % 2; cols[c].append((s, FilmPicker.height(row: cols[c].count, col: c))) }
        return cols
    }

    private func tile(_ s: Shot, _ h: CGFloat) -> some View {
        let on = picked.contains(s.id)
        return Button {
            if justHeld == s.id { justHeld = nil; return }        // the hold that started choosing is not also a tap
            if selecting { withAnimation(.snappy(duration: 0.15)) { if on { picked.remove(s.id) } else { picked.insert(s.id) } }; Haptics.tick() }
            else { open = s.id }
        } label: {
            // (7 Dec, Pulkit's second recording: a tap on the instant photo opened the clip under it) a filled picture spills
            // past its tile, and the spill still caught taps: a tall clip's picture reached up over the tile above it. The
            // picture now takes no taps and the tile answers only inside its own rounded shape.
            Color(white: 0.1).frame(maxWidth: .infinity).frame(height: h)
                .overlay {
                    if let t = s.thumb { Image(uiImage: t).resizable().scaledToFill().allowsHitTesting(false).transition(.opacity) }
                    else { Skeleton().allowsHitTesting(false) }            // (8 Dec, Pulkit: "skeleton animation for loading")
                }
                .onAppear { shots.wantThumb(s) }            // its small picture is fetched as it comes onto the screen
                // (8 Dec, Pulkit's recording: the gallery came back black) iOS lets go of the small pictures while the app is
                // away; the tiles on the screen ask again when it comes back
                .onChange(of: shots.thumbEpoch) { _, _ in shots.wantThumb(s) }
                .clipShape(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
                // (7 Dec, Pulkit's screenshot: the names and the length sat on the date stamp) they moved to the top, where no
                // camera puts its date, on a soft shade so they read on a bright sky
                .overlay(alignment: .top) {
                    if !s.tag.isEmpty || !s.isPhoto || s.saved {
                        LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom).frame(height: 44)
                            .clipShape(UnevenRoundedRectangle(topLeadingRadius: R8.cornerCard, topTrailingRadius: R8.cornerCard, style: .continuous))
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) {                 // saved to Photos (a small tick), then a clip's length
                    if !selecting && (s.saved || !s.isPhoto) {
                        HStack(spacing: 5) {
                            if s.saved { Image(systemName: "checkmark.circle.fill").font(.caption) }
                            if !s.isPhoto { Text(String(format: "%d:%02d", clipSecs(s) / 60, clipSecs(s) % 60)).font(.caption2.weight(.semibold).monospacedDigit()) }
                        }
                        .foregroundStyle(.white).shadow(radius: 2).padding(8)
                    }
                }
                .overlay(alignment: .topLeading) {
                    // (6 Dec) what it was shot with: the look in the duration's type, then camera and film smaller
                    if !s.tag.isEmpty {
                        let parts = s.tag.split(separator: "\n", maxSplits: 1).map(String.init)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(parts[0]).font(.caption2.weight(.semibold))
                            if parts.count > 1 { Text(parts[1]).font(.system(size: 10)).opacity(0.8) }
                        }
                        .foregroundStyle(.white).lineLimit(1).shadow(color: .black.opacity(0.6), radius: 2)
                        .padding(8).padding(.trailing, (s.isPhoto ? 0 : 36) + (s.saved ? 18 : 0))
                    }
                }
                .overlay(alignment: .topTrailing) {                 // while selecting: a ring on every shot, an orange tick on the chosen
                    if selecting {
                        ZStack {
                            Circle().fill(on ? R8.accent : Color.black.opacity(0.35))
                            Circle().strokeBorder(on ? R8.accent : Color.white.opacity(0.85), lineWidth: 1.5)
                            if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02)) }
                        }
                        .frame(width: 24, height: 24).padding(8)
                    }
                }
                .overlay { if selecting && on { RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous).strokeBorder(R8.accent, lineWidth: 2) } }
                .opacity(selecting && !on ? 0.7 : 1)
        }
        .buttonStyle(GlassPress())
        // (6 Dec) where each tile sits is only needed for dragging across tiles to pick them, so only while selecting
        .background { if selecting { GeometryReader { g in Color.clear.preference(key: TileFrames.self, value: [s.id: g.frame(in: .named("grid"))]) } } }
        // (6 Dec) hold a shot: choosing starts, with this one picked (Share, Save and Delete wait at the bottom)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in
            guard !selecting else { return }
            justHeld = s.id
            Haptics.tick()
            withAnimation(.snappy(duration: 0.2)) { selecting = true; picked = [s.id] }
        })
        // (4 Dec) read aloud: what the shot is, and whether it is chosen while selecting
        .accessibilityLabel(s.isPhoto ? "Photo" : "Clip, \(Int(s.secs)) seconds")
        .accessibilityValue(selecting ? (on ? "Chosen" : "Not chosen") : (s.saved ? "Saved to Photos" : ""))
        .accessibilityAction(named: "Select") { withAnimation(.snappy(duration: 0.2)) { selecting = true; picked.insert(s.id) } }
    }

    var body: some View {
        let _ = ScreenMeter.gallery += 1                    // (12 Dec) lag measure
        NavigationStack {
            VStack(spacing: 0) {
                // (8 Dec, Pulkit: "our gallery looks cluttered", after Claude's Projects screen) one quiet row: back on the
                // left, one pill on the right holding add a photo, recently deleted, sort and filter, and select; the big title
                // sits under it and folds into this row as the shots scroll up
                ScrollView {
                    VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {           // (8 Dec, "increase the space between gallery and 21 shots")
                        Text("Gallery").font(.largeTitle.weight(.bold))
                        Text(selecting ? (picked.isEmpty ? "Tap or drag across shots" : "\(picked.count) selected")
                                       : (shots.list.isEmpty ? "Nothing yet" : filtering ? "\(shown.count) of \(shots.list.count) shots" : (shots.list.count == 1 ? "1 shot" : "\(shots.list.count) shots") + (todayCount > 0 ? " · \(todayCount) today" : "") + (space.isEmpty ? "" : " · \(space)")))
                            .font(.footnote).foregroundStyle(selecting && !picked.isEmpty ? R8.accent : R8.text.opacity(0.55))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, R8.side).padding(.top, 10).padding(.bottom, 14)
                    .background(GeometryReader { g in
                        Color.clear.preference(key: GalleryTitleY.self, value: g.frame(in: .named("galleryScroll")).maxY)
                    })
                    Group {
                    if shots.list.isEmpty {
                        VStack(spacing: 0) {                         // (4 Dec) our own empty wall
                            HStack(alignment: .top, spacing: 8) {
                                ForEach(0..<2, id: \.self) { c in
                                    VStack(spacing: 8) {
                                        ForEach(0..<2, id: \.self) { row in
                                            RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous)
                                                .strokeBorder(R8.text.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                                .frame(height: FilmPicker.height(row: row, col: c))
                                        }
                                    }
                                }
                            }
                            Text("Your photos and clips will live here").font(.headline).padding(.top, 28)
                            Text("Press the shutter to film a clip or take a photo,\nor give one of your photos a look.").font(.subheadline).foregroundStyle(R8.text.opacity(0.55))
                                .multilineTextAlignment(.center).padding(.top, 6)
                            PhotosPicker(selection: $picked1, matching: .images) {
                                Label("Import a photo", systemImage: "photo.badge.plus").font(.subheadline.weight(.semibold)).foregroundStyle(R8.text)
                                    .padding(.horizontal, 20).frame(height: R8.round).containerGlass(Capsule())
                            }
                            .padding(.top, 18)
                            Button { dismiss() } label: {
                                // (4 Dec) the same dark glass pill as every button on black, with the word in orange
                                Label("Open the camera", systemImage: "camera.fill").font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                                    .padding(.horizontal, 20).frame(height: R8.round).containerGlass(Capsule())
                            }
                            .buttonStyle(GlassPress()).padding(.top, 18)
                        }
                        .padding(.horizontal, R8.side).padding(.top, 14)
                    } else if shown.isEmpty {
                        VStack(spacing: 0) {                         // the filter hides everything: say so, and offer the way back
                            Text("No shots match").font(.headline).padding(.top, 80)
                            Text("Try another film, date or type.").font(.subheadline).foregroundStyle(R8.text.opacity(0.55)).padding(.top, 6)
                            Button { clearFilters() } label: {
                                Text("Show everything").font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                                    .padding(.horizontal, 20).frame(height: R8.round).containerGlass(Capsule())
                            }
                            .buttonStyle(GlassPress()).padding(.top, 18)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        let cols = masonry(shown)
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(0..<2, id: \.self) { c in
                                LazyVStack(spacing: 8) {
                                    ForEach(cols[c], id: \.shot.id) { e in tile(e.shot, e.h) }
                                }
                            }
                        }
                        .padding(.horizontal, R8.side).padding(.top, 14).padding(.bottom, selecting ? 110 : 48)
                        .coordinateSpace(name: "grid")
                        .onPreferenceChange(TileFrames.self) { frames = $0 }
                        // (8 Dec, Pulkit: "unable to scroll once images are selected") the picking drag took every drag,
                        // up and down too; now it only starts on a sideways drag, and an up-or-down drag scrolls
                        .modifier(SidePick(on: selecting, moved: { a, b in pickAlong(a, b) }, ended: { dragAdds = nil; dragSeen = [] }))
                    }
                                    }
                    }
                }
                .softHeader {   // (12 Dec, Pulkit: "the top fade while scrolling is so good in Claude app") the top floats over the list, which fades and blurs under it
                HStack(alignment: .center) {
                    Button { dismiss() } label: { Image(systemName: "chevron.left").foregroundStyle(R8.text).modifier(RoundAction(fill: RoundAction.grey, glyph: 16, onBlack: true)) }
                        .accessibilityLabel("Back")
                    Spacer(minLength: 8)
                    if selecting {
                        let all = !shown.isEmpty && picked.count == shown.count
                        Button { withAnimation(.snappy(duration: 0.15)) { picked = all ? [] : Set(shown.map { $0.id }) } } label: { wordPill(all ? "Select none" : "Select all") }
                            .buttonStyle(GlassPress())
                        Button { stopSelecting() } label: { wordPill("Cancel", tint: R8.accent) }
                            .buttonStyle(GlassPress())
                    } else {
                        HStack(spacing: 0) {
                            PhotosPicker(selection: $picked1, matching: .images) {
                                Group {
                                    if importing { ProgressView().tint(R8.text) } else { Image(systemName: "photo.badge.plus").foregroundStyle(R8.text) }
                                }
                                .font(.system(size: 16, weight: .medium)).frame(width: 46, height: R8.round).contentShape(Rectangle())
                            }
                            .disabled(importing)
                            .accessibilityLabel("Bring in a photo from your library")
                            if developMany != nil {
                                PhotosPicker(selection: $pickedMany, maxSelectionCount: 50, matching: .images) {
                                    Image(systemName: "photo.stack").foregroundStyle(R8.text)
                                        .font(.system(size: 16, weight: .medium)).frame(width: 46, height: R8.round).contentShape(Rectangle())
                                }
                                .disabled(importing)
                                .accessibilityLabel("Develop many photos in the film you are on")
                            }
                            if !shots.gone.isEmpty {
                                Button { showGone = true } label: { pillIcon("trash") }
                                    .accessibilityLabel("Recently deleted, \(shots.gone.count)")
                            }
                            if !shots.list.isEmpty { filterMenu }
                            if !shots.list.isEmpty {
                                Button { withAnimation(.snappy(duration: 0.2)) { selecting = true } } label: { pillIcon("checkmark.circle") }
                                    .accessibilityLabel("Select shots")
                            }
                        }
                        .padding(.horizontal, 4)
                        .containerGlass(Capsule())
                    }
                }
                .overlay {                                          // the title, small, once the big one has scrolled away
                    Text("Gallery").font(.headline).opacity(titleGone && !selecting ? 1 : 0).allowsHitTesting(false)
                        .animation(.easeOut(duration: 0.18), value: titleGone)
                }
                .padding(.horizontal, R8.side).padding(.top, 16).padding(.bottom, 2)
                }
                .coordinateSpace(name: "galleryScroll")
                .onPreferenceChange(GalleryTitleY.self) { y in let g = y < 8; if g != titleGone { titleGone = g } }
                .mask(VStack(spacing: 0) {                          // fades into black at the top and the foot
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 28)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 56)
                })
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .bottom) {
                    if selecting {
                        let list = chosen, none = list.isEmpty
                        HStack(spacing: 0) {
                            ShareLink(items: list.map { $0.url }) { pill("Share", "square.and.arrow.up") }
                            Button {
                                let todo = list.filter { !$0.saved }
                                guard !todo.isEmpty else { tell("Already in Photos"); stopSelecting(); return }
                                var left = todo.count, good = 0
                                for s in todo {
                                    shots.save(s) { ok in
                                        if ok { good += 1 }
                                        left -= 1
                                        if left == 0 { tell(good == todo.count ? "Saved \(good) to Photos" : "Allow Photos in Settings to save.") }
                                    }
                                }
                                stopSelecting()
                            } label: { pill("Save", "square.and.arrow.down") }
                            Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { askDelete = true } } label: { pill("Delete", "trash", tint: Color(red: 1, green: 0.42, blue: 0.38)) }
                        }
                        .buttonStyle(GlassPress())
                        .opacity(none ? 0.4 : 1)                                     // only the icons dim; the island itself stays solid
                        .padding(.horizontal, 8).barGlass(Capsule())                // (4 Dec, Pulkit) one floating island, in real Liquid Glass
                        .shadow(color: .black.opacity(0.3), radius: 14, y: 6)       // lifted off the pictures under it
                        .disabled(none)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .foregroundStyle(R8.text)
            .background(Color.black.ignoresSafeArea())
            .overlay {
                if askDelete {
                    ConfirmPanel(title: picked.count == 1 ? "Delete this shot?" : "Delete \(picked.count) shots?",
                                 message: "Kept in Recently deleted for 30 days. Shots you saved to Photos stay there.", action: "Delete",
                                 confirm: {
                                     let list = chosen
                                     withAnimation(.snappy) { for s in list { shots.delete(s) }; askDelete = false }
                                     stopSelecting()
                                 },
                                 cancel: { withAnimation(.snappy(duration: 0.2)) { askDelete = false } })
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // (5 Dec, audit) the open shot pages through the shots as the grid shows them (its filter, its order), not all of them
            .navigationDestination(item: $open) { id in
                ShotPager(shots: shots, start: id, order: shown.map { $0.id }, say: tell, changeLook: { im in importPhoto(im) { _ in } }, useLook: useLook)
            }
            // (5 Dec) and a swipe in from the left edge closes it, the way Back works everywhere on the phone
            .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { v in
                if v.startLocation.x < 30 && v.translation.width > 70 && abs(v.translation.height) < 70 && !selecting { dismiss() }
            })
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(.black)
        .task(id: shots.list.count) { shots.space { space = $0 } }
        .sheet(isPresented: $showGone) { RecentlyDeleted(shots: shots) }
        .interactiveDismissDisabled(open != nil || selecting)     // an open shot has its own pull-down; choosing shots should not close by accident
        .onChange(of: pickedMany) { _, items in
            guard !items.isEmpty, let go = developMany else { return }
            // (13 Dec, Pulkit: "as soon as I import an image, it previews and closes by itself, it is there in the gallery
            // but I have to click again") one photo through the many-photos picker was developed, saved and closed at once.
            // One photo now opens in the develop screen, as the single picker does; only two or more are developed in a batch.
            if items.count == 1 { pickedMany = []; picked1 = items[0]; return }
            pickedMany = []; importing = true
            Task {
                var ims: [UIImage] = []
                for it in items { if let d = try? await it.loadTransferable(type: Data.self), let im = UIImage(data: d) { ims.append(im) } }
                await MainActor.run { importing = false; if !ims.isEmpty { go(ims); dismiss() } }
            }
        }
        .onChange(of: picked1) { _, item in
            guard let item else { return }
            importing = true
            tell("Opening your photo")
            Task {
                // (8 Dec, Pulkit: "app crashes if I import an image") the photo was opened at full size (a 48 MP photo or a
                // panorama is hundreds of MB once opened), and iOS closed the app. It is now read straight at a working size,
                // upright, off the main thread; the film only uses 1920 on the long side anyway.
                let data = try? await item.loadTransferable(type: Data.self)
                let photo: UIImage? = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                    guard let data, let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
                    let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 3000,
                                              kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true]
                    return CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary).map { UIImage(cgImage: $0) }
                }.value
                await MainActor.run {
                    picked1 = nil
                    guard let photo else { importing = false; tell("Could not open that photo."); return }
                    importPhoto(photo) { ok in
                        importing = false
                        if !ok { tell("Could not open that photo.") }        // when it opens, this screen closes and the photo is on the camera screen
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if let note { ToastPill(toast: note).padding(.top, 64).transition(.opacity.combined(with: .scale(scale: 0.94))).allowsHitTesting(false) }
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
    @State private var zoomed = false                    // (13 Dec) the open photo is zoomed in
    @State private var chrome = true                     // tap the shot to hide everything else, full screen
    // (5 Dec, Pulkit: as in Apple's Photos) pull the shot down and it shrinks away, back to Shots
    @State private var pull: CGFloat = 0
    @State private var pulling: Bool?                    // nil until a drag shows which way it is going
    @Environment(\.dismiss) private var dismiss
    private var pullK: CGFloat { min(1, pull / 320) }
    private var pullDown: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { v in
                if zoomed { return }                     // (13 Dec) dragging around a zoomed photo is not a pull to close
                if pulling == nil { pulling = v.translation.height > 0 && v.translation.height > abs(v.translation.width) * 1.5 }
                if pulling == true { pull = max(0, v.translation.height) }
            }
            .onEnded { v in
                let go = pulling == true && (pull > 110 || v.predictedEndTranslation.height > 380)
                pulling = nil
                guard go else { withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { pull = 0 }; return }
                withAnimation(.easeIn(duration: 0.16)) { pull = 900 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { dismiss() }
                }
            }
    }

    /// (6 Dec, Pulkit: "if I click on one thumbnail something else opens") the pages are fixed when the shot opens. They
    /// used to be worked out again each time the shots list changed (a small picture arriving, a save), and the page view
    /// then jumped to another shot. Only a delete changes them now.
    @State private var pages: [Shot]
    @State private var pos: UUID?                       // the page the row is on
    var changeLook: (UIImage) -> Void = { _ in }
    var useLook: ((String) -> Void)? = nil           // (8 Dec, QoL) "Use this look"
    @State private var trimming: Shot?
    @State private var cropping = false
    init(shots: Shots, start: UUID, order: [UUID] = [], say: @escaping (String) -> Void, changeLook: @escaping (UIImage) -> Void = { _ in },
         useLook: ((String) -> Void)? = nil) {
        self.shots = shots; self._current = State(initialValue: start); self._pos = State(initialValue: start); self.say = say
        self.changeLook = changeLook; self.useLook = useLook
        var byID: [UUID: Shot] = [:]
        for s in shots.list { byID[s.id] = s }
        self._pages = State(initialValue: order.isEmpty ? shots.list : order.compactMap { byID[$0] })
    }

    private var shot: Shot? { shots.list.first { $0.id == current } }

    // (4 Dec, Pulkit) made to match the rest: the film's name and the real film it is based on, an orange Done,
    // the shot with rounded corners, and Share / Save / Delete in words under it.
    private func pill(_ title: String, _ icon: String, tint: Color = R8.text) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(R8.iconTab).frame(height: 22)
            Text(title).font(.system(size: 10.5))
        }
        .foregroundStyle(tint)
        .frame(width: 64, height: 60).contentShape(Rectangle())        // (7 Dec) five fit: Share, Save, Edit, Crop or Trim, Delete
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
    }

    private var header: some View {
        let film = Films.named(shot?.film ?? "")     // (9 Dec) old shots carry our own names ("latte")
        let stock = film.flatMap { FilmHeader.split($0.about).stock }
        return HStack(alignment: .center) {
            Button { dismiss() } label: { Image(systemName: "chevron.left").foregroundStyle(R8.text).modifier(RoundAction(fill: RoundAction.grey, glyph: 16, onBlack: true)) }
            .buttonStyle(GlassPress())                          // (6 Dec) the same press as every button
            .accessibilityLabel("Back")
            .padding(.trailing, 6)
            VStack(alignment: .leading, spacing: 3) {
                // (6 Dec) what it was shot with, as on its tile: the look as the title, then camera and film
                let parts = (shot?.tag ?? "").split(separator: "\n", maxSplits: 1).map(String.init)
                Text(parts.count > 1 ? parts[0] : (shot?.film ?? "").capitalized).font(.title2.weight(.semibold))
                if let line = parts.last, !line.isEmpty {
                    Text(line).font(.footnote).foregroundStyle(R8.text.opacity(0.8)).lineLimit(1)
                }
                HStack(spacing: 8) {
                    if let stock {
                        Text(stock.uppercased()).font(.system(size: 10.5, weight: .medium, design: .monospaced)).kerning(0.6).foregroundStyle(R8.accent)
                    }
                    if let s = shot {
                        Text(s.isPhoto ? "Photo" : String(format: "Clip %d:%02d", clipSecs(s) / 60, clipSecs(s) % 60))
                            .font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                    }
                }
            }
            Spacer()
            // (8 Dec, QoL) the look this was shot with goes back onto the camera
            if let s = shot, !s.recipe.isEmpty, let use = useLook {
                Button { use(s.recipe) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars").font(R8.iconSmall)
                        Text("Use look").font(R8.body.weight(.medium)).kerning(R8.bodyKern)
                    }
                    .foregroundStyle(R8.accent)
                    .padding(.horizontal, 14).frame(height: 44)
                    .barGlass(Capsule())
                }
                .buttonStyle(GlassPress())
                .accessibilityLabel("Use this shot's look on the camera")
            }
        }
        .padding(.horizontal, R8.side).padding(.top, 16).padding(.bottom, 12)
    }

    private var actions: some View {
        HStack(spacing: 0) {
            if let s = shot {
                let gif = Burst.gifURL(for: s.url), isBurst = !s.isPhoto && FileManager.default.fileExists(atPath: gif.path)
                ShareLink(item: isBurst ? gif : s.url) { pill(isBurst ? "Share GIF" : "Share", "square.and.arrow.up") }       // a burst is shared as its GIF
                Button {
                    shots.save(s) { ok in say(ok ? "Saved to Photos" : "Allow Photos in Settings to save.") }
                } label: { pill(s.saved ? "Saved" : "Save", s.saved ? "checkmark" : "square.and.arrow.down", tint: s.saved ? R8.accent : R8.text) }
                .disabled(s.saved)
                .accessibilityLabel(s.saved ? "Saved to Photos" : "Save to Photos")
                // (7 Dec, quality of life) another look on a photo, a new shape for it, or a shorter clip
                if s.isPhoto, FileManager.default.fileExists(atPath: Shots.originalURL(s.url).path) {
                    Button {
                        guard let im = ShotPage.screenSized(Shots.originalURL(s.url)) else { say("Could not open the picture."); return }   // (8 Dec) at a working size, not full size
                        changeLook(im)
                    } label: { pill("Edit", "slider.horizontal.3") }      // (13 Dec, Pulkit: name "Look" as "edit") the same sliders sign as the editor
                    .accessibilityLabel("Edit this photo")
                }
                if s.isPhoto { Button { cropping = true } label: { pill("Crop", "crop") } }
                else { Button { trimming = s } label: { pill("Trim", "timeline.selection") } }
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { asking = true } } label: { pill("Delete", "trash", tint: Color(red: 1, green: 0.42, blue: 0.38)) }
            }
        }
        .buttonStyle(GlassPress())
        .padding(.horizontal, 8).barGlass(Capsule())                        // (4 Dec, Pulkit) one floating island over the shot, in real Liquid Glass
        .shadow(color: .black.opacity(0.3), radius: 14, y: 6)
        .padding(.bottom, 10)
    }

    var body: some View {
        VStack(spacing: 0) {
            if chrome { header.opacity(1 - Double(pullK) * 2).transition(.opacity) }
            // (7 Dec, Pulkit's recording: tapping the instant photo opened the building photo, then a clip) the page view
            // moved itself to another page as it first laid out, and took the open shot with it. Now a plain paging row
            // that starts on the tapped shot, and only a swipe (or a delete) changes which one is open.
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pages) { s in
                        // (8 Dec, Pulkit's screenshot: the photo sat low, with a gap above it) it is centred in the space the
                        // buttons leave, not behind them
                        ShotPage(shot: s, active: s.id == current, onZoomed: { z in if s.id == current, zoomed != z { zoomed = z } })
                            .padding(.bottom, chrome ? 84 : 0)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(s.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $pos)
            .scrollDisabled(zoomed)                          // (13 Dec) a zoomed photo is dragged, not swiped away
            .onChange(of: pos) { _, n in if let n, n != current { current = n } }
            .onChange(of: current) { _, n in if pos != n { pos = n }; zoomed = false }
            .scaleEffect(1 - 0.4 * pullK).offset(y: pull * 0.9).opacity(pull > 600 ? 0 : 1)
            .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { chrome.toggle() } }    // tap the shot: just the shot
            .simultaneousGesture(pullDown)
            .overlay(alignment: .bottom) { if chrome { actions.opacity(1 - Double(pullK) * 2).transition(.opacity) } }
        }
        .foregroundStyle(R8.text)
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar, .bottomBar)
        .statusBarHidden(!chrome)
        .sheet(item: $trimming) { s in
            TrimSheet(shot: s) { url in
                if let url { shots.addTrimmed(url, from: s); say("Trimmed clip saved") } else { say("Could not trim the clip.") }
            }
        }
        // (8 Dec, Pulkit: "crop doesn't show a preview, it just says saved") the photo with the new shape on it, which can be
        // slid about; Save keeps a copy
        .sheet(isPresented: $cropping) {
            if let s = shot {
                CropSheet(shot: s) { r, at in
                    let ok = shots.addCropped(s, ratio: r, at: at)
                    say(ok ? "Saved a cropped copy" : "Could not crop the photo.")
                }
            }
        }
        .overlay {
            if asking {
                ConfirmPanel(title: "Delete this shot?", message: "Kept in Recently deleted for 30 days. If you saved it to Photos, it stays there.", action: "Delete",
                             confirm: {
                                 asking = false
                                 guard let s = shot else { return }
                                 let i = pages.firstIndex { $0.id == s.id } ?? 0
                                 shots.delete(s)
                                 pages.removeAll { $0.id == s.id }
                                 let left = pages
                                 if left.isEmpty { dismiss() } else { current = left[min(i, left.count - 1)].id }
                             },
                             cancel: { withAnimation(.snappy(duration: 0.2)) { asking = false } })
            }
        }
    }
}

struct ShotPage: View {
    let shot: Shot
    let active: Bool
    var onZoomed: (Bool) -> Void = { _ in }              // (13 Dec) zoomed in: the row stops paging and pull-down waits
    @State private var player: AVPlayer?
    // (6 Dec, Pulkit's recording: taps missed, swiping stuck) the photo was read from disk at full size, 12+ million
    // pixels, on the main thread, every time the page was drawn, for this page and the ones beside it. Now it is read
    // once, off the main thread, at screen size; the small picture stands in until it is ready, so nothing jumps.
    @State private var big: UIImage?
    @State private var orig: UIImage?                     // (8 Dec, QoL) hold the photo: the picture before the film
    @State private var showOrig = false
    @State private var holdToken = 0

    var body: some View {
        Group {
            if shot.isPhoto, let im = big ?? shot.thumb {
                // (13 Dec, Pulkit: "zooming in should be there in the preview screen") pinch, glide, double tap, as in Photos
                ZoomableImage(image: showOrig ? (orig ?? im) : im, corner: R8.cornerBig, onZoom: { z in onZoomed(z > 1.01) })
                    .overlay(alignment: .topLeading) {
                        if showOrig && orig != nil {
                            Text("Original").font(R8.body).foregroundStyle(R8.text)
                                .padding(.horizontal, 12).frame(height: 32).containerGlass(Capsule()).padding(12).transition(.opacity)
                        }
                    }
                    .onLongPressGesture(minimumDuration: 0.25, perform: {}, onPressingChanged: { down in
                        guard UserDefaults.standard.object(forKey: "qolOn") as? Bool ?? true else { return }
                        holdToken += 1
                        let t = holdToken
                        if down {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                guard t == holdToken else { return }
                                if orig == nil { orig = Self.screenSized(Shots.originalURL(shot.url)) }
                                if orig != nil { Haptics.tick(); withAnimation(.easeOut(duration: 0.12)) { showOrig = true } }
                            }
                        } else { withAnimation(.easeIn(duration: 0.12)) { showOrig = false } }
                    })
            } else if let p = player {
                VideoPlayer(player: p)
                    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: p.currentItem)) { _ in
                        p.seek(to: .zero); p.play()                      // clips loop, as a projector on a loop
                    }
                    .aspectRatio(max(shot.aspect, 0.1), contentMode: .fit)   // the clip's own shape, so the rounded corners sit on the clip itself
                    .clipShape(RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous))
            } else {
                Skeleton().aspectRatio(max(shot.aspect, 0.1), contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: R8.cornerBig, style: .continuous))
            }
        }
        .padding(.horizontal, 12)
        .onAppear {
            if !shot.isPhoto && player == nil { player = AVPlayer(url: shot.url) }
            if active { player?.play() }                         // a clip plays as soon as it is open, with its sound
        }
        .onChange(of: active) { _, a in if a { player?.play() } else { player?.pause() } }
        .onDisappear { player?.pause() }
        .task(id: shot.id) {
            guard shot.isPhoto, big == nil else { return }
            let url = shot.url
            big = await Task.detached(priority: .userInitiated) { Self.screenSized(url) }.value
        }
    }
    /// the photo at about the screen's size, read straight from the file (ImageIO), turned the right way up
    nonisolated static func screenSized(_ url: URL) -> UIImage? {
        Shots.waitForFile(url)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2400,
                                  kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary).map { UIImage(cgImage: $0) }
    }
}

/// (5 Dec) With the navigation bar hidden, iOS switches off its own swipe-from-the-left-edge Back. This turns it on
/// again, so an open shot goes back to Shots the way every Apple screen does.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { viewControllers.count > 1 }
}

/// where each shot tile sits in the grid, so a drag across them can pick them
private struct TileFrames: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) { value.merge(nextValue()) { $1 } }
}

/// (7 Dec, quality of life) Deleted shots wait here for 30 days: bring one back, or delete it for good.
struct RecentlyDeleted: View {
    @ObservedObject var shots: Shots
    @Environment(\.dismiss) private var dismiss
    @State private var askAll = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Recently deleted").font(.title3.weight(.semibold))
                    Text("Shots stay here for 30 days, then they're gone.").font(.footnote).foregroundStyle(R8.text.opacity(0.55))
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "checkmark").foregroundStyle(Color(red: 0.1, green: 0.06, blue: 0.02)).modifier(RoundAction(fill: R8.accent, glyph: 13))
                }
                .buttonStyle(GlassPress()).accessibilityLabel("Done")
            }
            if shots.gone.isEmpty {
                Text("Nothing here.").font(.subheadline).foregroundStyle(R8.text.opacity(0.55)).padding(.top, 30).frame(maxWidth: .infinity)
            }
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(shots.gone) { g in
                        HStack(spacing: 12) {
                            GoneThumb(g: g).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.isPhoto ? "Photo" : "Clip").font(.subheadline.weight(.medium))
                                Text("\(g.daysLeft) days left").font(.caption).foregroundStyle(R8.text.opacity(0.55))
                            }
                            Spacer()
                            Button { withAnimation(.snappy) { shots.restore(g) }; Haptics.tick() } label: {
                                Text("Restore").font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                                    .padding(.horizontal, 14).frame(height: 36).containerGlass(Capsule())
                            }
                            .buttonStyle(GlassPress())
                            Button { withAnimation(.snappy) { shots.deleteForGood(g) }; Haptics.tick() } label: {
                                Image(systemName: "trash").foregroundStyle(Color(red: 1, green: 0.42, blue: 0.38))
                                    .frame(width: 36, height: 36).containerGlass(Circle())
                            }
                            .buttonStyle(GlassPress()).accessibilityLabel("Delete for good")
                        }
                    }
                }
            }
            if !shots.gone.isEmpty {
                Button { askAll = true } label: {
                    Text("Delete all for good").font(.subheadline.weight(.semibold)).foregroundStyle(Color(red: 1, green: 0.42, blue: 0.38))
                        .frame(maxWidth: .infinity).frame(height: R8.round).containerGlass(Capsule())
                }
                .buttonStyle(GlassPress())
            }
        }
        .padding(R8.side)
        .foregroundStyle(R8.text)
        .presentationDetents([.medium, .large])
        .presentationBackground(.black)
        .confirmationDialog("Delete all \(shots.gone.count) for good? This can't be undone.", isPresented: $askAll, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { for g in shots.gone { shots.deleteForGood(g) } }
        }
        .preferredColorScheme(.dark)
    }
}

private struct GoneThumb: View {
    let g: Shots.Gone
    @State private var im: UIImage?
    var body: some View {
        ZStack {
            if g.isPhoto && im == nil { Skeleton() } else { Color.white.opacity(0.08) }
            if let im { Image(uiImage: im).resizable().scaledToFill() }
            else if !g.isPhoto { Image(systemName: "video").foregroundStyle(R8.text.opacity(0.5)) }
        }
        .task {
            guard g.isPhoto else { return }
            let u = g.url
            im = await Task.detached { Shots.smallFromFile(u) }.value
        }
    }
}

/// (7 Dec, Pulkit: "Trim clips needs to be revamped") Trim, as the iPhone's Photos does it, in our pieces: the clip on top,
/// a strip of its frames with an orange handle at each end, a white line for where it is playing. Only the part kept
/// plays, on a loop. Save keeps the trimmed part as a new clip; the clip itself stays as it was.
struct TrimSheet: View {
    let shot: Shot
    let done: (URL?) -> Void
    @State private var player: AVPlayer
    @State private var length: Double = 0
    @State private var start: Double = 0
    @State private var end: Double = 1
    @State private var now: Double = 0
    @State private var playing = true
    @State private var frames: [UIImage] = []
    @State private var working = false
    @State private var watcher: Any?
    @State private var lastTick = -1
    @State private var grab: Double?              // where the handle was when the finger went down
    @Environment(\.dismiss) private var dismiss
    private static let minLen = 0.3
    init(shot: Shot, done: @escaping (URL?) -> Void) {
        self.shot = shot; self.done = done
        _player = State(initialValue: AVPlayer(url: shot.url))
    }
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button { close() } label: { Text("Cancel").font(.subheadline.weight(.medium)).foregroundStyle(R8.text.opacity(0.75)) }
                Spacer()
                Text("Trim").font(.headline)
                Spacer()
                Button { save() } label: {
                    Group { if working { ProgressView().tint(R8.accent) } else { Text("Save").foregroundStyle(R8.accent) } }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(height: 32)
                        .background(Capsule().fill(R8.selectedPillColour))
                        .overlay(Capsule().strokeBorder(R8.accent.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(GlassPress()).disabled(working || length <= 0).accessibilityLabel("Save the trimmed clip")
            }
            PlayerLayerView(player: player)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay { if !playing { Image(systemName: "play.fill").font(.system(size: 24)).foregroundStyle(.white).frame(width: 56, height: 56).background(Circle().fill(Color.black.opacity(0.45))) } }
                .overlay(alignment: .bottomTrailing) {
                    Text(Self.t(max(0, now - start))).font(.caption.monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Color.black.opacity(0.5))).padding(10)
                }
                .contentShape(Rectangle())
                .onTapGesture { playPause() }
            HStack(spacing: 10) {
                Button { playPause() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(R8.iconSmall).foregroundStyle(R8.text)
                        .frame(width: 40, height: 40).containerGlass(Circle())
                }
                .buttonStyle(GlassPress()).accessibilityLabel(playing ? "Pause" : "Play")
                strip.frame(height: 64)
            }
            HStack {
                Text(Self.t(start)).foregroundStyle(R8.text.opacity(0.6))
                Spacer()
                Text("\(String(format: "%.1f", end - start)) s of \(String(format: "%.1f", length)) s").foregroundStyle(R8.accent)
                Spacer()
                Text(Self.t(end)).foregroundStyle(R8.text.opacity(0.6))
            }
            .font(.caption.monospacedDigit())
            Text("Saved as a new clip. This one stays as it is.").font(.footnote).foregroundStyle(R8.text.opacity(0.45))
        }
        .padding(R8.side)
        .foregroundStyle(R8.text)
        .presentationBackground(.black)
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .task { await load() }
        .onDisappear { player.pause(); if let w = watcher { player.removeTimeObserver(w) } }
    }

    // the frames, the kept part between the two handles, the line where it plays
    private var strip: some View {
        GeometryReader { g in
            let w = g.size.width, hw: CGFloat = 14
            let x0 = length > 0 ? CGFloat(start / length) * w : 0, x1 = length > 0 ? CGFloat(end / length) * w : w
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    ForEach(frames.indices, id: \.self) { i in
                        Image(uiImage: frames[i]).resizable().scaledToFill().frame(width: w / CGFloat(max(frames.count, 1)), height: g.size.height).clipped()
                    }
                }
                .frame(width: w, height: g.size.height)
                .background { if frames.isEmpty { Skeleton() } else { Color.white.opacity(0.06) } }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Color.black.opacity(0.6).frame(width: max(0, x0)).allowsHitTesting(false)                    // trimmed away
                Color.black.opacity(0.6).frame(width: max(0, w - x1)).offset(x: x1).allowsHitTesting(false)
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(R8.accent, lineWidth: 3)
                    .frame(width: max(hw * 2, x1 - x0), height: g.size.height).offset(x: x0).allowsHitTesting(false)
                if length > 0 {
                    Capsule().fill(.white).frame(width: 2, height: g.size.height + 8)
                        .offset(x: CGFloat(min(max(now, start), end) / length) * w - 1).allowsHitTesting(false)
                }
                // (8 Dec, Pulkit: "video trimming experience is horrible") the handle read the finger in its own space, and the
                // handle moves with the finger, so each step fed the next and both handles ran off to the end. Now the finger's
                // travel since it went down is added to where the handle was then; the grip is wider, and the end handle is
                // the one taken when they touch at the end, the start handle when they touch at the start.
                handle(edge: .leading).frame(width: hw + 24, height: g.size.height).offset(x: x0 - 12)
                    .zIndex(startOnTop ? 2 : 1)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in drag(start: true, dx: v.translation.width, w: w) }.onEnded { _ in grab = nil; resume() })
                handle(edge: .trailing).frame(width: hw + 24, height: g.size.height).offset(x: x1 - hw - 12)
                    .zIndex(startOnTop ? 1 : 2)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in drag(start: false, dx: v.translation.width, w: w) }.onEnded { _ in grab = nil; resume() })
            }
        }
    }
    private var startOnTop: Bool { start > length * 0.5 }
    private func handle(edge: HorizontalEdge) -> some View {
        ZStack {
            UnevenRoundedRectangle(topLeadingRadius: edge == .leading ? 10 : 0, bottomLeadingRadius: edge == .leading ? 10 : 0,
                                   bottomTrailingRadius: edge == .trailing ? 10 : 0, topTrailingRadius: edge == .trailing ? 10 : 0, style: .continuous)
                .fill(R8.accent).frame(width: 14)
            Capsule().fill(Color(red: 0.25, green: 0.14, blue: 0.03)).frame(width: 3, height: 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityLabel(edge == .leading ? "Start" : "End")
    }
    private func drag(start isStart: Bool, dx: CGFloat, w: CGFloat) {
        guard length > 0, w > 0 else { return }
        player.pause()
        if grab == nil { grab = isStart ? start : end }
        let t = min(max((grab ?? 0) + Double(dx / w) * length, 0), length)
        if isStart { start = min(t, end - Self.minLen); seek(start) } else { end = max(t, start + Self.minLen); seek(end) }
        let tick = Int(((isStart ? start : end) * 10).rounded())
        if tick != lastTick { lastTick = tick; Haptics.tick() }
    }
    private func resume() { seek(start); if playing { player.play() } }
    private func playPause() {
        playing.toggle()
        if playing { if now >= end - 0.05 { seek(start) }; player.play() } else { player.pause() }
    }
    private func load() async {
        let a = AVURLAsset(url: shot.url)
        let d = (try? await a.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
        guard d.isFinite && d > 0 else { return }
        length = d; end = d
        let g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 160, height: 160)
        g.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600); g.requestedTimeToleranceAfter = g.requestedTimeToleranceBefore
        var out: [UIImage] = []
        for i in 0..<8 {
            let at = CMTime(seconds: d * (Double(i) + 0.5) / 8, preferredTimescale: 600)
            if let cg = try? await g.image(at: at).image { out.append(UIImage(cgImage: cg)) }
        }
        frames = out
        // only the kept part plays, round and round
        watcher = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1.0 / 30, preferredTimescale: 600), queue: .main) { t in
            now = CMTimeGetSeconds(t)
            if playing && now >= end { seek(start) }
        }
        player.play()
    }
    private func seek(_ s: Double) { player.seek(to: CMTime(seconds: s, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero); now = s }
    private func close() { player.pause(); dismiss() }
    static func t(_ s: Double) -> String { String(format: "%d:%04.1f", Int(s) / 60, s.truncatingRemainder(dividingBy: 60)) }
    private func save() {
        working = true; player.pause()
        let out = Shots.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 10))-trim.mov")
        guard let ex = AVAssetExportSession(asset: AVURLAsset(url: shot.url), presetName: AVAssetExportPresetPassthrough) else { working = false; return }
        ex.outputURL = out; ex.outputFileType = .mov
        ex.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: CMTime(seconds: end, preferredTimescale: 600))
        ex.exportAsynchronously {
            DispatchQueue.main.async {
                working = false
                let ok = ex.status == .completed
                done(ok ? out : nil)
                if ok { dismiss() }
            }
        }
    }
}

/// the clip, drawn by the system's own video layer, with no controls of its own
struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    final class V: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var pl: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> V { let v = V(); v.pl.player = player; v.pl.videoGravity = .resizeAspect; v.backgroundColor = .black; return v }
    func updateUIView(_ v: V, context: Context) { if v.pl.player !== player { v.pl.player = player } }
}

/// (8 Dec) where the gallery's big title ends, to fold it into the top row
private struct GalleryTitleY: PreferenceKey {
    static var defaultValue: CGFloat = 100
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// (8 Dec) the drag that picks shots while choosing: a pan that only starts when the finger moves sideways, so an up or
/// down drag goes to the scroll view as usual. (iOS 17 has no way to hand a SwiftUI view a UIKit pan; there, choosing is by tap.)
struct SidePick: ViewModifier {
    let on: Bool
    let moved: (CGPoint, CGPoint) -> Void
    let ended: () -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) { content.gesture(SidePan(on: on, moved: moved, ended: ended)) } else { content }
    }
}

@available(iOS 18.0, *)
struct SidePan: UIGestureRecognizerRepresentable {
    var on: Bool
    var moved: (CGPoint, CGPoint) -> Void
    var ended: () -> Void
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var on = false
        var from: CGPoint = .zero
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard on, let p = g as? UIPanGestureRecognizer else { return false }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y) * 1.2
        }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let p = UIPanGestureRecognizer()
        p.delegate = context.coordinator
        context.coordinator.on = on
        return p
    }
    func updateUIGestureRecognizer(_ r: UIPanGestureRecognizer, context: Context) { context.coordinator.on = on }
    func handleUIGestureRecognizerAction(_ r: UIPanGestureRecognizer, context: Context) {
        let p = context.converter.localLocation
        switch r.state {
        case .began: context.coordinator.from = p; moved(p, p)
        case .changed: moved(context.coordinator.from, p)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}

/// (8 Dec, Pulkit: "crop doesn't show a preview, it just says saved") Crop: the photo with the new shape drawn on it, the
/// rest dimmed; slide the shape to choose what stays. Save keeps it as a copy; the photo itself stays as it was.
struct CropSheet: View {
    let shot: Shot
    let save: (CGFloat, CGPoint) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var im: UIImage?
    @State private var pick = 0
    @State private var at = CGPoint(x: 0.5, y: 0.5)       // where the shape's middle sits, 0...1 of the room it has
    @State private var from: CGPoint?
    private var tall: Bool { (im?.size.height ?? 1) >= (im?.size.width ?? 1) }
    /// the shapes, named the way the photo stands: width over height
    private static let tallShapes: [(String, CGFloat)] = [("1:1", CGFloat(1)), ("4:5", CGFloat(0.8)), ("3:4", CGFloat(0.75)), ("9:16", CGFloat(0.5625))]
    private static let wideShapes: [(String, CGFloat)] = [("1:1", CGFloat(1)), ("5:4", CGFloat(1.25)), ("4:3", CGFloat(4) / CGFloat(3)), ("16:9", CGFloat(16) / CGFloat(9))]
    private var shapes: [(String, CGFloat)] { tall ? Self.tallShapes : Self.wideShapes }
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button { dismiss() } label: { Text("Cancel").font(.subheadline.weight(.medium)).foregroundStyle(R8.text.opacity(0.75)) }
                Spacer()
                Text("Crop").font(.headline)
                Spacer()
                Button { save(shapes[pick].1, at); dismiss() } label: {
                    Text("Save").foregroundStyle(R8.accent).font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(height: 32)
                        .background(Capsule().fill(R8.selectedPillColour))
                        .overlay(Capsule().strokeBorder(R8.accent.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(GlassPress()).disabled(im == nil).accessibilityLabel("Save the cropped copy")
            }
            GeometryReader { g in
                if let im { canvas(im, g.size) }
                else { Skeleton().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
            }
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { i in shapeButton(i) }
            }
            .padding(4).containerGlass(Capsule())
            Text("Drag the photo to choose what stays. Saved as a copy.").font(.footnote).foregroundStyle(R8.text.opacity(0.45))
        }
        .padding(R8.side)
        .foregroundStyle(R8.text)
        .presentationBackground(.black)
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .task { let u = shot.url; im = await Task.detached(priority: .userInitiated) { ShotPage.screenSized(u) }.value }
    }
    private func shapeButton(_ i: Int) -> some View {
        let on = i == pick
        return Button { withAnimation(.snappy(duration: 0.2)) { pick = i; at = CGPoint(x: 0.5, y: 0.5) }; Haptics.tick() } label: {
            Text(shapes[i].0).font(.subheadline.weight(.semibold)).foregroundStyle(on ? R8.accent : R8.text)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background { if on { Capsule().fill(R8.selectedPillColour) } }
                .overlay { if on { Capsule().strokeBorder(R8.accent.opacity(0.45), lineWidth: 1) } }
                .contentShape(Capsule())
        }
        .buttonStyle(GlassPress())
    }
    private func canvas(_ im: UIImage, _ room: CGSize) -> some View {
        let fit: CGSize = Self.fit(im.size, in: room)
        let box: CGRect = Self.box(fit, ratio: shapes[pick].1, at: at)
        let drag = DragGesture(minimumDistance: 0).onChanged { v in
            if from == nil { from = at }
            let roomX = fit.width - box.width, roomY = fit.height - box.height
            let f = from ?? at
            at = CGPoint(x: roomX > 0 ? min(max(f.x + v.translation.width / roomX, 0), 1) : 0.5,
                         y: roomY > 0 ? min(max(f.y + v.translation.height / roomY, 0), 1) : 0.5)
        }.onEnded { _ in from = nil }
        return ZStack(alignment: .topLeading) {
            Image(uiImage: im).resizable().frame(width: fit.width, height: fit.height)
            Path { p in p.addRect(CGRect(origin: .zero, size: fit)); p.addRect(box) }
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
            Rectangle().strokeBorder(Color.white, lineWidth: 2).frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
        }
        .frame(width: fit.width, height: fit.height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .gesture(drag)
        .position(x: room.width / 2, y: room.height / 2)
    }
    static func fit(_ s: CGSize, in r: CGSize) -> CGSize {
        guard s.width > 0, s.height > 0 else { return r }
        let k = min(r.width / s.width, r.height / s.height)
        return CGSize(width: s.width * k, height: s.height * k)
    }
    /// the kept part, as large as fits, placed by `at`
    static func box(_ s: CGSize, ratio: CGFloat, at: CGPoint) -> CGRect {
        var w = s.width, h = s.height
        if w / h > ratio { w = h * ratio } else { h = w / ratio }
        return CGRect(x: (s.width - w) * at.x, y: (s.height - h) * at.y, width: w, height: h)
    }
}

/// (8 Dec, Pulkit: "skeleton animation for loading, when applicable") the grey a picture's place shows while it loads, with a
/// soft light passing across it, left to right, every 1.4 s. With Reduce Motion on it stays still.
struct Skeleton: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var go = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(white: 0.1)
                if !still {
                    LinearGradient(colors: [.clear, Color.white.opacity(0.07), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: max(80, g.size.width * 0.6))
                        .offset(x: go ? g.size.width : -g.size.width)
                }
            }
            .clipped()
        }
        .onAppear { guard !still else { return }; withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { go = true } }
        .accessibilityHidden(true)
    }
}

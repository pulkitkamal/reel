import UIKit
import ImageIO
import AVFoundation

/// One photo or clip taken in the app.
struct Shot: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let isPhoto: Bool
    var secs: Double
    var film: String
    var fps: Int
    var date: Date
    var saved = false
    /// (6 Dec, Pulkit: "information of cartridge, filter on the images/videos") what it was shot with: the look if one was
    /// on, then the camera and the film, e.g. "Sun haze\n16mm · crème"
    var tag = ""
    /// (8 Dec, QoL "Use this look") the look it was shot with, as a recipe link, so it can be brought back
    var recipe = ""
    /// (5 Dec, audit 4) The small picture is no longer kept inside every shot for good. It lives in a store that holds the
    /// recent ones and lets the rest go when memory is wanted; a copy on disk brings any of them back at once.
    var thumb: UIImage? { Shots.thumbs.object(forKey: url as NSURL) }
    var ratio: CGFloat = 0.75           // width over height, kept so the shot's shape is known without its picture
    var stamp = 0                       // goes up when its small picture arrives, so the screen draws it
    var aspect: CGFloat { ratio }
}

/// Your shots, kept in the app until you delete them (like the web's "Your shots").
final class Shots: ObservableObject {
    @Published var list: [Shot] = []

    static let folder: URL = {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Shots", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private static let infoURL = folder.appendingPathComponent("shots.json")
    private struct Info: Codable { var file: String; var film: String; var fps: Int; var saved: Bool; var secs: Double?; var ratio: Double?; var tag: String?; var recipe: String? = nil }

    /// the small pictures in memory: at most 160, fewer when the phone is short of memory
    static let thumbs: NSCache<NSURL, UIImage> = { let c = NSCache<NSURL, UIImage>(); c.countLimit = 160; return c }()
    /// and on disk, in the phone's own cache folder (not backed up; iOS may clear it, and they are simply made again)
    private static let thumbDir: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ShotThumbs", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    private static func thumbFile(_ url: URL, short: Bool = false) -> URL {   // (6 Dec) ".3": made again once, past the start flash
        // (7 Dec) clips under a second (echo, burst) took their picture from the white flash: ".4" makes those again, once
        thumbDir.appendingPathComponent(url.lastPathComponent + (short ? ".4.jpg" : ".3.jpg"))
    }
    private static func isShort(_ s: Shot, _ secs: Double? = nil) -> Bool { !s.isPhoto && (secs ?? s.secs) < 1 }
    private static let thumbIO = DispatchQueue(label: "reel8.thumbs", qos: .userInitiated)
    private var asked: Set<URL> = []
    private var saveQueued = false
    // (6 Dec, Pulkit on the phone: "gallery doesn't register taps, one thumbnail opens something else", "camera doesn't
    // work") with ".3" every clip's small picture was made again, all of them at once: dozens of videos opened together,
    // which took the phone's video chip from the camera, and each picture that arrived changed the shots list, so the
    // whole Gallery (and an open shot's pages) was rebuilt under the finger, many times a second. Now clips are read one
    // at a time, and the pictures that arrive are put on the list together, a few times a second at most.
    private var clipQueue: [(Shot, Bool)] = []
    private var clipBusy = false
    private var pending: [UUID: (ratio: CGFloat?, secs: Double?)] = [:]
    private var flushQueued = false

    /// Called as a shot comes onto the screen: its small picture is fetched from memory, or from disk, or made.
    func wantThumb(_ s: Shot) {
        if Self.thumbs.object(forKey: s.url as NSURL) != nil || asked.contains(s.url) { return }
        asked.insert(s.url)
        Self.thumbIO.async {                                    // (6 Dec) one reader, not one per tile on the screen
            // (12 Dec, lag measure: the gallery froze ~150 ms every couple of seconds while scrolling) a picture read from a
            // file is only unpacked when first drawn, on the main thread, mid-scroll; it is unpacked here, off the screen's thread
            if let f = UIImage(contentsOfFile: Self.thumbFile(s.url, short: Self.isShort(s)).path) {
                let t = f.preparingForDisplay() ?? f
                DispatchQueue.main.async { self.setThumb(t, s, store: false) }
            } else if s.isPhoto {
                let t = Self.smallFromFile(s.url).map { $0.preparingForDisplay() ?? $0 }
                DispatchQueue.main.async { if let t { self.setThumb(t, s) } else { self.asked.remove(s.url) } }
            } else {
                DispatchQueue.main.async { self.makeThumb(s) }          // a clip: its first frame is read (it stays "asked" until that is done)
            }
        }
    }
    private func setThumb(_ t: UIImage, _ s: Shot, secs: Double? = nil, store: Bool = true) {
        Self.thumbs.setObject(t, forKey: s.url as NSURL)
        asked.remove(s.url)
        pending[s.id] = (t.size.height > 0 ? t.size.width / t.size.height : nil, secs)
        flushSoon()
        if store {
            let file = Self.thumbFile(s.url, short: Self.isShort(s, secs))
            DispatchQueue.global(qos: .utility).async { if let d = t.jpegData(compressionQuality: 0.8) { try? d.write(to: file) } }
            saveInfoSoon()
        }
    }
    /// the pictures that arrived are put on the list in one change
    private func flushSoon() {
        guard !flushQueued else { return }
        flushQueued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.flushQueued = false
            let p = self.pending; self.pending = [:]
            guard !p.isEmpty else { return }
            var l = self.list
            for i in l.indices { if let c = p[l[i].id] { if let r = c.ratio { l[i].ratio = r }; if let x = c.secs { l[i].secs = x }; l[i].stamp += 1 } }
            self.list = l
        }
    }
    /// many small pictures can arrive together: the list is written once, a moment later
    private func saveInfoSoon() {
        guard !saveQueued else { return }
        saveQueued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.saveQueued = false; self.saveInfo() }
    }
    /// How much room the shots take on the phone, worked out off to the side.
    func space(_ done: @escaping (String) -> Void) {
        let urls = list.map { $0.url }
        DispatchQueue.global(qos: .utility).async {
            var n: Int64 = 0
            for u in urls { n += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            let f = ByteCountFormatter(); f.countStyle = .file; f.allowedUnits = [.useMB, .useGB]
            let text = f.string(fromByteCount: n)
            DispatchQueue.main.async { done(text) }
        }
    }

    init() {
        load()
        // (8 Dec, Pulkit's recording: the gallery was black after coming back to the app) iOS empties the small pictures'
        // store while the app is away or short of memory; the tiles on screen are told to ask again
        let again: (Notification) -> Void = { [weak self] _ in
            DispatchQueue.main.async { guard let self else { return }; self.asked.removeAll(); self.thumbEpoch += 1 }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main, using: again)
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main, using: again)
    }
    @Published var thumbEpoch = 0

    private func load() {
        Recorder.tidySpares()                   // (13 Dec night) a clip a crash left in Spare comes into Shots; unused spares go
        let fm = FileManager.default
        let info = (try? Data(contentsOf: Self.infoURL)).flatMap { try? JSONDecoder().decode([String: Info].self, from: $0) } ?? [:]
        let files = ((try? fm.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.creationDateKey])) ?? [])
            .filter { ["mov", "jpg"].contains($0.pathExtension) }
        var out: [Shot] = []
        for f in files {
            let d = (try? f.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            let i = info[f.lastPathComponent]
            var s = Shot(url: f, isPhoto: f.pathExtension == "jpg", secs: i?.secs ?? 0,
                         film: i?.film ?? "", fps: i?.fps ?? 18, date: d, saved: i?.saved ?? false)
            if let r = i?.ratio, r > 0 { s.ratio = CGFloat(r) }
            s.tag = i?.tag ?? ""; s.recipe = i?.recipe ?? ""
            out.append(s)
        }
        list = out.sorted { $0.date > $1.date }
        // only clips whose length is not yet on record are opened at launch (new ones, and one cut off by a crash)
        for s in list where !s.isPhoto && (info[s.url.lastPathComponent]?.secs ?? 0) <= 0 { makeThumb(s, atLaunch: true) }
        if let first = list.first { wantThumb(first) }          // the Shots button on the camera screen shows it
    }

    /// (16 Dec, the "can't open ... fileExists == false" error right after a photo) a new photo is shown before its file is
    /// written (it is written off to the side); whoever reads it waits for it, up to 3 seconds. Called off the screen's thread.
    static func waitForFile(_ url: URL) {
        var n = 0
        while !FileManager.default.fileExists(atPath: url.path) && n < 60 { Thread.sleep(forTimeInterval: 0.05); n += 1 }
    }
    /// A small picture read from the file without opening the whole photo.
    static func smallFromFile(_ url: URL) -> UIImage? {
        waitForFile(url)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opt: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceThumbnailMaxPixelSize: 640]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opt as CFDictionary).map { UIImage(cgImage: $0) }
    }

    private func saveInfo() {
        var d: [String: Info] = [:]
        for s in list { d[s.url.lastPathComponent] = Info(file: s.url.lastPathComponent, film: s.film, fps: s.fps, saved: s.saved, secs: s.secs, ratio: Double(s.ratio), tag: s.tag, recipe: s.recipe) }
        if let data = try? JSONEncoder().encode(d) { try? data.write(to: Self.infoURL, options: .atomic) }   // (11 Dec, audit) whole or not at all: a half-written list lost every shot's film name and saved mark
    }

    static func small(_ im: UIImage) -> UIImage {
        let w: CGFloat = 480, h = w * im.size.height / max(im.size.width, 1)
        let f = UIGraphicsImageRendererFormat(); f.scale = 2        // (14 Dec) was the screen's 3x: 1440 wide for a small picture
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { _ in im.draw(in: CGRect(x: 0, y: 0, width: w, height: h)) }
    }

    private func makeThumb(_ s: Shot, atLaunch: Bool = false) {
        clipQueue.append((s, atLaunch))
        nextClip()
    }
    private func nextClip() {
        guard !clipBusy, !clipQueue.isEmpty else { return }
        clipBusy = true
        let (s, atLaunch) = clipQueue.removeFirst()
        readClip(s, atLaunch: atLaunch) { [weak self] in
            DispatchQueue.main.async { self?.clipBusy = false; self?.nextClip() }
        }
    }
    private func readClip(_ s: Shot, atLaunch: Bool, done: @escaping () -> Void) {
        let a = AVURLAsset(url: s.url)
        let g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 480, height: 640)
        Task {
            let secs = (try? await a.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
            // (6 Dec, seen in the Simulator: blank cream tiles) a roll starts with the film's white flash, so the picture is
            // taken from the middle of the clip, past the flash; a very short clip still gets its first frame
            let at = secs.isFinite && secs >= 1 ? secs / 2 : (secs.isFinite && secs > 0 ? secs * 0.75 : 0.1)   // the middle; (7 Dec) a short echo or burst clip from late in it, past the white flash (its gallery button showed a blank circle)
            let cg = try? await g.image(at: CMTime(seconds: at, preferredTimescale: 600)).image
            // (5 Dec, audit 5) a clip cut off by a crash or a force-quit cannot be opened at all: it has no length and no
            // picture. Found at launch, it is removed, where it used to sit in Shots as a blank 0:00 tile for ever.
            if atLaunch, cg == nil, !(secs.isFinite && secs > 0), (try? await a.load(.isPlayable)) != true {
                await MainActor.run {
                    try? FileManager.default.removeItem(at: s.url)
                    self.list.removeAll { $0.id == s.id }; self.saveInfo()
                }
                done()
                return
            }
            await MainActor.run {
                if let cg { self.setThumb(UIImage(cgImage: cg), s, secs: secs.isFinite ? secs : 0) }
                else { self.asked.remove(s.url); if let i = self.list.firstIndex(where: { $0.id == s.id }) { self.list[i].secs = secs.isFinite ? secs : 0 } }
            }
            done()
        }
    }

    /// what the camera screen is shooting with right now; set by the camera screen, written onto each new shot
    static var nowTag = ""
    static var nowRecipe = ""                  // (8 Dec) and the look itself, as a recipe link
    func addClip(_ url: URL, film: String, fps: Int) {
        var s = Shot(url: url, isPhoto: false, secs: 0, film: film, fps: fps, date: Date())
        s.tag = Self.nowTag; s.recipe = Self.nowRecipe
        list.insert(s, at: 0); saveInfo(); makeThumb(s)
        autoSave(s)
    }

    /// (7 Dec, quality of life) Settings > Lab > "Save to Photos too": each new shot is also copied to the iPhone's Photos
    var lastAutoSaveFailed = false
    private func autoSave(_ s: Shot, after: Double = 0) {
        guard UserDefaults.standard.bool(forKey: "autoPhotos") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + after) { self.save(s) { ok in self.lastAutoSaveFailed = !ok } }
    }

    /// (7 Dec, sideways shooting) a photo taken with the phone on its side is turned upright: 90 turns it a quarter left,
    /// -90 a quarter right, as the phone was held
    static func upright(_ im: UIImage, turn: Int) -> UIImage {
        guard turn != 0, let cg = im.cgImage else { return im }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: h, height: w), format: f).image { c in
            let g = c.cgContext
            if turn > 0 { g.translateBy(x: 0, y: w); g.rotate(by: -.pi / 2) } else { g.translateBy(x: h, y: 0); g.rotate(by: .pi / 2) }
            UIImage(cgImage: cg).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        }
    }

    /// (7 Dec) the untouched picture kept beside a photo, for "Change look" later
    static let originals: URL = {
        let u = folder.appendingPathComponent("Originals", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static func originalURL(_ shot: URL) -> URL { originals.appendingPathComponent(shot.lastPathComponent) }
    /// (7 Dec, quality of life) a trimmed clip or a recropped photo: kept as a new shot, with what it was shot with
    func addTrimmed(_ url: URL, from s: Shot) {
        var n = Shot(url: url, isPhoto: false, secs: 0, film: s.film, fps: s.fps, date: Date())
        n.tag = s.tag; n.recipe = s.recipe
        list.insert(n, at: 0); saveInfo(); makeThumb(n)
    }
    /// a copy of the photo in a new shape; `at` places the kept part (0...1 of the room it has, the middle by default)
    func addCropped(_ s: Shot, ratio: CGFloat, at: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> Bool {
        guard let im = UIImage(contentsOfFile: s.url.path), let cg = im.cgImage else { return false }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        var r = CGRect(x: 0, y: 0, width: w, height: h)
        if w / h > ratio { r.size.width = (h * ratio).rounded(); r.origin.x = ((w - r.width) * at.x).rounded() }
        else { r.size.height = (w / ratio).rounded(); r.origin.y = ((h - r.height) * at.y).rounded() }
        guard let c = cg.cropping(to: r) else { return false }
        let u = Self.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 100))-crop.jpg")
        let out = UIImage(cgImage: c)
        guard Self.writeJPEG(out, to: u, date: Date(), film: s.film) else { return false }
        var n = Shot(url: u, isPhoto: true, secs: 0, film: s.film, fps: 0, date: Date())
        n.tag = s.tag; n.recipe = s.recipe; n.ratio = r.width / max(r.height, 1)
        list.insert(n, at: 0); setThumb(Self.small(out), n); saveInfo()
        return true
    }
    func addPhoto(_ im0: UIImage, film: String, original: UIImage? = nil) {
        let turn = UserDefaults.standard.integer(forKey: "shootTurn")
        // (5 Dec, audit small) hundredths of a second and never a name already taken: two quick photos shared one name, and the second replaced the first
        var u = Self.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 100)).jpg")
        var n = 1
        while FileManager.default.fileExists(atPath: u.path) || list.contains(where: { $0.url == u }) {
            u = Self.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 100))-\(n).jpg"); n += 1
        }
        let now = Date()
        var s = Shot(url: u, isPhoto: true, secs: 0, film: film, fps: 0, date: now)
        s.tag = Self.nowTag; s.recipe = Self.nowRecipe
        // (16 Dec, the "can't open ... fileExists == false" error after each photo) the shot is on the list before its file is
        // written; the gallery then went to read its small picture from the empty path. It is marked as being made already:
        // its small picture comes from the photo itself (setThumb below)
        asked.insert(u)
        list.insert(s, at: 0)
        saveInfo()
        // (audit 9, 13) the file is written off to the side, so a photo no longer hitches the screen, and it carries
        // when it was taken, the app and the film, as a camera's photo should
        // (14 Dec, Pulkit: "clicking the photo lags the screen"; the press watch: screen froze 305 ms) turning the full-detail
        // photo upright and drawing its small picture were still done on the screen's thread: now off to the side as well
        DispatchQueue.global(qos: .userInitiated).async {
            let im = Self.upright(im0, turn: turn)
            let t = Self.small(im)
            DispatchQueue.main.async { self.setThumb(t, s) }
            let orig = original.map { Self.upright($0, turn: turn) }
            // (16 Dec) written beside it and then moved into place, so a reader never finds half a file
            let part = u.appendingPathExtension("part")         // ".jpg.part": never taken for a shot at launch
            if !Self.writeJPEG(im, to: part, date: now, film: film), let data = im.jpegData(compressionQuality: 0.92) { try? data.write(to: part) }
            try? FileManager.default.moveItem(at: part, to: u)
            if let orig, let d = orig.jpegData(compressionQuality: 0.9) { try? d.write(to: Self.originalURL(u)) }
            DispatchQueue.main.async { self.autoSave(s) }                  // once the file is on disk
        }
    }

    /// A JPEG with its details: the date taken, "Reel 8" as the camera's software, and the film in the description.
    static func writeJPEG(_ im: UIImage, to url: URL, date: Date, film: String) -> Bool {
        guard im.imageOrientation == .up, let cg = im.cgImage, let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else { return false }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let when = f.string(from: date)
        var props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.92,
            kCGImagePropertyOrientation: 1,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: when, kCGImagePropertyExifDateTimeDigitized: when,
                                             kCGImagePropertyExifUserComment: "Film: \(film)"] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFSoftware: "Reel 8", kCGImagePropertyTIFFDateTime: when,
                                             kCGImagePropertyTIFFImageDescription: "Shot on Reel 8, film: \(film)"] as [CFString: Any],
        ]
        if let g = Place.shared.gps { props[kCGImagePropertyGPSDictionary] = g }      // (7 Dec) only with "Location on photos" on
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }

    func save(_ s: Shot, done: @escaping (Bool) -> Void) {
        let finish: (Bool) -> Void = { ok in
            DispatchQueue.main.async {
                if ok, let i = self.list.firstIndex(where: { $0.id == s.id }) { self.list[i].saved = true; self.saveInfo() }
                done(ok)
            }
        }
        // (audit 9) the photo's own file goes to Photos, untouched: before, it was opened and compressed a second time
        if s.isPhoto { Recorder.saveToPhotos(photo: s.url, done: finish) }
        else { Recorder.saveToPhotos(video: s.url, done: finish) }
    }

    // MARK: - (7 Dec, quality of life) Recently deleted: a deleted shot waits 30 days in its own folder, and can come back
    struct Gone: Codable, Identifiable, Equatable {
        var file: String; var isPhoto: Bool; var film: String; var fps: Int; var secs: Double; var ratio: Double; var tag: String
        var taken: Date; var deleted: Date
        var recipe: String? = nil
        var id: String { file }
        var url: URL { Shots.goneFolder.appendingPathComponent(file) }
        var daysLeft: Int { max(0, 30 - Int(Date().timeIntervalSince(deleted) / 86400)) }
    }
    static let goneFolder: URL = {
        let u = folder.appendingPathComponent("Deleted", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    private static let goneInfo = goneFolder.appendingPathComponent("deleted.json")
    @Published var gone: [Gone] = Shots.readGone()
    private static func readGone() -> [Gone] {
        let all = (try? Data(contentsOf: goneInfo)).flatMap { try? JSONDecoder().decode([Gone].self, from: $0) } ?? []
        let keep = all.filter { $0.daysLeft > 0 && FileManager.default.fileExists(atPath: $0.url.path) }
        for g in all where !keep.contains(g) {                             // past 30 days: gone for good
            try? FileManager.default.removeItem(at: g.url); try? FileManager.default.removeItem(at: goneFolder.appendingPathComponent(g.file + ".orig"))
        }
        return keep.sorted { $0.deleted > $1.deleted }
    }
    private func writeGone() { if let d = try? JSONEncoder().encode(gone) { try? d.write(to: Self.goneInfo, options: .atomic) } }

    func delete(_ s: Shot) {
        let fm = FileManager.default
        try? fm.removeItem(at: Self.thumbFile(s.url)); try? fm.removeItem(at: Self.thumbFile(s.url, short: true)); Self.thumbs.removeObject(forKey: s.url as NSURL)
        if !s.isPhoto { try? fm.removeItem(at: Burst.gifURL(for: s.url)) }     // a burst's GIF goes with it (made again if wanted)
        let to = Self.goneFolder.appendingPathComponent(s.url.lastPathComponent)
        try? fm.removeItem(at: to)
        if fm.fileExists(atPath: Self.originalURL(s.url).path) {          // its untouched picture waits with it
            let o = Self.goneFolder.appendingPathComponent(s.url.lastPathComponent + ".orig")
            try? fm.removeItem(at: o); try? fm.moveItem(at: Self.originalURL(s.url), to: o)
        }
        if (try? fm.moveItem(at: s.url, to: to)) != nil {
            gone.insert(Gone(file: s.url.lastPathComponent, isPhoto: s.isPhoto, film: s.film, fps: s.fps, secs: s.secs, ratio: Double(s.ratio),
                             tag: s.tag, taken: s.date, deleted: Date(), recipe: s.recipe), at: 0)
            writeGone()
        } else { try? fm.removeItem(at: s.url) }
        list.removeAll { $0.id == s.id }
        saveInfo()
    }
    /// back into the gallery, in its place by the date it was taken
    func restore(_ g: Gone) {
        let to = Self.folder.appendingPathComponent(g.file)
        guard (try? FileManager.default.moveItem(at: g.url, to: to)) != nil else { return }
        try? FileManager.default.moveItem(at: Self.goneFolder.appendingPathComponent(g.file + ".orig"), to: Self.originalURL(to))
        var s = Shot(url: to, isPhoto: g.isPhoto, secs: g.secs, film: g.film, fps: g.fps, date: g.taken)
        s.ratio = CGFloat(g.ratio); s.tag = g.tag; s.recipe = g.recipe ?? ""
        let i = list.firstIndex { $0.date < g.taken } ?? list.count
        list.insert(s, at: i)
        gone.removeAll { $0 == g }
        writeGone(); saveInfo(); wantThumb(s)
    }
    func deleteForGood(_ g: Gone) {
        try? FileManager.default.removeItem(at: g.url)
        try? FileManager.default.removeItem(at: Self.goneFolder.appendingPathComponent(g.file + ".orig"))
        gone.removeAll { $0 == g }
        writeGone()
    }
}

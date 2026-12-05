import UIKit
import ImageIO
import AVFoundation

/// One photo or clip taken in the app.
struct Shot: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let isPhoto: Bool
    var thumb: UIImage?
    var secs: Double
    var film: String
    var fps: Int
    var date: Date
    var saved = false
    var aspect: CGFloat { guard let t = thumb, t.size.height > 0 else { return 0.75 }; return t.size.width / t.size.height }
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
    private struct Info: Codable { var file: String; var film: String; var fps: Int; var saved: Bool }

    init() { load() }

    private func load() {
        let fm = FileManager.default
        let info = (try? Data(contentsOf: Self.infoURL)).flatMap { try? JSONDecoder().decode([String: Info].self, from: $0) } ?? [:]
        let files = ((try? fm.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.creationDateKey])) ?? [])
            .filter { ["mov", "jpg"].contains($0.pathExtension) }
        var out: [Shot] = []
        for f in files {
            let d = (try? f.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            let i = info[f.lastPathComponent]
            let s = Shot(url: f, isPhoto: f.pathExtension == "jpg", thumb: nil, secs: 0,
                         film: i?.film ?? "", fps: i?.fps ?? 18, date: d, saved: i?.saved ?? false)
            out.append(s)
        }
        list = out.sorted { $0.date > $1.date }
        for s in list where !s.isPhoto { makeThumb(s, atLaunch: true) }
        // (5 Dec, audit 4) photos' small pictures are made off to the side, newest first, and read at small size straight
        // from the file. Before, every photo was opened in full on the main thread before the app could show anything.
        let photos = list.filter { $0.isPhoto }
        DispatchQueue.global(qos: .userInitiated).async {
            for s in photos {
                guard let t = Self.smallFromFile(s.url) else { continue }
                DispatchQueue.main.async { if let i = self.list.firstIndex(where: { $0.id == s.id }) { self.list[i].thumb = t } }
            }
        }
    }

    /// A small picture read from the file without opening the whole photo.
    static func smallFromFile(_ url: URL) -> UIImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opt: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceThumbnailMaxPixelSize: 640]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opt as CFDictionary).map { UIImage(cgImage: $0) }
    }

    private func saveInfo() {
        var d: [String: Info] = [:]
        for s in list { d[s.url.lastPathComponent] = Info(file: s.url.lastPathComponent, film: s.film, fps: s.fps, saved: s.saved) }
        if let data = try? JSONEncoder().encode(d) { try? data.write(to: Self.infoURL) }
    }

    static func small(_ im: UIImage) -> UIImage {
        let w: CGFloat = 480, h = w * im.size.height / max(im.size.width, 1)
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { _ in im.draw(in: CGRect(x: 0, y: 0, width: w, height: h)) }
    }

    private func makeThumb(_ s: Shot, atLaunch: Bool = false) {
        let a = AVURLAsset(url: s.url)
        let g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 480, height: 640)
        Task {
            let secs = (try? await a.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
            let cg = try? await g.image(at: CMTime(value: 1, timescale: 10)).image
            // (5 Dec, audit 5) a clip cut off by a crash or a force-quit cannot be opened at all: it has no length and no
            // picture. Found at launch, it is removed, where it used to sit in Shots as a blank 0:00 tile for ever.
            if atLaunch, cg == nil, !(secs.isFinite && secs > 0), (try? await a.load(.isPlayable)) != true {
                await MainActor.run {
                    try? FileManager.default.removeItem(at: s.url)
                    self.list.removeAll { $0.id == s.id }; self.saveInfo()
                }
                return
            }
            await MainActor.run {
                if let i = self.list.firstIndex(where: { $0.id == s.id }) {
                    self.list[i].secs = secs.isFinite ? secs : 0
                    if let cg { self.list[i].thumb = UIImage(cgImage: cg) }
                }
            }
        }
    }

    func addClip(_ url: URL, film: String, fps: Int) {
        let s = Shot(url: url, isPhoto: false, thumb: nil, secs: 0, film: film, fps: fps, date: Date())
        list.insert(s, at: 0); saveInfo(); makeThumb(s)
    }

    func addPhoto(_ im: UIImage, film: String) {
        // (5 Dec, audit small) hundredths of a second and never a name already taken: two quick photos shared one name, and the second replaced the first
        var u = Self.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 100)).jpg")
        var n = 1
        while FileManager.default.fileExists(atPath: u.path) || list.contains(where: { $0.url == u }) {
            u = Self.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 100))-\(n).jpg"); n += 1
        }
        let now = Date()
        list.insert(Shot(url: u, isPhoto: true, thumb: Self.small(im), secs: 0, film: film, fps: 0, date: now), at: 0)
        saveInfo()
        // (audit 9, 13) the file is written off to the side, so a photo no longer hitches the screen, and it carries
        // when it was taken, the app and the film, as a camera's photo should
        DispatchQueue.global(qos: .userInitiated).async {
            if !Self.writeJPEG(im, to: u, date: now, film: film), let data = im.jpegData(compressionQuality: 0.92) { try? data.write(to: u) }
        }
    }

    /// A JPEG with its details: the date taken, "Reel 8" as the camera's software, and the film in the description.
    static func writeJPEG(_ im: UIImage, to url: URL, date: Date, film: String) -> Bool {
        guard im.imageOrientation == .up, let cg = im.cgImage, let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else { return false }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let when = f.string(from: date)
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.92,
            kCGImagePropertyOrientation: 1,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: when, kCGImagePropertyExifDateTimeDigitized: when,
                                             kCGImagePropertyExifUserComment: "Film: \(film)"] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFSoftware: "Reel 8", kCGImagePropertyTIFFDateTime: when,
                                             kCGImagePropertyTIFFImageDescription: "Shot on Reel 8, film: \(film)"] as [CFString: Any],
        ]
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

    func delete(_ s: Shot) {
        try? FileManager.default.removeItem(at: s.url)
        if !s.isPhoto { try? FileManager.default.removeItem(at: Burst.gifURL(for: s.url)) }     // a burst's GIF goes with it
        list.removeAll { $0.id == s.id }
        saveInfo()
    }
}

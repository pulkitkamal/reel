import UIKit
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
            var s = Shot(url: f, isPhoto: f.pathExtension == "jpg", thumb: nil, secs: 0,
                         film: i?.film ?? "", fps: i?.fps ?? 18, date: d, saved: i?.saved ?? false)
            if s.isPhoto { s.thumb = UIImage(contentsOfFile: f.path).map { Self.small($0) } }
            out.append(s)
        }
        list = out.sorted { $0.date > $1.date }
        for s in list where !s.isPhoto { makeThumb(s) }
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

    private func makeThumb(_ s: Shot) {
        let a = AVURLAsset(url: s.url)
        let g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 480, height: 640)
        Task {
            let secs = (try? await a.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
            let cg = try? await g.image(at: CMTime(value: 1, timescale: 10)).image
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
        let u = Self.folder.appendingPathComponent("reel8-\(Int(Date().timeIntervalSince1970 * 10)).jpg")
        guard let data = im.jpegData(compressionQuality: 0.92), (try? data.write(to: u)) != nil else { return }
        list.insert(Shot(url: u, isPhoto: true, thumb: Self.small(im), secs: 0, film: film, fps: 0, date: Date()), at: 0)
        saveInfo()
    }

    func save(_ s: Shot, done: @escaping (Bool) -> Void) {
        let finish: (Bool) -> Void = { ok in
            DispatchQueue.main.async {
                if ok, let i = self.list.firstIndex(where: { $0.id == s.id }) { self.list[i].saved = true; self.saveInfo() }
                done(ok)
            }
        }
        if s.isPhoto, let im = UIImage(contentsOfFile: s.url.path) { Recorder.saveToPhotos(image: im, done: finish) }
        else { Recorder.saveToPhotos(video: s.url, done: finish) }
    }

    func delete(_ s: Shot) {
        try? FileManager.default.removeItem(at: s.url)
        if !s.isPhoto { try? FileManager.default.removeItem(at: Burst.gifURL(for: s.url)) }     // a burst's GIF goes with it
        list.removeAll { $0.id == s.id }
        saveInfo()
    }
}

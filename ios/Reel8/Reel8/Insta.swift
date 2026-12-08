import UIKit

/// (5 Dec, Pulkit: "long pressing in shots - share to insta") Sends a shot straight to Instagram's story or reel maker.
/// Instagram takes the picture from the clipboard, where it is left for five minutes only, and is then opened by its own
/// link. It asks every app for a Meta app number; ours is public, not a secret. A post has no such link on iPhone, so
/// posts go through the usual Share sheet.
enum Insta {
    static let appID = "1443109344688047"
    enum Place { case story, reel }

    /// done(false): Instagram is not on this phone, or the shot could not be read
    static func send(_ shot: Shot, to place: Place, done: @escaping (Bool) -> Void) {
        // (audit 4) ask first whether Instagram is on the phone: before, the shot replaced whatever the person had copied
        // even when there was no Instagram to take it
        guard let probe = URL(string: place == .reel ? "instagram-reels://share" : "instagram-stories://share"),
              UIApplication.shared.canOpenURL(probe) else { done(false); return }
        DispatchQueue.global(qos: .userInitiated).async {
            var item: [String: Any] = ["com.instagram.sharedSticker.appID": appID]
            if shot.isPhoto {
                guard let d = try? Data(contentsOf: shot.url) else { finish(false, done); return }     // (8 Dec, bug check) the JPEG as it is, not opened and squeezed again
                item["com.instagram.sharedSticker.backgroundImage"] = d
            } else {
                guard let d = try? Data(contentsOf: shot.url, options: .mappedIfSafe) else { finish(false, done); return }
                item["com.instagram.sharedSticker.backgroundVideo"] = d
            }
            let link = place == .reel ? "instagram-reels://share" : "instagram-stories://share?source_application=\(appID)"
            DispatchQueue.main.async {
                guard let url = URL(string: link) else { done(false); return }
                UIPasteboard.general.setItems([item], options: [.expirationDate: Date().addingTimeInterval(300)])
                UIApplication.shared.open(url, options: [:]) { ok in
                    if !ok { UIPasteboard.general.items = [] }          // nothing took it: do not leave the picture on the clipboard
                    done(ok)
                }
            }
        }
    }
    private static func finish(_ ok: Bool, _ done: @escaping (Bool) -> Void) { DispatchQueue.main.async { done(ok) } }
}

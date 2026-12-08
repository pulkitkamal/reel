import SwiftUI
import AppIntents

/// (8 Dec, Pulkit: "all" the QoL list) Ways into the app from outside it: the app icon's quick actions (press and hold
/// the icon), and App Shortcuts (Spotlight, Siri, the Shortcuts app and the Action button). Each one only names where
/// to go; the camera screen does the going (ContentView, onReceive QuickAction.note).
enum QuickAction {
    static let note = Notification.Name("reel8.quickAction")
    /// set when the app is opened by one, before the camera screen is there to hear it
    static var pending: String?
    static func fire(_ what: String) {
        pending = what
        DispatchQueue.main.async { NotificationCenter.default.post(name: note, object: what) }
    }
    /// the icon's menu: the three ways to shoot, and the shots
    static func register() {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(type: "video", localizedTitle: "Video", localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "video")),
            UIApplicationShortcutItem(type: "photo", localizedTitle: "Photo", localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "camera")),
            UIApplicationShortcutItem(type: "step", localizedTitle: "Step print", localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "square.on.square.dashed")),
            UIApplicationShortcutItem(type: "shots", localizedTitle: "Shots", localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "photo.on.rectangle")),
        ]
    }
}

final class R8AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        QuickAction.register()
        return true
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { QuickAction.fire(item.type) }          // opened from the icon's menu
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = R8SceneDelegate.self
        return c
    }
}

final class R8SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        QuickAction.fire(shortcutItem.type)                                       // already open: the icon's menu used again
        completionHandler(true)
    }
}

// MARK: - App Shortcuts: Spotlight, Siri, the Shortcuts app, the Action button

struct OpenVideoIntent: AppIntent {
    static let title: LocalizedStringResource = "Film a video"
    static let description = IntentDescription("Opens Reel 8 ready to film.")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { QuickAction.fire("video"); return .result() }
}
struct OpenPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Take a photo"
    static let description = IntentDescription("Opens Reel 8 ready to take a photo.")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { QuickAction.fire("photo"); return .result() }
}
struct OpenStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Step print"
    static let description = IntentDescription("Opens Reel 8 ready for step printing.")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { QuickAction.fire("step"); return .result() }
}

struct Reel8Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenVideoIntent(), phrases: ["Film with \(.applicationName)", "Open \(.applicationName) video"],
                    shortTitle: "Video", systemImageName: "video")
        AppShortcut(intent: OpenPhotoIntent(), phrases: ["Take a photo with \(.applicationName)", "Open \(.applicationName) photo"],
                    shortTitle: "Photo", systemImageName: "camera")
        AppShortcut(intent: OpenStepIntent(), phrases: ["Step print with \(.applicationName)"],
                    shortTitle: "Step print", systemImageName: "square.on.square.dashed")
    }
}

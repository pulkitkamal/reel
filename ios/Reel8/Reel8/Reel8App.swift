import SwiftUI

@main
struct Reel8App: App {
    @UIApplicationDelegateAdaptor(R8AppDelegate.self) private var appDelegate     // (8 Dec) the icon's quick actions
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

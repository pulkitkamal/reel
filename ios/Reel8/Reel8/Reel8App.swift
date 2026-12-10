import SwiftUI

@main
struct Reel8App: App {
    @UIApplicationDelegateAdaptor(R8AppDelegate.self) private var appDelegate     // (8 Dec) the icon's quick actions
    init() {
        // (10 Dec, Pulkit's blind grain test) which letter is which kind of grain is drawn once and kept
        let ud = UserDefaults.standard
        if ud.object(forKey: "grainABmap") == nil { ud.set(Int.random(in: 0...1), forKey: "grainABmap") }
        print("Reel8 grain test map: \(ud.integer(forKey: "grainABmap"))")
    }
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

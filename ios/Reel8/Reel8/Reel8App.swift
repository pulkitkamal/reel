import SwiftUI
import CoreText

@main
struct Reel8App: App {
    init() {
        // the web app's two fonts travel inside the app
        var urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        urls += Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        for u in urls { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) }
    }
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

import SwiftUI

@main
struct LXMusicNativeApp: App {
    @StateObject private var player = PlayerEngine()
    @StateObject private var sources = SourceManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(sources)
                .task {
                    await sources.reloadIfNeeded()
                }
        }
    }
}

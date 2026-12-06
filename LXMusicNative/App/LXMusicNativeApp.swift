import SwiftUI

@main
struct LXMusicNativeApp: App {
    @StateObject private var player = PlayerEngine()
    @StateObject private var sources = SourceManager()
    @StateObject private var downloads = DownloadManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(sources)
                .environmentObject(downloads)
                .task {
                    await sources.reloadIfNeeded()
                }
        }
    }
}

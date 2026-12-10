import SwiftUI

@main
struct LXMusicNativeApp: App {
    @StateObject private var player: PlayerEngine
    @StateObject private var sources: SourceManager
    @StateObject private var downloads: DownloadManager
    @StateObject private var coordinator: PlaybackCoordinator
    @StateObject private var playlists: PlaylistStore

    init() {
        let player = PlayerEngine()
        let sources = SourceManager()
        let downloads = DownloadManager()
        _player = StateObject(wrappedValue: player)
        _sources = StateObject(wrappedValue: sources)
        _downloads = StateObject(wrappedValue: downloads)
        _coordinator = StateObject(wrappedValue: PlaybackCoordinator(player: player, sources: sources, downloads: downloads))
        _playlists = StateObject(wrappedValue: PlaylistStore())
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(AM.accent)
                .environmentObject(player)
                .environmentObject(sources)
                .environmentObject(downloads)
                .environmentObject(coordinator)
                .environmentObject(playlists)
                .task {
                    await sources.reloadIfNeeded()
                    // 每次打开 App 检查音源更新（仅链接导入 + 已开启自动更新时生效）
                    await sources.checkUpdateOnLaunch()
                }
        }
    }
}

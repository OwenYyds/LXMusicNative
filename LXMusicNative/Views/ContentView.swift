import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sources: SourceManager
    @State private var showPlayer = false

    var body: some View {
        TabView {
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
            SourcesView()
                .tabItem { Label("音源", systemImage: "antenna.radiowaves.left.and.right") }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let track = player.current {
                MiniPlayerBar(track: track, showPlayer: $showPlayer)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 58)
            }
        }
        .onChange(of: player.current?.id) { _, _ in
            #if DEBUG
            if ProcessInfo.processInfo.environment["LX_AUTO_OPEN_PLAYER"] == "1", player.current != nil {
                showPlayer = true
            }
            #endif
        }
        .sheet(isPresented: $showPlayer) {
            PlayerView()
                .environmentObject(player)
        }
        .alert("播放失败", isPresented: Binding(
            get: { player.errorMessage != nil },
            set: { if !$0 { player.dismissError() } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(player.errorMessage ?? "")
        }
    }
}

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sources: SourceManager
    @State private var showPlayer = false
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(0)
            SourcesView()
                .tabItem { Label("音源", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(1)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
                .tag(2)
        }
        .task {
            #if DEBUG
            if let tab = ProcessInfo.processInfo.environment["LX_AUTO_TAB"] {
                if tab == "sources" { selectedTab = 1 }
                if tab == "settings" { selectedTab = 2 }
            }
            #endif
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
        .fullScreenCover(isPresented: $showPlayer) {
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


struct SettingsView: View {
    @AppStorage("lx.preferredQuality") private var preferredQualityRaw = AudioQuality.k128.rawValue
    @EnvironmentObject private var sources: SourceManager

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("音质偏好", selection: $preferredQualityRaw) {
                        ForEach(AudioQuality.allCases) { quality in
                            Text(quality.title).tag(quality.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                } header: {
                    Text("播放")
                } footer: {
                    Text("播放时优先使用所选音质；如果当前歌曲没有这个音质，会自动改用这首歌能获取到的最高音质。")
                }

                Section("音源") {
                    if let stored = sources.stored {
                        LabeledContent("当前音源", value: stored.name)
                        LabeledContent("状态", value: sources.isLoading ? "加载中" : (sources.info == nil ? "未加载" : "已加载"))
                    } else {
                        Text("尚未导入音源")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("关于") {
                    LabeledContent("版本", value: "0.1.0")
                    Text("个人自签版，仅供自己使用。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Color.clear
                        .frame(height: 72)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .contentMargins(.bottom, 120, for: .scrollContent)
            .navigationTitle("设置")
        }
    }
}

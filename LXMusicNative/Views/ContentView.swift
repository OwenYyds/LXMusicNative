import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sources: SourceManager
    @EnvironmentObject private var downloads: DownloadManager
    @State private var showPlayer = false
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(0)
            DownloadsView()
                .tabItem { Label("下载", systemImage: "arrow.down.circle") }
                .tag(1)
            SourcesView()
                .tabItem { Label("音源", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(2)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
                .tag(3)
        }
        .task {
            #if DEBUG
            if let tab = ProcessInfo.processInfo.environment["LX_AUTO_TAB"] {
                if tab == "downloads" { selectedTab = 1 }
                if tab == "sources" { selectedTab = 2 }
                if tab == "settings" { selectedTab = 3 }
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
                .environmentObject(sources)
                .environmentObject(downloads)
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
    @AppStorage("lx.downloadQuality") private var downloadQualityRaw = AudioQuality.k320.rawValue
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

                Section {
                    Picker("下载音质", selection: $downloadQualityRaw) {
                        ForEach(AudioQuality.allCases) { quality in
                            Text(quality.title).tag(quality.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                } header: {
                    Text("下载")
                } footer: {
                    Text("下载文件保存在 App 容器中。同一 Bundle ID 重新签名/安装不会清除；删除 App 才会清空。下载时会按这个音质匹配，没有对应音质则使用最高可用音质。")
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


struct DownloadsView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var player: PlayerEngine

    var body: some View {
        NavigationStack {
            Group {
                if downloads.records.isEmpty {
                    ContentUnavailableView(
                        "还没有下载",
                        systemImage: "arrow.down.circle",
                        description: Text("在搜索结果或播放页点下载，离线也能听")
                    )
                } else {
                    List {
                        ForEach(downloads.records) { record in
                            row(record)
                        }
                        .onDelete(perform: downloads.remove)
                    }
                    .listStyle(.plain)
                    .contentMargins(.bottom, 90, for: .scrollContent)
                }
            }
            .navigationTitle("已下载")
            .alert("下载失败", isPresented: Binding(
                get: { downloads.errorMessage != nil },
                set: { if !$0 { downloads.dismissError() } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(downloads.errorMessage ?? "")
            }
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.environment["LX_AUTO_PLAY_DOWNLOAD"] == "1",
                   let first = downloads.records.first {
                    play(first)
                }
                #endif
            }
        }
    }

    private func row(_ record: DownloadRecord) -> some View {
        HStack(spacing: 12) {
            TrackCover(track: track(for: record), size: 52, cornerRadius: 8)
            VStack(alignment: .leading, spacing: 4) {
                Text(record.name)
                    .lineLimit(1)
                Text(record.singer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(record.quality)
                    Text(ByteCountFormatter.string(fromByteCount: record.fileSize, countStyle: .file))
                    Text(record.downloadedAt, style: .date)
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
            Spacer()
            Button {
                play(record)
            } label: {
                Image(systemName: player.current?.id == record.id && player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture { play(record) }
    }

    private func track(for record: DownloadRecord) -> MusicTrack {
        var track = record.musicTrack
        track.localCoverURL = downloads.coverURL(record)
        return track
    }

    private func play(_ record: DownloadRecord) {
        let url = downloads.fileURL(record)
        guard FileManager.default.fileExists(atPath: url.path) else {
            downloads.errorMessage = "下载文件不存在，请重新下载"
            return
        }
        if player.current?.id == record.id {
            player.toggle()
            return
        }
        player.play(
            track: track(for: record),
            url: url,
            quality: AudioQuality(rawValue: record.quality) ?? .k128
        )
    }
}

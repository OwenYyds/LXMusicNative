import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sources: SourceManager
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    @EnvironmentObject private var playlists: PlaylistStore

    @AppStorage("lx.preferredQuality") private var preferredQualityRaw = AudioQuality.k128.rawValue
    @State private var keyword = ""
    @State private var platform: MusicPlatform = .kw
    @State private var results: [MusicTrack] = []
    @State private var isSearching = false
    @State private var isLoadingMore = false
    @State private var hasMore = false
    @State private var page = 1
    @State private var playingID: String?
    @State private var errorMessage: String?
    @State private var searchToken = UUID()
    @State private var trackForPlaylist: MusicTrack?
    @State private var showCharts = false

    private var preferredQuality: AudioQuality {
        AudioQuality(rawValue: preferredQualityRaw) ?? .k128
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("平台", selection: $platform) {
                    ForEach(MusicPlatform.searchable) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                if results.isEmpty && !isSearching {
                    ContentUnavailableView(
                        "搜索音乐",
                        systemImage: "music.note",
                        description: Text("输入歌曲、歌手或专辑，支持 KW / KG / QQ / 网易云 / 咪咕")
                    )
                } else {
                    List {
                        Section {
                            ForEach(results) { track in
                                trackRow(track)
                            }
                            if hasMore {
                                Button {
                                    Task { await loadMore() }
                                } label: {
                                    HStack {
                                        Spacer()
                                        if isLoadingMore {
                                            ProgressView()
                                        } else {
                                            Text("加载更多")
                                        }
                                        Spacer()
                                    }
                                }
                                .disabled(isLoadingMore)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .contentMargins(.bottom, player.current == nil ? 0 : 96, for: .scrollContent)
                    .overlay {
                        if isSearching {
                            ProgressView("正在搜索")
                                .padding(20)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
            }
            .navigationTitle("音乐搜索")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCharts = true
                    } label: {
                        Image(systemName: "chart.bar.fill")
                    }
                }
            }
            .searchable(text: $keyword, prompt: "歌曲、歌手或专辑")
            .onSubmit(of: .search) {
                Task { await search(reset: true) }
            }
            .onChange(of: platform) { _, _ in
                let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else {
                    results = []
                    hasMore = false
                    return
                }
                Task { await search(reset: true) }
            }
            .task {
                #if DEBUG
                if let platformValue = ProcessInfo.processInfo.environment["LX_AUTO_PLATFORM"],
                   let autoPlatform = MusicPlatform(rawValue: platformValue) {
                    platform = autoPlatform
                }
                if let qualityValue = ProcessInfo.processInfo.environment["LX_AUTO_QUALITY"],
                   let autoQuality = AudioQuality(rawValue: qualityValue) {
                    preferredQualityRaw = autoQuality.rawValue
                }
                if ProcessInfo.processInfo.environment["LX_AUTO_OPEN_CHARTS"] == "1" {
                    showCharts = true
                }
                if results.isEmpty,
                   let text = ProcessInfo.processInfo.environment["LX_AUTO_SEARCH"],
                   !text.isEmpty {
                    keyword = text
                    await search(reset: true)
                    if ProcessInfo.processInfo.environment["LX_AUTO_PLAY"] == "1",
                       let first = results.first {
                        await sources.reloadIfNeeded()
                        for _ in 0..<20 where sources.info == nil {
                            try? await Task.sleep(nanoseconds: 300_000_000)
                            await sources.reloadIfNeeded()
                        }
                        await play(first)
                    }
                    if ProcessInfo.processInfo.environment["LX_AUTO_SWITCH"] == "1" {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        platform = platform == .kw ? .kg : .kw
                    }
                    if ProcessInfo.processInfo.environment["LX_AUTO_NEXT"] == "1" {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        await coordinator.next()
                    }
                    if ProcessInfo.processInfo.environment["LX_AUTO_DOWNLOAD"] == "1",
                       let first = results.first {
                        await sources.reloadIfNeeded()
                        await downloads.download(track: first, source: sources)
                    }
                }
                #endif
            }
            .alert("提示", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .sheet(item: $trackForPlaylist) { track in
                AddToPlaylistView(track: track)
                    .environmentObject(playlists)
            }
            .sheet(isPresented: $showCharts) {
                ChartsView()
                    .environmentObject(player)
                    .environmentObject(coordinator)
                    .environmentObject(downloads)
                    .environmentObject(sources)
                    .environmentObject(playlists)
            }
            .alert("下载失败", isPresented: Binding(
                get: { downloads.errorMessage != nil },
                set: { if !$0 { downloads.dismissError() } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(downloads.errorMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private func trackRow(_ track: MusicTrack) -> some View {
        HStack(spacing: 12) {
            TrackCover(track: track, size: 52, cornerRadius: 8)
            VStack(alignment: .leading, spacing: 4) {
                Text(track.name)
                    .font(.body)
                    .lineLimit(1)
                Text(track.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(track.platform.title)
                    Text(track.interval)
                    Text(effectiveQuality(for: track).rawValue)
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
            Spacer()
            HStack(spacing: 12) {
                downloadButton(track)
                playButton(track)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if player.current?.id == track.id {
                player.toggle()
            } else {
                Task { await play(track) }
            }
        }
        .contextMenu {
            Button {
                trackForPlaylist = track
            } label: {
                Label("添加到歌单", systemImage: "text.badge.plus")
            }
        }
    }

    private func search(reset: Bool) async {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let token = UUID()
        searchToken = token
        if reset {
            page = 1
            results = []
        }
        DebugLog.write("[SEARCH] \(platform.rawValue) \(text)")
        isSearching = true
        errorMessage = nil
        do {
            let items = try await SearchService.shared.search(platform: platform, keyword: text, page: page)
            guard searchToken == token else { return }
            if reset {
                results = items
            } else {
                results.append(contentsOf: items)
            }
            hasMore = !items.isEmpty
            let snapshot = results
            Task { await enrichCovers(snapshot, token: token) }
        } catch {
            guard searchToken == token else { return }
            errorMessage = error.localizedDescription
            hasMore = false
        }
        if searchToken == token {
            isSearching = false
        }
    }

    private func loadMore() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let token = searchToken
        let requestedPlatform = platform
        page += 1
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let items = try await SearchService.shared.search(platform: requestedPlatform, keyword: text, page: page)
            guard searchToken == token, platform == requestedPlatform else { return }
            results.append(contentsOf: items)
            hasMore = !items.isEmpty
        } catch {
            guard searchToken == token, platform == requestedPlatform else { return }
            errorMessage = error.localizedDescription
            page = max(1, page - 1)
            hasMore = false
        }
    }

    @ViewBuilder
    private func downloadButton(_ track: MusicTrack) -> some View {
        Button {
            Task { await downloads.download(track: track, source: sources) }
        } label: {
            if downloads.isDownloading(track) {
                ProgressView()
                    .frame(width: 24, height: 24)
            } else if downloads.isDownloaded(track) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: "arrow.down.circle")
                    .font(.title3)
                    .frame(width: 24, height: 24)
            }
        }
        .buttonStyle(.plain)
        .disabled(downloads.isDownloading(track) || downloads.isDownloaded(track))
    }

    @ViewBuilder
    private func playButton(_ track: MusicTrack) -> some View {
        Button {
            if player.current?.id == track.id {
                player.toggle()
            } else {
                Task { await play(track) }
            }
        } label: {
            if playingID == track.id {
                ProgressView()
                    .frame(width: 30, height: 30)
            } else if player.current?.id == track.id && player.isPlaying {
                Image(systemName: "pause.circle.fill")
                    .font(.title2)
                    .frame(width: 30, height: 30)
            } else {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .frame(width: 30, height: 30)
            }
        }
        .buttonStyle(.plain)
    }

    private func enrichCovers(_ items: [MusicTrack], token: UUID) async {
        await withTaskGroup(of: (Int, URL?).self) { group in
            for (index, track) in items.enumerated() where track.imageURL == nil {
                group.addTask {
                    (index, await CoverService.shared.coverURL(for: track))
                }
            }
            for await (index, url) in group {
                guard let url,
                      searchToken == token,
                      index < results.count,
                      index < items.count,
                      results[index].id == items[index].id else { continue }
                results[index].imageURL = url
            }
        }
    }

    private func effectiveQuality(for track: MusicTrack) -> AudioQuality {
        let allowed = sources.supportedQualities(for: track.platform)
        return track.effectiveQuality(preferred: preferredQuality, allowed: allowed)
    }

    private func play(_ track: MusicTrack) async {
        guard sources.info != nil else {
            errorMessage = "请先在「音源」页导入并加载 LX 音源"
            return
        }
        playingID = track.id
        defer { playingID = nil }
        await coordinator.play(track: track, queue: results)
        if let message = coordinator.errorMessage {
            errorMessage = message
            coordinator.dismissError()
        }
    }
}

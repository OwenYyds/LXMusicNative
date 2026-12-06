import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sources: SourceManager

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

    private var preferredQuality: AudioQuality {
        AudioQuality(rawValue: preferredQualityRaw) ?? .k128
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("平台", selection: $platform) {
                    ForEach(MusicPlatform.allCases) { item in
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
                        description: Text("输入歌曲、歌手或专辑，优先使用 KW / KG")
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
        }
    }

    @ViewBuilder
    private func trackRow(_ track: MusicTrack) -> some View {
        HStack(spacing: 12) {
            cover(track)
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
        .contentShape(Rectangle())
        .onTapGesture {
            if player.current?.id == track.id {
                player.toggle()
            } else {
                Task { await play(track) }
            }
        }
    }

    @ViewBuilder
    private func cover(_ track: MusicTrack) -> some View {
        if let url = track.imageURL {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholderCover
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            placeholderCover
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private var placeholderCover: some View {
        ZStack {
            LinearGradient(colors: [.secondary.opacity(0.25), .secondary.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "music.note")
                .foregroundStyle(.secondary)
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

    private func effectiveQuality(for track: MusicTrack) -> AudioQuality {
        let allowed = sources.supportedQualities(for: track.platform)
        return track.effectiveQuality(preferred: preferredQuality, allowed: allowed)
    }

    private func play(_ track: MusicTrack) async {
        guard sources.info != nil else {
            errorMessage = "请先在「音源」页导入并加载 LX 音源"
            return
        }
        let chosen = effectiveQuality(for: track)
        playingID = track.id
        defer { playingID = nil }
        do {
            let urlString = try await sources.musicURL(for: track, quality: chosen)
            DebugLog.write("[URL] \(track.name) [\(chosen.rawValue)] -> \(urlString)")
            guard let url = URL(string: urlString) else {
                throw AppError.message("音源返回的地址无效")
            }
            player.play(track: track, url: url, quality: chosen)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

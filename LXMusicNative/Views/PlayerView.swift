import SwiftUI
import UIKit

struct MiniPlayerBar: View {
    @EnvironmentObject private var player: PlayerEngine
    let track: MusicTrack
    @Binding var showPlayer: Bool

    var body: some View {
        VStack(spacing: 0) {
            AMHairline()
            HStack(spacing: 12) {
                TrackCover(track: track, size: AM.miniCoverSize, cornerRadius: AM.coverCorner)

                VStack(alignment: .leading, spacing: 1) {
                    Text(track.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(track.singer)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button {
                    player.toggle()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .frame(height: AM.miniPlayerHeight)
        }
        .background(.bar)
        // 保留原有播放进度指示，仅改为贴边细线
        .overlay(alignment: .bottomLeading) {
            GeometryReader { proxy in
                Rectangle()
                    .fill(AM.accent)
                    .frame(width: max(0, proxy.size.width * player.progress), height: 1.5)
            }
            .frame(height: 1.5)
        }
        .contentShape(Rectangle())
        .onTapGesture { showPlayer = true }
    }
}

struct PlayerView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sources: SourceManager
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    @EnvironmentObject private var playlists: PlaylistStore
    @Environment(\.dismiss) private var dismiss
    @GestureState private var dragOffset: CGFloat = 0
    @State private var showQueue = false
    @State private var trackForPlaylist: MusicTrack?
    @State private var showLyrics = false
    @State private var backgroundImage: UIImage?
    @StateObject private var lyrics = LyricsController()

    var body: some View {
        VStack(spacing: 0) {
                header
                Spacer(minLength: 8)
                Group {
                    if showLyrics {
                        LyricsPanel(
                            lyrics: lyrics,
                            track: player.current,
                            progressSeconds: player.duration * player.progress,
                            onSeek: { time in
                                guard player.duration > 0 else { return }
                                player.seek(to: min(max(time / player.duration, 0), 1))
                            }
                        )
                        .frame(height: 290)
                    } else {
                        TrackCover(
                            track: player.current ?? placeholderTrack,
                            size: 290,
                            cornerRadius: AM.largeCoverCorner
                        )
                        .shadow(color: .black.opacity(0.45), radius: 26, y: 16)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !showLyrics else { return }
                    withAnimation(.easeInOut(duration: 0.2)) { showLyrics.toggle() }
                }
                Spacer(minLength: 14)
                titleBlock
                HStack(spacing: 0) {
                    qualityLabel
                    Spacer(minLength: 0)
                }
                .padding(.top, 6)
                progressBlock
                    .padding(.top, 14)
                controls
                    .padding(.top, 4)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 24)
            .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background)
        .offset(y: max(0, dragOffset))
        .gesture(
            DragGesture()
                .updating($dragOffset) { value, state, _ in
                    if value.translation.height > 0 {
                        state = value.translation.height
                    }
                }
                .onEnded { value in
                    if value.translation.height > 120 {
                        dismiss()
                    }
                }
        )
        .overlay(alignment: .top) {
            if let message = coordinator.transientMessage {
                PlaybackToastBanner(message: message)
                    .padding(.top, 46)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: coordinator.transientMessage)
        .statusBarHidden(false)
        .preferredColorScheme(.dark)
        .task(id: player.current?.id) {
            backgroundImage = nil
            guard let track = player.current else { return }
            backgroundImage = await CoverService.shared.image(for: track)
        }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.environment["LX_AUTO_OPEN_QUEUE"] == "1" {
                showQueue = true
            }
            if ProcessInfo.processInfo.environment["LX_AUTO_OPEN_LYRICS"] == "1" {
                showLyrics = true
            }
            #endif
        }
        .sheet(item: $trackForPlaylist) { track in
            AddToPlaylistView(track: track)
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

    private var background: some View {
        ZStack {
            if let image = backgroundImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 55, opaque: true)
            } else {
                LinearGradient(
                    colors: [AM.accent.opacity(0.55), Color.black],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.28), location: 0),
                    .init(color: .black.opacity(0.18), location: 0.45),
                    .init(color: .black.opacity(0.55), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.45), value: player.current?.id)
    }

    private var header: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .contentShape(Rectangle())
            }
            Spacer()
            Text(showLyrics ? "歌词" : "正在播放")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            Spacer()
            HStack(spacing: 4) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showLyrics.toggle() }
                } label: {
                    Image(systemName: showLyrics ? "photo" : "text.quote")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .contentShape(Rectangle())
                }
                downloadButton
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var downloadButton: some View {
        if let track = player.current {
            Button {
                Task { await downloads.download(track: track, source: sources) }
            } label: {
                Group {
                    if downloads.isDownloading(track) {
                        ProgressView()
                    } else if downloads.isDownloaded(track) {
                        Image(systemName: "arrow.down.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Image(systemName: "arrow.down.circle")
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .contentShape(Rectangle())
            }
            .disabled(downloads.isDownloading(track) || downloads.isDownloaded(track))
        } else {
            Color.clear
                .frame(width: 38, height: 38)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(player.current?.name ?? "未在播放")
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(player.current?.singer ?? "")
                .font(.system(size: 21))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let album = player.current?.albumName, !album.isEmpty {
                Text(album)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var qualityLabel: some View {
        if let quality = player.currentQuality {
            Label(quality.title, systemImage: "waveform")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(.white.opacity(0.16), in: Capsule())
        } else if player.isLoading {
            ProgressView("正在加载音频…")
                .tint(.white)
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    private var progressBlock: some View {
        VStack(spacing: 4) {
            Slider(value: Binding(
                get: { player.progress },
                set: { player.seek(to: $0) }
            ), in: 0...1)
            .tint(.white)
            .disabled(player.duration <= 0)
            HStack {
                Text(timeString(player.progress * player.duration))
                Spacer()
                Text(remainingString())
            }
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(.white.opacity(0.6))
        }
    }

    private func remainingString() -> String {
        let remaining = player.duration - player.progress * player.duration
        guard remaining.isFinite, player.duration > 0 else { return "-00:00" }
        let total = Int(max(0, remaining.rounded()))
        return String(format: "-%02d:%02d", total / 60, total % 60)
    }

    private var controls: some View {
        VStack(spacing: 18) {
            HStack(spacing: 58) {
                Button {
                    Task { await coordinator.previous() }
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .contentShape(Rectangle())
                }
                Button {
                    player.toggle()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(.white)
                        .frame(width: 74, height: 74)
                        .contentShape(Rectangle())
                }
                Button {
                    Task { await coordinator.next() }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .contentShape(Rectangle())
                }
            }
            HStack(spacing: 28) {
                Button {
                    coordinator.toggleMode()
                } label: {
                    Label(coordinator.mode.title, systemImage: coordinator.mode.systemImage)
                }
                Button {
                    showQueue = true
                } label: {
                    Label("播放列表 \(coordinator.queue.count)", systemImage: "list.bullet")
                }
                Button {
                    trackForPlaylist = player.current
                } label: {
                    Label("收藏", systemImage: "plus.circle")
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.75))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showQueue) {
            PlaylistView()
                .environmentObject(coordinator)
                .environmentObject(player)
        }
    }

    private func timeString(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}


private extension PlayerView {
    var placeholderTrack: MusicTrack {
        MusicTrack(
            platform: .kw,
            songmid: "placeholder",
            name: "",
            singer: "",
            albumName: "",
            albumId: "",
            interval: "00:00",
            imageURL: nil,
            payload: [:]
        )
    }
}

struct TrackCover: View {
    let track: MusicTrack
    let size: CGFloat
    var cornerRadius: CGFloat = 10

    @State private var fetchedURL: URL?

    private var displayURL: URL? {
        track.imageURL ?? fetchedURL
    }

    var body: some View {
        Group {
            if let local = track.localCoverURL, let image = UIImage(contentsOfFile: local.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let url = displayURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    placeholder
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: track.id) {
            guard track.localCoverURL == nil, track.imageURL == nil, track.platform == .kw else { return }
            if let url = await CoverService.shared.coverURL(for: track) {
                fetchedURL = url
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [Color.accentColor.opacity(0.45), Color.secondary.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .font(.system(size: max(16, size * 0.28), weight: .light))
                .foregroundStyle(.white.opacity(0.9))
        }
    }
}


struct PlaylistView: View {
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    @EnvironmentObject private var player: PlayerEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(coordinator.queue.indices, id: \.self) { index in
                    let track = coordinator.queue[index]
                    HStack(spacing: 12) {
                        TrackCover(track: track, size: 44, cornerRadius: 7)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.name)
                                .lineLimit(1)
                            Text(track.singer)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if index == coordinator.currentIndex {
                            Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Task {
                            await coordinator.playAt(index)
                            dismiss()
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("播放列表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        coordinator.toggleMode()
                    } label: {
                        Label(coordinator.mode.title, systemImage: coordinator.mode.systemImage)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .overlay {
                if coordinator.queue.isEmpty {
                    ContentUnavailableView("播放列表为空", systemImage: "list.bullet")
                }
            }
        }
    }
}


// MARK: - Lyrics

struct LyricsPanel: View {
    @ObservedObject var lyrics: LyricsController
    let track: MusicTrack?
    let progressSeconds: Double
    let onSeek: (Double) -> Void

    @EnvironmentObject private var sources: SourceManager
    @State private var isUserScrolling = false

    var body: some View {
        ZStack {
            switch lyrics.status {
            case .idle, .loading:
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("正在加载歌词")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.7))
                }
            case .unavailable(let message):
                VStack(spacing: 8) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 24))
                        .foregroundStyle(.white.opacity(0.5))
                    Text(message)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("轻点右上角图片按钮返回封面")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                }
            case .loaded:
                lyricsScroll
            }
        }
        .task(id: track?.id) {
            guard let track else { return }
            await lyrics.load(track: track, source: sources)
        }
        .onAppear { lyrics.update(progress: progressSeconds) }
        .onChange(of: progressSeconds) { _, value in
            lyrics.update(progress: value)
        }
    }

    private var lyricsScroll: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 16) {
                    Color.clear.frame(height: 92)
                    ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                        lineView(line, isActive: index == lyrics.currentIndex)
                            .id(index)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onSeek(line.time)
                            }
                    }
                    Color.clear.frame(height: 112)
                }
                .padding(.horizontal, 4)
            }
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.16),
                        .init(color: .black, location: 0.84),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .onChange(of: lyrics.currentIndex) { _, index in
                guard index >= 0, !isUserScrolling else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
            .simultaneousGesture(
                DragGesture().onChanged { _ in
                    isUserScrolling = true
                }.onEnded { _ in
                    // 用户停止滚动 2 秒后恢复自动跟随
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        isUserScrolling = false
                    }
                }
            )
        }
    }

    private func lineView(_ line: LyricLine, isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(line.text.isEmpty ? "♪" : line.text)
                .font(.system(size: isActive ? 22 : 17, weight: isActive ? .bold : .medium))
                .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.42))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.2), value: isActive)
            if let translation = line.translation, !translation.isEmpty {
                Text(translation)
                    .font(.system(size: isActive ? 15 : 13))
                    .foregroundStyle(isActive ? Color.white.opacity(0.72) : Color.white.opacity(0.32))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

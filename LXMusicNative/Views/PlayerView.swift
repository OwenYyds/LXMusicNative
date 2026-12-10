import SwiftUI
import UIKit
import MediaPlayer
import AVKit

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

    private var hasLyrics: Bool { lyrics.status == .loaded }

    var body: some View {
        VStack(spacing: 0) {
                Capsule()
                    .fill(.white.opacity(0.35))
                    .frame(width: 36, height: 5)
                    .padding(.top, 8)

                header
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                Spacer(minLength: 12)

                contentArea
                    .padding(.horizontal, 16)

                Spacer(minLength: 16)

                progressBlock
                    .padding(.horizontal, 16)

                controls
                    .padding(.top, 12)

                volumeBlock
                    .padding(.horizontal, 16)
                    .padding(.top, 16)

                bottomBar
                    .padding(.top, 12)

            Spacer(minLength: 8)
        }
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
            showLyrics = false
            guard let track = player.current else {
                lyrics.clear()
                return
            }
            backgroundImage = await CoverService.shared.image(for: track)
            await lyrics.load(track: track, source: sources)
            // 默认：有歌词显示歌词，没有歌词显示封面
            withAnimation(.easeInOut(duration: 0.2)) {
                showLyrics = (lyrics.status == .loaded)
            }
        }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.environment["LX_AUTO_OPEN_QUEUE"] == "1" {
                showQueue = true
            }
            if ProcessInfo.processInfo.environment["LX_AUTO_OPEN_LYRICS"] == "1", hasLyrics {
                showLyrics = true
            }
            #endif
        }
        .sheet(item: $trackForPlaylist) { track in
            AddToPlaylistView(track: track)
                .environmentObject(playlists)
        }
        .sheet(isPresented: $showQueue) {
            PlaylistView()
                .environmentObject(coordinator)
                .environmentObject(player)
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

    // MARK: - 背景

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

    // MARK: - 顶部：小封面 + 标题 + 收藏 + 更多

    private var header: some View {
        HStack(spacing: 12) {
            TrackCover(track: player.current ?? placeholderTrack, size: 56, cornerRadius: 6)

            VStack(alignment: .leading, spacing: 2) {
                Text(player.current?.name ?? "未在播放")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(player.current?.singer ?? "")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                trackForPlaylist = player.current
            } label: {
                Image(systemName: "star")
                    .font(.system(size: 19))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(player.current == nil)

            Menu {
                Button {
                    if let track = player.current {
                        Task { await downloads.download(track: track, source: sources) }
                    }
                } label: {
                    Label(
                        (player.current.map { downloads.isDownloaded($0) } ?? false) ? "已下载" : "下载",
                        systemImage: "arrow.down.circle"
                    )
                }
                .disabled(player.current == nil || (player.current.map { downloads.isDownloaded($0) } ?? true))

                Button {
                    trackForPlaylist = player.current
                } label: {
                    Label("添加到歌单", systemImage: "text.badge.plus")
                }

                Section {
                    if let track = player.current {
                        Text("\(track.platform.title) · \(player.currentQuality?.rawValue ?? "-")")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 封面 / 歌词

    private var contentArea: some View {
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
            } else {
                TrackCover(
                    track: player.current ?? placeholderTrack,
                    size: 300,
                    cornerRadius: AM.largeCoverCorner
                )
                .shadow(color: .black.opacity(0.45), radius: 26, y: 16)
            }
        }
        .frame(height: 320)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            guard hasLyrics else { return }
            withAnimation(.easeInOut(duration: 0.2)) { showLyrics.toggle() }
        }
    }

    // MARK: - 进度 / 控制 / 音量 / 底部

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

    private var controls: some View {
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
                    .font(.system(size: 44))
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
        .buttonStyle(.plain)
    }

    private var volumeBlock: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            VolumeSlider()
                .frame(maxWidth: .infinity)
                .frame(height: 24)
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            bottomButton(systemImage: "text.quote", enabled: hasLyrics, highlighted: showLyrics) {
                withAnimation(.easeInOut(duration: 0.2)) { showLyrics.toggle() }
            }
            AirPlayRouteButton()
                .frame(maxWidth: .infinity)
                .frame(height: 40)
            bottomButton(systemImage: "list.bullet", enabled: true, highlighted: showQueue) {
                showQueue = true
            }
        }
        .padding(.horizontal, 40)
    }

    private func bottomButton(systemImage: String, enabled: Bool, highlighted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 20))
                .foregroundStyle(enabled ? Color.white.opacity(highlighted ? 1.0 : 0.75) : Color.white.opacity(0.25))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func timeString(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func remainingString() -> String {
        let remaining = player.duration - player.progress * player.duration
        guard remaining.isFinite, player.duration > 0 else { return "-00:00" }
        let total = Int(max(0, remaining.rounded()))
        return String(format: "-%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - 系统音量 / AirPlay

@MainActor
final class VolumeController: ObservableObject {
    static let shared = VolumeController()

    @Published private(set) var volume: Float = 0.5
    private let volumeView = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 20, height: 20))
    private var observer: NSKeyValueObservation?

    private init() {
        let session = AVAudioSession.sharedInstance()
        volume = session.outputVolume
        observer = session.observe(\.outputVolume) { [weak self] session, _ in
            Task { @MainActor in
                self?.volume = session.outputVolume
            }
        }
    }

    /// 通过系统 MPVolumeView 的内部 slider 调整系统音量
    func set(_ value: Float) {
        let clamped = min(max(value, 0), 1)
        volume = clamped
        guard let slider = volumeView.subviews.compactMap({ $0 as? UISlider }).first else { return }
        slider.value = clamped
    }
}

/// Apple Music 风格的细音量条（读写系统音量）
struct VolumeSlider: View {
    @ObservedObject private var controller = VolumeController.shared

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let knobSize: CGFloat = 12
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(height: 5)
                Capsule()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: width * CGFloat(controller.volume), height: 5)
                Circle()
                    .fill(Color.white)
                    .frame(width: knobSize, height: knobSize)
                    .offset(x: min(max(width * CGFloat(controller.volume) - knobSize / 2, 0), width - knobSize))
            }
            .frame(height: 24)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let progress = min(max(value.location.x / width, 0), 1)
                        controller.set(Float(progress))
                    }
            )
            .background(VolumeViewHost(view: VolumeController.shared))
        }
        .frame(height: 24)
    }
}

/// 把 MPVolumeView 放进视图层级，保证内部 slider 能真正控制系统音量
private struct VolumeViewHost: UIViewRepresentable {
    let view: VolumeController

    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: .zero)
        container.isUserInteractionEnabled = false
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct AirPlayRouteButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .white
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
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
    @EnvironmentObject private var playlists: PlaylistStore
    @Environment(\.dismiss) private var dismiss
    @State private var trackForPlaylist: MusicTrack?

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 14)

            modeButtons
                .padding(.horizontal, 16)
                .padding(.top, 14)

            queueList
        }
        .background(Color(.systemBackground))
        .sheet(item: $trackForPlaylist) { track in
            AddToPlaylistView(track: track)
                .environmentObject(playlists)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            if let track = player.current {
                TrackCover(track: track, size: 56, cornerRadius: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.name)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                    Text(track.singer)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Button {
                    trackForPlaylist = track
                } label: {
                    Image(systemName: "star")
                        .font(.system(size: 19))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text("播放列表")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 19))
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var modeButtons: some View {
        HStack(spacing: 12) {
            modePill(
                systemImage: "shuffle",
                isOn: coordinator.isShuffle,
                title: "随机播放"
            ) {
                coordinator.toggleShuffle()
            }
            modePill(
                systemImage: coordinator.repeatMode.systemImage,
                isOn: coordinator.repeatMode != .off,
                title: coordinator.repeatMode.title
            ) {
                coordinator.cycleRepeatMode()
            }
            Spacer()
        }
    }

    private func modePill(systemImage: String, isOn: Bool, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isOn ? Color(.systemBackground) : .primary)
                .frame(width: 62, height: 38)
                .background(
                    Capsule().fill(isOn ? Color.primary : Color.primary.opacity(0.08))
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var queueList: some View {
        List {
            Section {
                ForEach(coordinator.queue.indices, id: \.self) { index in
                    row(index)
                }
            } header: {
                Text(coordinator.isShuffle ? "随机播放队列" : "待播清单")
                    .font(.system(size: 20, weight: .bold))
                    .textCase(nil)
                    .foregroundStyle(.primary)
                    .padding(.leading, -4)
            }
        }
        .listStyle(.plain)
        .overlay {
            if coordinator.queue.isEmpty {
                ContentUnavailableView("播放列表为空", systemImage: "list.bullet")
            }
        }
    }

    private func row(_ index: Int) -> some View {
        let track = coordinator.queue[index]
        return HStack(spacing: 12) {
            TrackCover(track: track, size: AM.rowCoverSize, cornerRadius: AM.coverCorner)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.name)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
                Text(track.singer)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if index == coordinator.currentIndex {
                Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(AM.accent)
            } else {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .listRowSeparator(.hidden)
        .overlay(alignment: .bottom) {
            AMHairline().padding(.leading, AM.rowCoverSize + 12)
        }
        .onTapGesture {
            Task {
                await coordinator.playAt(index)
                dismiss()
            }
        }
    }
}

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
                    Color.clear.frame(height: 56)
                    ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                        lineView(line, isActive: index == lyrics.currentIndex)
                            .id(index)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onSeek(line.time)
                            }
                    }
                    Color.clear.frame(height: 72)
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

import SwiftUI
import UIKit

struct MiniPlayerBar: View {
    @EnvironmentObject private var player: PlayerEngine
    let track: MusicTrack
    @Binding var showPlayer: Bool

    var body: some View {
        HStack(spacing: 12) {
            TrackCover(track: track, size: 40, cornerRadius: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(track.singer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            GeometryReader { proxy in
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: max(0, proxy.size.width * player.progress), height: 2)
            }
            .frame(height: 2)
            .padding(.horizontal, 12)
        }
        .contentShape(Rectangle())
        .onTapGesture { showPlayer = true }
    }

}

struct PlayerView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sources: SourceManager
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss
    @GestureState private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                header
                Spacer(minLength: 12)
                TrackCover(track: player.current ?? placeholderTrack, size: 292, cornerRadius: 26)
                    .shadow(color: .black.opacity(0.20), radius: 28, y: 14)
                Spacer(minLength: 18)
                titleBlock
                qualityLabel
                    .padding(.top, 8)
                progressBlock
                    .padding(.top, 22)
                controls
                    .padding(.top, 18)
                Spacer(minLength: 24)
            }
            .padding(.horizontal, 28)
            .padding(.top, 8)
        }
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
        .statusBarHidden(false)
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
        LinearGradient(
            colors: [
                Color.accentColor.opacity(0.35),
                Color.accentColor.opacity(0.10),
                Color(.systemBackground),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.headline)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
            }
            Spacer()
            Text("正在播放")
                .font(.headline)
            Spacer()
            downloadButton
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
                .font(.headline)
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
            }
            .disabled(downloads.isDownloading(track) || downloads.isDownloaded(track))
        } else {
            Color.clear
                .frame(width: 38, height: 38)
        }
    }

    private var titleBlock: some View {
        VStack(spacing: 6) {
            Text(player.current?.name ?? "未在播放")
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text(player.current?.singer ?? "")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let album = player.current?.albumName, !album.isEmpty {
                Text(album)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var qualityLabel: some View {
        if let quality = player.currentQuality {
            Label(quality.title, systemImage: "waveform")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
        } else if player.isLoading {
            ProgressView("正在加载音频…")
        }
    }

    private var progressBlock: some View {
        VStack(spacing: 6) {
            Slider(value: Binding(
                get: { player.progress },
                set: { player.seek(to: $0) }
            ), in: 0...1)
            .disabled(player.duration <= 0)
            HStack {
                Text(timeString(player.progress * player.duration))
                Spacer()
                Text(timeString(player.duration))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var controls: some View {
        HStack(spacing: 44) {
            Button {
                let delta = player.duration > 0 ? 15 / player.duration : 0
                player.seek(to: max(0, player.progress - delta))
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.title2)
            }
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 74))
            }
            Button {
                player.stop()
                dismiss()
            } label: {
                Image(systemName: "stop.circle")
                    .font(.title2)
            }
        }
        .buttonStyle(.plain)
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

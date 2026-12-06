import SwiftUI

struct MiniPlayerBar: View {
    @EnvironmentObject private var player: PlayerEngine
    let track: MusicTrack
    @Binding var showPlayer: Bool

    var body: some View {
        HStack(spacing: 12) {
            cover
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

    @ViewBuilder
    private var cover: some View {
        if let url = track.imageURL {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholder
            }
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 7))
        } else {
            placeholder
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }

    private var placeholder: some View {
        ZStack {
            Color.secondary.opacity(0.15)
            Image(systemName: "music.note").foregroundStyle(.secondary)
        }
    }
}

struct PlayerView: View {
    @EnvironmentObject private var player: PlayerEngine
    @Environment(\.dismiss) private var dismiss
    @GestureState private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                header
                Spacer(minLength: 12)
                cover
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
            Color.clear
                .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var cover: some View {
        if let url = player.current?.imageURL {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholder
            }
            .frame(width: 292, height: 292)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.20), radius: 28, y: 14)
        } else {
            placeholder
                .frame(width: 292, height: 292)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .shadow(color: .black.opacity(0.20), radius: 28, y: 14)
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [.accentColor.opacity(0.6), .blue.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "music.note")
                .font(.system(size: 84, weight: .light))
                .foregroundStyle(.white.opacity(0.9))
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

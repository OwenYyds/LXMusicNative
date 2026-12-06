import Foundation
import AVFoundation
import MediaPlayer
import Combine

@MainActor
final class PlayerEngine: NSObject, ObservableObject {
    @Published private(set) var current: MusicTrack?
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var duration: Double = 0
    @Published private(set) var currentQuality: AudioQuality?
    @Published var progress: Double = 0
    @Published var errorMessage: String?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?

    override init() {
        super.init()
        configureAudioSession()
        configureRemoteCommands()
    }

    deinit {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Playback

    func play(track: MusicTrack, url: URL, quality: AudioQuality) {
        configureAudioSession()
        teardownPlayer()
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = true
        self.player = player
        current = track
        currentQuality = quality
        duration = track.duration
        progress = 0
        isLoading = true
        isPlaying = true
        errorMessage = nil

        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in
                switch item.status {
                case .readyToPlay:
                    self?.isLoading = false
                    let seconds = CMTimeGetSeconds(item.duration)
                    DebugLog.write("[PLAY] ready duration=\(seconds)")
                    if seconds.isFinite, seconds > 0 {
                        self?.duration = seconds
                    }
                    self?.updateNowPlaying()
                case .failed:
                    self?.isLoading = false
                    self?.isPlaying = false
                    self?.errorMessage = item.error?.localizedDescription ?? "音频加载失败"
                    DebugLog.write("[PLAY] failed \(String(describing: item.error))")
                default:
                    break
                }
            }
        }

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let seconds = CMTimeGetSeconds(time)
                if self.duration > 0, seconds.isFinite {
                    self.progress = min(max(seconds / self.duration, 0), 1)
                }
                self.updateNowPlaying(elapsed: seconds.isFinite ? seconds : 0)
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.progress = 1
                self?.updateNowPlaying(elapsed: self?.duration ?? 0)
            }
        }

        player.play()
        updateNowPlaying()
    }

    func toggle() {
        guard current != nil else { return }
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard player != nil else { return }
        player?.play()
        isPlaying = true
        updateNowPlaying()
    }

    func seek(to fraction: Double) {
        guard let player, duration > 0 else { return }
        let clamped = min(max(fraction, 0), 1)
        let time = CMTime(seconds: duration * clamped, preferredTimescale: 600)
        player.seek(to: time)
        progress = clamped
        updateNowPlaying(elapsed: duration * clamped)
    }

    func stop() {
        teardownPlayer()
        current = nil
        currentQuality = nil
        isPlaying = false
        isLoading = false
        duration = 0
        progress = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func dismissError() { errorMessage = nil }

    private func teardownPlayer() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        statusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        player?.pause()
        player = nil
    }

    // MARK: - Audio session / remote

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }
    }

    private func updateNowPlaying(elapsed: Double? = nil) {
        guard let current else { return }
        let time = elapsed ?? (duration * progress)
        let info: [String: Any] = [
            MPMediaItemPropertyTitle: current.name,
            MPMediaItemPropertyArtist: current.singer,
            MPMediaItemPropertyAlbumTitle: current.albumName,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

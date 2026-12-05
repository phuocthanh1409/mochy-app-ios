import AVFoundation
import MediaPlayer

@MainActor
final class PlayerService: ObservableObject {
    static let shared = PlayerService()

    @Published var current: Track?
    @Published var isPlaying = false
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var player: AVPlayer?
    private var endObserver: NSObjectProtocol?

    private init() {
        configureAudioSession()
        configureRemoteCommands()
    }

    func play(_ track: Track) async {
        current = track
        isLoading = true
        errorMessage = nil

        do {
            let url = try await InnerTubeClient.shared.audioStreamURL(videoId: track.id)

            // The user may have tapped another song while we were loading
            guard current?.id == track.id else { return }

            let asset = AVURLAsset(
                url: url,
                options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": InnerTubeClient.iosUserAgent]]
            )
            let item = AVPlayerItem(asset: asset)

            if let observer = endObserver {
                NotificationCenter.default.removeObserver(observer)
            }
            endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.isPlaying = false
                }
            }

            if let player = player {
                player.replaceCurrentItem(with: item)
            } else {
                player = AVPlayer(playerItem: item)
            }
            player?.play()
            isPlaying = true
            updateNowPlaying()
        } catch {
            isPlaying = false
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard player?.currentItem != nil else { return }
        player?.play()
        isPlaying = true
        updateNowPlaying()
    }

    // MARK: - System integration

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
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
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let track = current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.subtitle,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
    }
}

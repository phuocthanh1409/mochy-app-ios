import AVFoundation
import Combine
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
    private var itemCancellable: AnyCancellable?
    private var playerCancellable: AnyCancellable?

    private init() {
        configureRemoteCommands()
    }

    func play(_ track: Track) async {
        current = track
        isLoading = true
        errorMessage = nil
        activateAudioSession()

        do {
            let stream = try await InnerTubeClient.shared.audioStream(videoId: track.id)

            // The user may have tapped another song while we were loading
            guard current?.id == track.id else { return }

            let asset = AVURLAsset(
                url: stream.url,
                options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": stream.userAgent]]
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

            // Report real loading failures instead of pretending to play
            itemCancellable = item.publisher(for: \.status)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] status in
                    guard let self = self, status == .failed else { return }
                    let detail = item.error?.localizedDescription ?? "unknown error"
                    var message = "Player failed: \(detail)"
                    if let code = item.errorLog()?.events.last?.errorStatusCode, code != 0 {
                        message += " (HTTP \(code))"
                    }
                    self.errorMessage = message
                    self.isPlaying = false
                }

            if let existing = player {
                existing.replaceCurrentItem(with: item)
            } else {
                let newPlayer = AVPlayer(playerItem: item)
                player = newPlayer
                playerCancellable = newPlayer.publisher(for: \.timeControlStatus)
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] status in
                        self?.isPlaying = (status != .paused)
                    }
            }
            player?.play()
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
        updateNowPlaying()
    }

    func resume() {
        guard player?.currentItem != nil else { return }
        activateAudioSession()
        player?.play()
        updateNowPlaying()
    }

    // MARK: - System integration

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            errorMessage = "Audio session error: \(error.localizedDescription)"
        }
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

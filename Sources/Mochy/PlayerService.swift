import AVFoundation
import Combine
import MediaPlayer

@MainActor
final class PlayerService: ObservableObject {
    static let shared = PlayerService()

    @Published private(set) var queue: [Track] = []
    @Published private(set) var index = -1
    @Published var isPlaying = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0

    var current: Track? {
        (index >= 0 && index < queue.count) ? queue[index] : nil
    }

    /// Three ways to load a song, tried in this order if the previous one fails.
    private enum Mode {
        case direct      // AVPlayer streams the link itself
        case chunked     // our loader fetches small ranges on demand
        case download    // download the whole song, then play the file
    }

    private var player: AVPlayer?
    private var loader: ChunkedLoader?           // must stay alive while playing
    private var currentStream: StreamInfo?
    private var currentMode: Mode = .direct
    private var requestToken = 0
    private var pendingSeek: Double = 0
    private var resumeAfterInterruption = false

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var itemCancellable: AnyCancellable?
    private var playerCancellable: AnyCancellable?

    private let audioQueue = DispatchQueue(label: "mochy.audiosession")

    private init() {
        configureRemoteCommands()
        observeSystemEvents()
    }

    // MARK: - Controls

    /// Plays `track` and keeps the rest of the list as the queue.
    func play(queue newQueue: [Track], startingAt track: Track) {
        guard let start = newQueue.firstIndex(of: track) else { return }
        queue = newQueue
        index = start
        startCurrent()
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

    /// Adds songs to the end of the queue (songs already in it are skipped).
    func append(_ tracks: [Track]) {
        for track in tracks where !queue.contains(track) {
            queue.append(track)
        }
    }

    func next() {
        guard index + 1 < queue.count else { return }
        index += 1
        startCurrent()
    }

    func previous() {
        if currentTime > 3 || index <= 0 {
            seek(to: 0)
        } else {
            index -= 1
            startCurrent()
        }
    }

    func seek(to seconds: Double) {
        guard let player = player else { return }
        let target = max(0, seconds)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in
                self?.currentTime = target
                self?.updateNowPlaying()
            }
        }
    }

    // MARK: - Loading

    private func startCurrent() {
        guard let track = current else { return }
        requestToken += 1
        let token = requestToken

        teardownPlayer()
        isLoading = true
        isPlaying = false
        errorMessage = nil
        currentTime = 0
        duration = 0
        pendingSeek = 0
        currentStream = nil
        activateAudioSession()
        updateNowPlaying()

        Task {
            do {
                let stream = try await InnerTubeClient.shared.audioStream(videoId: track.id)
                guard token == requestToken else { return }
                currentStream = stream
                if stream.durationSeconds > 0 { duration = stream.durationSeconds }
                load(stream: stream, mode: .direct, token: token)
            } catch {
                guard token == requestToken else { return }
                fail(error.localizedDescription)
            }
        }
    }

    private func load(stream: StreamInfo, mode: Mode, token: Int) {
        guard token == requestToken, let track = current else { return }
        currentMode = mode

        switch mode {
        case .direct:
            loader = nil
            let asset = AVURLAsset(
                url: stream.url,
                options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": stream.userAgent]]
            )
            attach(AVPlayerItem(asset: asset), token: token)

        case .chunked:
            guard let chunked = ChunkedLoader(stream: stream) else {
                load(stream: stream, mode: .download, token: token)
                return
            }
            loader = chunked
            let asset = AVURLAsset(url: chunked.assetURL)
            asset.resourceLoader.setDelegate(chunked, queue: chunked.queue)
            attach(AVPlayerItem(asset: asset), token: token)

        case .download:
            loader = nil
            isLoading = true
            Task {
                do {
                    let fileURL = try await AudioDownloader.download(stream: stream, videoId: track.id)
                    guard token == requestToken else { return }
                    attach(AVPlayerItem(url: fileURL), token: token)
                } catch {
                    guard token == requestToken else { return }
                    fail(error.localizedDescription)
                }
            }
        }
    }

    /// Current way of loading failed (at the start or in the middle): try the next one from the same position.
    private func fallbackToNextMode(token: Int, reason: String) {
        guard token == requestToken, let stream = currentStream else { return }
        pendingSeek = currentTime
        switch currentMode {
        case .direct:
            load(stream: stream, mode: .chunked, token: token)
        case .chunked:
            load(stream: stream, mode: .download, token: token)
        case .download:
            fail(reason)
        }
    }

    private func attach(_ item: AVPlayerItem, token: Int) {
        detachObservers()

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, token == self.requestToken else { return }
                self.handleEnded()
            }
        }

        // A link cut in the middle of the song ends here instead of "failed"
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.fallbackToNextMode(token: token, reason: "Stream interrupted")
            }
        }

        itemCancellable = item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                guard let self = self, token == self.requestToken else { return }
                switch status {
                case .readyToPlay:
                    self.isLoading = false
                    if let track = self.current {
                       LibraryStore.shared.recordPlayed(track)
                    }
                    let itemDuration = item.duration.seconds
                    if self.duration <= 0, itemDuration.isFinite { self.duration = itemDuration }
                    if self.pendingSeek > 1 {
                        let target = self.pendingSeek
                        self.pendingSeek = 0
                        self.seek(to: target)
                    }
                    self.updateNowPlaying()
                case .failed:
                    self.fallbackToNextMode(token: token, reason: PlayerService.describeFailure(of: item))
                default:
                    break
                }
            }

        let newPlayer = AVPlayer(playerItem: item)
        player = newPlayer

        playerCancellable = newPlayer.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                self?.isPlaying = (status != .paused)
                self?.updateNowPlaying()
            }

        timeObserver = newPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            let seconds = time.seconds
            Task { @MainActor in
                if seconds.isFinite { self?.currentTime = seconds }
            }
        }

        newPlayer.play()
    }

    private func handleEnded() {
        if index + 1 < queue.count {
            next()
        } else {
            isPlaying = false
            seek(to: 0)
            updateNowPlaying()
        }
    }

    private func fail(_ message: String) {
        teardownPlayer()
        isLoading = false
        isPlaying = false
        errorMessage = message
        updateNowPlaying()
    }

    private func detachObservers() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
            endObserver = nil
        }
        if let observer = failObserver {
            NotificationCenter.default.removeObserver(observer)
            failObserver = nil
        }
        itemCancellable = nil
        playerCancellable = nil
    }

    private func teardownPlayer() {
        detachObservers()
        player?.pause()
        player = nil
        loader = nil
    }

    private static func describeFailure(of item: AVPlayerItem) -> String {
        var message = "Player failed"
        if let nsError = item.error as NSError? {
            message += ": \(nsError.domain) \(nsError.code) \(nsError.localizedDescription)"
        }
        if let event = item.errorLog()?.events.last {
            message += " | log: HTTP \(event.errorStatusCode) \(event.errorDomain)"
        }
        return message
    }

    // MARK: - System integration

    /// setActive can block for seconds when the system is busy, so it runs off the main thread.
    private func activateAudioSession() {
        audioQueue.async {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default)
            try? session.setActive(true)
        }
    }

    private func observeSystemEvents() {
        let center = NotificationCenter.default

        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in
                self?.handleInterruption(typeRaw: typeRaw, optionsRaw: optionsRaw)
            }
        }

        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in
                self?.handleRouteChange(reasonRaw: reasonRaw)
            }
        }
    }

    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt?) {
        guard let raw = typeRaw, let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            resumeAfterInterruption = isPlaying
            if isPlaying { pause() }
        } else {
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw ?? 0)
            activateAudioSession()
            updateNowPlaying()
            if resumeAfterInterruption && options.contains(.shouldResume) {
                resume()
            }
            resumeAfterInterruption = false
        }
    }

    /// Headphones unplugged: pause instead of blasting the speaker.
    private func handleRouteChange(reasonRaw: UInt?) {
        guard let raw = reasonRaw, let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable && isPlaying {
            pause()
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        for command in [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand,
                        center.nextTrackCommand, center.previousTrackCommand,
                        center.changePlaybackPositionCommand] {
            command.isEnabled = true
        }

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
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let position = positionEvent.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let track = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.subtitle,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }
}

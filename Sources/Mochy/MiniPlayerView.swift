import SwiftUI

struct MiniPlayerView: View {
    @ObservedObject private var player = PlayerService.shared
    @State private var showNowPlaying = false
    @State private var showLyrics = false

    var body: some View {
        Group {
            if let track = player.current {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Button {
                            showNowPlaying = true
                        } label: {
                            HStack(spacing: 10) {
                                PlayerArtwork(url: track.thumbnailURL)
                                    .frame(width: 42, height: 42)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(track.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)

                                    Text(player.errorMessage ?? track.subtitle)
                                        .font(.caption)
                                        .foregroundColor(player.errorMessage == nil ? .white.opacity(0.68) : .red)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .layoutPriority(1)

                        Button {
                            player.previous()
                        } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            player.togglePlayPause()
                        } label: {
                            Group {
                                if player.isLoading {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 19, weight: .bold))
                                        .foregroundColor(.white)
                                }
                            }
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(player.isLoading)

                        Button {
                            player.next()
                        } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.16)

                            Color(red: 0.78, green: 0.63, blue: 1.0)
                                .frame(
                                    width: geometry.size.width * progress,
                                    height: 2
                                )
                        }
                    }
                    .frame(height: 2)
                }
                .background(.ultraThinMaterial)
                .background(Color(red: 0.13, green: 0.10, blue: 0.18).opacity(0.78))
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .stroke(Color.white.opacity(0.13), lineWidth: 0.8)
                }
                .shadow(color: .black.opacity(0.28), radius: 12, x: 0, y: 5)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .fullScreenCover(isPresented: $showNowPlaying) {
                    NowPlayingScreen()
                }
                .sheet(isPresented: $showLyrics) {
                    LyricsSheet()
                }
            }
        }
    }

    private var progress: Double {
        guard player.duration.isFinite, player.duration > 0,
              player.currentTime.isFinite else { return 0 }
        return min(max(player.currentTime / player.duration, 0), 1)
    }
}

private struct NowPlayingScreen: View {
    @ObservedObject private var player = PlayerService.shared
    @ObservedObject private var library = LibraryStore.shared
    @Environment(\.presentationMode) private var presentationMode
    @State private var draggingTime: Double?
    @State private var showLyrics = false
    @State private var showQueue = false

    private let accent = Color(red: 0.78, green: 0.63, blue: 1.0)

    var body: some View {
        GeometryReader { geometry in
            let side = artworkSide(size: geometry.size)

            ZStack {
                background

                VStack(spacing: 0) {
                    topBar

                    if let track = player.current {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                PlayerArtwork(url: track.thumbnailURL)
                                    .frame(width: side, height: side)
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                    }
                                    .shadow(color: .black.opacity(0.32), radius: 18, x: 0, y: 10)
                                    .padding(.top, 18)

                                trackDetails(track)
                                    .padding(.top, 22)

                                timeline
                                    .padding(.top, 20)

                                controls
                                    .padding(.top, 18)

                                bottomActions
                                    .padding(.top, 16)
                                    .padding(.bottom, 24)
                            }
                            .frame(maxWidth: 460)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 22)
                        }
                    } else {
                        Spacer()
                        Text("Chưa có bài đang phát")
                            .font(.headline)
                            .foregroundColor(.white.opacity(0.8))
                        Spacer()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showLyrics) {
            LyricsSheet()
        }
        .sheet(isPresented: $showQueue) {
            PlayerQueueScreen()
        }
    }

    private func artworkSide(size: CGSize) -> CGFloat {
        let widthLimit = max(180, size.width - 44)
        let heightLimit = max(180, size.height * 0.39)
        return min(widthLimit, heightLimit, 340)
    }

    private var background: some View {
        ZStack {
            Color.black

            if let url = player.current?.thumbnailURL {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 38)
                        .overlay(Color.black.opacity(0.66))
                } placeholder: {
                    Color.black
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }

            LinearGradient(
                colors: [
                    Color.black.opacity(0.24),
                    Color.black.opacity(0.58),
                    Color.black.opacity(0.94)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack {
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            VStack(spacing: 2) {
                Text("ĐANG PHÁT")
                    .font(.caption2.weight(.bold))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.62))

                Text("Mochy")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
            }

            Spacer()

            Button {
                showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    private func trackDetails(_ track: Track) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(track.title)
                    .font(.title3.weight(.bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(track.subtitle)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.68))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                library.toggleFavorite(track)
            } label: {
                Image(systemName: library.isFavorite(track) ? "heart.fill" : "heart")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(library.isFavorite(track) ? .pink : .white)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var timeline: some View {
        VStack(spacing: 5) {
            if player.duration.isFinite, player.duration > 0 {
                Slider(
                    value: Binding(
                        get: { draggingTime ?? safeCurrentTime },
                        set: { draggingTime = $0 }
                    ),
                    in: 0...max(player.duration, 1),
                    onEditingChanged: { editing in
                        if !editing, let value = draggingTime {
                            player.seek(to: value)
                            draggingTime = nil
                        }
                    }
                )
                .tint(accent)
            } else {
                ProgressView()
                    .tint(accent)
                    .frame(height: 31)
            }

            HStack {
                Text(formatTime(draggingTime ?? safeCurrentTime))
                Spacer()
                Text("-\(formatTime(max(safeDuration - (draggingTime ?? safeCurrentTime), 0)))")
            }
            .font(.caption2.weight(.semibold))
            .foregroundColor(accent.opacity(0.95))
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            Spacer()

            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 27, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 58, height: 56)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                player.togglePlayPause()
            } label: {
                Group {
                    if player.isLoading {
                        ProgressView()
                            .tint(accent)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 40, weight: .medium))
                            .foregroundColor(accent)
                    }
                }
                .frame(width: 68, height: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(player.isLoading)

            Spacer()

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 27, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 58, height: 56)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()
        }
    }

    private var bottomActions: some View {
        HStack {
            Button {
                showLyrics = true
            } label: {
                Label("Lời bài hát", systemImage: "quote.bubble")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(accent)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showQueue = true
            } label: {
                Label("Danh sách phát", systemImage: "text.line.first.and.arrowtriangle.forward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(accent)
            }
            .buttonStyle(.plain)
        }
    }

    private var safeCurrentTime: Double {
        player.currentTime.isFinite ? max(0, player.currentTime) : 0
    }

    private var safeDuration: Double {
        player.duration.isFinite ? max(0, player.duration) : 0
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct PlayerQueueScreen: View {
    @ObservedObject private var player = PlayerService.shared
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        NavigationView {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, track in
                    Button {
                        player.play(queue: player.queue, startingAt: track)
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        HStack(spacing: 11) {
                            PlayerArtwork(url: track.thumbnailURL)
                                .frame(width: 46, height: 46)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(track.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)

                                Text(track.subtitle)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            if index == player.index {
                                Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                    .foregroundColor(.purple)
                            }
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Danh sách phát")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .preferredColorScheme(.dark)
    }
}

private struct PlayerArtwork: View {
    let url: URL?

    var body: some View {
        Group {
            if let url = url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.16, green: 0.11, blue: 0.23))
        .clipped()
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.46, green: 0.25, blue: 0.76),
                    Color(red: 0.13, green: 0.09, blue: 0.20)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: "music.note")
                .font(.system(size: 34, weight: .medium))
                .foregroundColor(.white.opacity(0.82))
        }
    }
}

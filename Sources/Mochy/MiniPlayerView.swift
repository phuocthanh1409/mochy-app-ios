import SwiftUI

struct MiniPlayerView: View {
    @ObservedObject private var player = PlayerService.shared
    @State private var showNowPlaying = false
    @State private var showLyrics = false

    var body: some View {
        Group {
            if let track = player.current {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Button {
                            showNowPlaying = true
                        } label: {
                            HStack(spacing: 11) {
                                PlayerArtworkView(url: track.thumbnailURL)
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(track.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)

                                    Text(player.errorMessage ?? track.subtitle)
                                        .font(.caption)
                                        .foregroundColor(player.errorMessage == nil ? .secondary : .red)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            showLyrics = true
                        } label: {
                            Image(systemName: "quote.bubble")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundColor(.white.opacity(0.85))
                                .frame(width: 36, height: 44)
                        }
                        .buttonStyle(.plain)

                        Button {
                            player.togglePlayPause()
                        } label: {
                            Group {
                                if player.isLoading {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 21, weight: .semibold))
                                        .foregroundColor(.white)
                                }
                            }
                            .frame(width: 40, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(player.isLoading)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)

                    if player.duration > 0 {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Color.white.opacity(0.12)
                                Color.purple
                                    .frame(
                                        width: geometry.size.width *
                                            min(max(player.currentTime / player.duration, 0), 1)
                                    )
                            }
                        }
                        .frame(height: 2)
                    }
                }
                .background(Color(red: 0.09, green: 0.08, blue: 0.12))
                .fullScreenCover(isPresented: $showNowPlaying) {
                    NowPlayingView()
                }
                .sheet(isPresented: $showLyrics) {
                    LyricsSheet()
                }
            }
        }
    }
}

private struct NowPlayingView: View {
    @ObservedObject private var player = PlayerService.shared
    @ObservedObject private var library = LibraryStore.shared
    @Environment(\.presentationMode) private var presentationMode

    @State private var draggingTime: Double?
    @State private var showLyrics = false
    @State private var showQueue = false

    private let accent = Color(red: 0.78, green: 0.63, blue: 1.0)

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                topBar

                if let track = player.current {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            PlayerArtworkView(url: track.thumbnailURL)
                                .aspectRatio(1, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                }
                                .shadow(color: .black.opacity(0.35), radius: 22, x: 0, y: 14)
                                .padding(.horizontal, 30)
                                .padding(.top, 22)

                            trackInfo(track)
                                .padding(.horizontal, 28)
                                .padding(.top, 30)

                            timeline
                                .padding(.horizontal, 30)
                                .padding(.top, 25)

                            controls
                                .padding(.horizontal, 28)
                                .padding(.top, 27)

                            bottomActions
                                .padding(.horizontal, 54)
                                .padding(.top, 30)
                                .padding(.bottom, 30)
                        }
                    }
                } else {
                    Spacer()
                    Text("Chưa có bài đang phát")
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showLyrics) {
            LyricsSheet()
        }
        .sheet(isPresented: $showQueue) {
            PlayerQueueSheet()
        }
    }

    private var background: some View {
        ZStack {
            Color.black

            if let url = player.current?.thumbnailURL {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 40)
                        .overlay(Color.black.opacity(0.62))
                } placeholder: {
                    Color.black
                }
                .ignoresSafeArea()
            }

            LinearGradient(
                colors: [Color.black.opacity(0.25), Color.black.opacity(0.58), Color.black.opacity(0.92)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)

            Spacer()

            VStack(spacing: 3) {
                Text("ĐANG PHÁT")
                    .font(.caption2.weight(.bold))
                    .tracking(1.8)
                    .foregroundColor(.white.opacity(0.65))

                Text("Mochy")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
            }

            Spacer()

            Button {
                showQueue = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func trackInfo(_ track: Track) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                Text(track.title)
                    .font(.title2.weight(.bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(track.subtitle)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.67))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button {
                library.toggleFavorite(track)
            } label: {
                Image(systemName: library.isFavorite(track) ? "heart.fill" : "heart")
                    .font(.system(size: 25, weight: .medium))
                    .foregroundColor(library.isFavorite(track) ? .pink : .white)
                    .frame(width: 46, height: 46)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var timeline: some View {
        VStack(spacing: 8) {
            if player.duration > 0 {
                Slider(
                    value: Binding(
                        get: { draggingTime ?? player.currentTime },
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
                ProgressView().tint(accent)
            }

            HStack {
                Text(formatTime(draggingTime ?? player.currentTime))
                Spacer()
                Text("-\(formatTime(max(player.duration - (draggingTime ?? player.currentTime), 0)))")
            }
            .font(.caption.weight(.semibold))
            .foregroundColor(accent.opacity(0.9))
        }
    }

    private var controls: some View {
        HStack {
            Spacer(minLength: 0)

            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 31, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 54, height: 62)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                player.togglePlayPause()
            } label: {
                Group {
                    if player.isLoading {
                        ProgressView().tint(accent)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 48, weight: .medium))
                            .foregroundColor(accent)
                    }
                }
                .frame(width: 76, height: 70)
            }
            .buttonStyle(.plain)
            .disabled(player.isLoading)

            Spacer()

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 31, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 54, height: 62)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
        }
    }

    private var bottomActions: some View {
        HStack {
            Button {
                showLyrics = true
            } label: {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct PlayerQueueSheet: View {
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
                        HStack(spacing: 12) {
                            PlayerArtworkView(url: track.thumbnailURL)
                                .frame(width: 48, height: 48)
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

                            Spacer()

                            if index == player.index {
                                Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                    .foregroundColor(.purple)
                            }
                        }
                        .padding(.vertical, 4)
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

private struct PlayerArtworkView: View {
    let url: URL?

    var body: some View {
        Group {
            if let url = url {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    placeholder
                }
            } else {
                placeholder
            }
        }
        .background(Color(red: 0.12, green: 0.09, blue: 0.18))
        .clipped()
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.42, green: 0.22, blue: 0.72),
                    Color(red: 0.12, green: 0.09, blue: 0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: "music.note")
                .font(.system(size: 38, weight: .medium))
                .foregroundColor(.white.opacity(0.8))
        }
    }
}

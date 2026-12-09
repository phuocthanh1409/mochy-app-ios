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
                            HStack(spacing: 10) {
                                PlayerArtworkView(url: track.thumbnailURL)
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(track.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .truncationMode(.tail)

                                    Text(player.errorMessage ?? track.subtitle)
                                        .font(.caption)
                                        .foregroundColor(player.errorMessage == nil ? .secondary : .red)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .layoutPriority(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)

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

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.12)
                            Color.purple
                                .frame(width: progressWidth(in: geometry.size.width))
                        }
                    }
                    .frame(height: 2)
                    .clipped()
                }
                .frame(maxWidth: .infinity)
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

    private func progressWidth(in width: CGFloat) -> CGFloat {
        guard player.duration > 0, player.currentTime.isFinite else { return 0 }
        let fraction = min(max(player.currentTime / player.duration, 0), 1)
        return width * CGFloat(fraction)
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
        GeometryReader { geometry in
            let screenWidth = geometry.size.width
            let sideInset: CGFloat = 24
            let artworkSide = max(0, min(screenWidth - sideInset * 2, geometry.size.height * 0.43))

            ZStack {
                background

                VStack(spacing: 0) {
                    topBar
                        .frame(width: screenWidth)
                        .padding(.top, 6)

                    if let track = player.current {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                PlayerArtworkView(url: track.thumbnailURL)
                                    .frame(width: artworkSide, height: artworkSide)
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                    }
                                    .shadow(color: .black.opacity(0.35), radius: 18, x: 0, y: 12)
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 18)

                                trackInfo(track)
                                    .frame(width: screenWidth - sideInset * 2)
                                    .padding(.top, 25)

                                timeline
                                    .frame(width: screenWidth - sideInset * 2)
                                    .padding(.top, 22)

                                playbackControls
                                    .frame(width: screenWidth - sideInset * 2)
                                    .padding(.top, 20)

                                bottomActions
                                    .frame(width: screenWidth - sideInset * 2)
                                    .padding(.top, 22)
                                    .padding(.bottom, 28)
                            }
                            .frame(width: screenWidth)
                        }
                        .frame(width: screenWidth)
                    } else {
                        Spacer()
                        Text("Chưa có bài đang phát")
                            .foregroundColor(.white.opacity(0.8))
                        Spacer()
                    }
                }
                .frame(width: screenWidth, height: geometry.size.height)
                .clipped()
            }
            .frame(width: screenWidth, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea(edges: .bottom)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showLyrics) {
            LyricsSheet()
        }
        .sheet(isPresented: $showQueue) {
            PlayerQueueSheet()
        }
    }

    private var background: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black

                if let url = player.current?.thumbnailURL {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .blur(radius: 38)
                            .overlay(Color.black.opacity(0.68))
                            .clipped()
                    } placeholder: {
                        Color.black
                    }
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
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack {
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 8)

            VStack(spacing: 3) {
                Text("ĐANG PHÁT")
                    .font(.caption2.weight(.bold))
                    .tracking(1.8)
                    .foregroundColor(.white.opacity(0.65))
                    .lineLimit(1)

                Text("Mochy")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 8)

            Button {
                showQueue = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
    }

    private func trackInfo(_ track: Track) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(track.title)
                    .font(.title3.weight(.bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(track.subtitle)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.68))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Button {
                guard let current = player.current else { return }
                library.toggleFavorite(current)
            } label: {
                Image(systemName: player.current.map { library.isFavorite($0) } == true ? "heart.fill" : "heart")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(player.current.map { library.isFavorite($0) } == true ? .pink : .white)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(width: 42)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var timeline: some View {
        VStack(spacing: 7) {
            if player.duration > 0, player.duration.isFinite {
                Slider(
                    value: Binding(
                        get: { min(max(draggingTime ?? player.currentTime, 0), max(player.duration, 1)) },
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
                .frame(maxWidth: .infinity)
            } else {
                ProgressView()
                    .tint(accent)
                    .frame(maxWidth: .infinity)
            }

            HStack {
                Text(formatTime(draggingTime ?? player.currentTime))
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("-\(formatTime(max(player.duration - (draggingTime ?? player.currentTime), 0)))")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundColor(accent.opacity(0.9))
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private var playbackControls: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)

            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 29, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 56, height: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 12)

            Button {
                player.togglePlayPause()
            } label: {
                Group {
                    if player.isLoading {
                        ProgressView().tint(accent)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 44, weight: .medium))
                            .foregroundColor(accent)
                    }
                }
                .frame(width: 68, height: 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(player.isLoading)

            Spacer(minLength: 12)

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 29, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 56, height: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private var bottomActions: some View {
        HStack {
            Button {
                showLyrics = true
            } label: {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Button {
                showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(accent)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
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
                            .frame(maxWidth: .infinity, alignment: .leading)

                            if index == player.index {
                                Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                    .foregroundColor(.purple)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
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

private struct PlayerArtworkView: View {
    let url: URL?

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let url = url {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                    } placeholder: {
                        placeholder
                    }
                } else {
                    placeholder
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .background(Color(red: 0.12, green: 0.09, blue: 0.18))
        .clipped()
    }

    private var placeholder: some View {
        GeometryReader { geometry in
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
                    .font(.system(size: min(38, geometry.size.width * 0.18), weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }
}

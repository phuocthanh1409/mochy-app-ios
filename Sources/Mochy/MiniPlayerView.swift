import SwiftUI

struct MiniPlayerView: View {
    @ObservedObject private var player = PlayerService.shared
    @State private var dragging: Double?
    @State private var showLyrics = false

    var body: some View {
        if let track = player.current {
            VStack(spacing: 6) {
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let error = player.errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                                .lineLimit(5)
                        } else {
                            Text(track.subtitle)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Button {
                        showLyrics = true
                    } label: {
                        Image(systemName: "quote.bubble")
                            .font(.title3)
                    }
                    Button {
                        player.previous()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.title3)
                    }
                    if player.isLoading {
                        ProgressView()
                    } else {
                        Button {
                            player.togglePlayPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title2)
                        }
                    }
                    Button {
                        player.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.title3)
                    }
                }

                if player.duration > 0 {
                    Slider(
                        value: Binding(
                            get: { dragging ?? player.currentTime },
                            set: { dragging = $0 }
                        ),
                        in: 0...max(player.duration, 1),
                        onEditingChanged: { editing in
                            if !editing, let value = dragging {
                                player.seek(to: value)
                                dragging = nil
                            }
                        }
                    )
                    HStack {
                        Text(format(dragging ?? player.currentTime))
                        Spacer()
                        Text(format(player.duration))
                    }
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground))
            .sheet(isPresented: $showLyrics) { LyricsSheet() }
        }
    }

    private func format(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

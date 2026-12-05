import SwiftUI

struct MiniPlayerView: View {
    @ObservedObject private var player = PlayerService.shared

    var body: some View {
        if let track = player.current {
            HStack(spacing: 12) {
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
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground))
        }
    }
}

import SwiftUI

private enum LibrarySection: String, CaseIterable, Identifiable {
    case favorites = "Yêu thích"
    case recent = "Nghe gần đây"

    var id: String { rawValue }
}

struct LibraryView: View {
    @ObservedObject private var library = LibraryStore.shared
    @State private var selection: LibrarySection = .favorites

    private var tracks: [Track] {
        selection == .favorites ? library.favorites : library.history
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    sectionPicker

                    if tracks.isEmpty {
                        emptyState
                    } else {
                        HStack {
                            Text(selection == .favorites ? "BÀI HÁT ĐÃ LƯU" : "PHÁT GẦN ĐÂY")
                                .font(.caption.weight(.bold))
                                .tracking(1.4)
                                .foregroundColor(.secondary)

                            Spacer()

                            if selection == .recent {
                                Button("Xóa lịch sử") {
                                    library.clearHistory()
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.purple)
                            }
                        }
                        .padding(.top, 4)

                        LazyVStack(spacing: 0) {
                            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                                LibraryTrackRow(
                                    track: track,
                                    isFavorite: library.isFavorite(track),
                                    onPlay: { play(track, at: index) },
                                    onFavorite: { library.toggleFavorite(track) }
                                )
                                Divider()
                                    .overlay(Color.white.opacity(0.07))
                                    .padding(.leading, 76)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }

            MiniPlayerView()
        }
        .background(Color.black.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Bộ sưu tập của bạn")
                .font(.caption.weight(.bold))
                .tracking(2)
                .foregroundColor(.purple)

            Text("Thư viện")
                .font(.largeTitle.bold())
                .foregroundColor(.white)

            Text("Nhạc bạn yêu thích và vừa nghe.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sectionPicker: some View {
        HStack(spacing: 8) {
            ForEach(LibrarySection.allCases) { section in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selection = section
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: section == .favorites ? "heart.fill" : "clock.fill")
                        Text(section.rawValue)
                        Text("\(section == .favorites ? library.favorites.count : library.history.count)")
                            .opacity(0.7)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(selection == section ? .white : .secondary)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(selection == section ? Color.purple : Color.white.opacity(0.08))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: selection == .favorites ? "heart" : "clock")
                .font(.system(size: 42, weight: .light))
                .foregroundColor(.purple.opacity(0.8))

            Text(selection == .favorites ? "Chưa có bài yêu thích" : "Chưa có lịch sử nghe")
                .font(.headline)
                .foregroundColor(.white)

            Text(selection == .favorites
                 ? "Chạm biểu tượng trái tim ở một bài hát để lưu vào đây."
                 : "Những bài bạn nghe sẽ xuất hiện ở đây.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 55)
        .padding(.horizontal, 25)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func play(_ track: Track, at index: Int) {
        PlayerService.shared.play(queue: tracks, startingAt: track)
    }
}

private struct LibraryTrackRow: View {
    let track: Track
    let isFavorite: Bool
    let onPlay: () -> Void
    let onFavorite: () -> Void

    var body: some View {
        HStack(spacing: 13) {
            Button(action: onPlay) {
                ZStack {
                    artwork
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(8)
                        .background(.black.opacity(0.5))
                        .clipShape(Circle())
                }
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
            .buttonStyle(.plain)

            Button(action: onPlay) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(track.title)
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(track.subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onFavorite) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundColor(isFavorite ? .pink : .secondary)
                    .frame(width: 38, height: 48)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var artwork: some View {
        if let url = track.thumbnailURL {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            Color.white.opacity(0.08)
            Image(systemName: "music.note")
                .foregroundColor(.secondary)
        }
    }
}
[[[/entry]]]

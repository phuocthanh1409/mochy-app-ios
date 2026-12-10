import SwiftUI

private enum LibrarySection: String, CaseIterable, Identifiable {
    case downloads = "Đã tải"
    case favorites = "Yêu thích"
    case recent = "Nghe gần đây"

    var id: String { rawValue }
}

struct LibraryView: View {
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var offline = OfflineDownloads.shared
    @State private var selection: LibrarySection = .downloads
    @State private var showClearDownloadsConfirmation = false

    private var tracks: [Track] {
        switch selection {
        case .downloads: return offline.tracks
        case .favorites: return library.favorites
        case .recent: return library.history
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    sectionPicker

                    if let error = offline.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }

                    if tracks.isEmpty {
                        emptyState
                    } else {
                        HStack {
                            Text(sectionHeading)
                                .font(.caption.weight(.bold))
                                .tracking(1.4)
                                .foregroundColor(.secondary)

                            Spacer()

                            if selection == .downloads {
                                Button("Xóa hết") {
                                    showClearDownloadsConfirmation = true
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.purple)
                            } else if selection == .recent {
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
                                    isDownloaded: offline.isDownloaded(track),
                                    isDownloading: offline.downloadingIDs.contains(track.id),
                                    onPlay: { play(track) },
                                    onFavorite: { library.toggleFavorite(track) },
                                    onDownload: { toggleDownload(track) }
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
        .confirmationDialog(
            "Xóa toàn bộ bài đã tải?",
            isPresented: $showClearDownloadsConfirmation,
            titleVisibility: .visible
        ) {
            Button("Xóa bài đã tải", role: .destructive) {
                offline.removeAll()
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Các bài đã tải sẽ bị xóa khỏi thiết bị.")
        }
    }

    private var sectionHeading: String {
        switch selection {
        case .downloads: return "NHẠC ĐÃ TẢI VỀ"
        case .favorites: return "BÀI HÁT ĐÃ LƯU"
        case .recent: return "PHÁT GẦN ĐÂY"
        }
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

            Text("Bài tải về vẫn phát được khi không có mạng.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sectionPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibrarySection.allCases) { section in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selection = section
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: icon(for: section))
                            Text(section.rawValue)
                            Text("\(count(for: section))")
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
            }
        }
    }

    private func count(for section: LibrarySection) -> Int {
        switch section {
        case .downloads: return offline.tracks.count
        case .favorites: return library.favorites.count
        case .recent: return library.history.count
        }
    }

    private func icon(for section: LibrarySection) -> String {
        switch section {
        case .downloads: return "arrow.down.circle.fill"
        case .favorites: return "heart.fill"
        case .recent: return "clock.fill"
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: icon(for: selection))
                .font(.system(size: 42, weight: .light))
                .foregroundColor(.purple.opacity(0.8))

            Text(emptyTitle)
                .font(.headline)
                .foregroundColor(.white)

            Text(emptyMessage)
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

    private var emptyTitle: String {
        switch selection {
        case .downloads: return "Chưa có nhạc tải về"
        case .favorites: return "Chưa có bài yêu thích"
        case .recent: return "Chưa có lịch sử nghe"
        }
    }

    private var emptyMessage: String {
        switch selection {
        case .downloads: return "Chạm nút tải xuống ở Home hoặc Search để nghe nhạc offline."
        case .favorites: return "Chạm biểu tượng trái tim ở một bài hát để lưu vào đây."
        case .recent: return "Những bài bạn nghe sẽ xuất hiện ở đây."
        }
    }

    private func toggleDownload(_ track: Track) {
        if offline.isDownloaded(track) {
            offline.remove(track)
        } else {
            offline.download(track)
        }
    }

    private func play(_ track: Track) {
        PlayerService.shared.play(queue: tracks, startingAt: track)
    }
}

private struct LibraryTrackRow: View {
    let track: Track
    let isFavorite: Bool
    let isDownloaded: Bool
    let isDownloading: Bool
    let onPlay: () -> Void
    let onFavorite: () -> Void
    let onDownload: () -> Void

    var body: some View {
        HStack(spacing: 11) {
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

            if !isDownloaded {
                Button(action: onDownload) {
                    Group {
                        if isDownloading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "arrow.down")
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(width: 32, height: 42)
                }
                .buttonStyle(.plain)
            }

            Button(action: onFavorite) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundColor(isFavorite ? .pink : .secondary)
                    .frame(width: 34, height: 42)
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

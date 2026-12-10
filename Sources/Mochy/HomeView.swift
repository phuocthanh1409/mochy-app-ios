import SwiftUI

enum HomeFilter: String, CaseIterable, Identifiable {
    case all
    case vietnam
    case global
    case new

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "Tất cả"
        case .vietnam: return "Việt Nam"
        case .global: return "Quốc tế"
        case .new: return "Mới"
        }
    }

    func matches(_ shelf: Shelf) -> Bool {
        switch self {
        case .all: return true
        case .vietnam: return shelf.tag == "vn"
        case .global: return shelf.tag == "global"
        case .new: return shelf.tag == "new"
        }
    }
}

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var shelves: [Shelf] = []
    @Published var filter: HomeFilter = .all
    @Published var isLoading = false
    @Published var errorMessage: String?

    var visibleShelves: [Shelf] {
        shelves.filter { filter.matches($0) }
    }

    func load(force: Bool = false) async {
        guard !isLoading else { return }

        if !force, let cached = HomeCache.loadToday() {
            shelves = cached
            return
        }

        isLoading = true
        errorMessage = nil
        let result = await HomeFeedService.fetchAll()
        isLoading = false

        if result.isEmpty {
            errorMessage = "Không tải được gợi ý. Kiểm tra kết nối rồi thử lại."
        } else {
            shelves = result
            HomeCache.save(result)
        }
    }

    func play(shelf: Shelf, at index: Int) async {
        guard shelf.tracks.indices.contains(index) else { return }
        let selected = shelf.tracks[index]
        guard let first = await TrackResolver.resolve(selected) else { return }

        PlayerService.shared.play(queue: [first], startingAt: first)

        for suggestion in shelf.tracks.dropFirst(index + 1).prefix(10) {
            guard PlayerService.shared.current?.id == first.id else { return }
            if let resolved = await TrackResolver.resolve(suggestion) {
                PlayerService.shared.append([resolved])
            }
        }
    }
}

struct HomeView: View {
    @StateObject private var vm = HomeViewModel()

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 5 || hour >= 18 { return "Chào buổi tối" }
        if hour < 12 { return "Chào buổi sáng" }
        return "Chào buổi chiều"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    filterBar

                    if vm.isLoading && vm.shelves.isEmpty {
                        ProgressView("Đang tìm nhạc…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else if let error = vm.errorMessage, vm.shelves.isEmpty {
                        ContentUnavailableViewCompat(
                            title: error,
                            message: "Kéo xuống để thử tải lại.",
                            systemImage: "wifi.exclamationmark"
                        )
                        .padding(.top, 40)
                    }

                    ForEach(vm.visibleShelves) { shelf in
                        ShelfRow(shelf: shelf) { index in
                            Task { await vm.play(shelf: shelf, at: index) }
                        }
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 22)
            }
            .refreshable {
                await vm.load(force: true)
            }

            MiniPlayerView()
        }
        .background(Color.black.ignoresSafeArea())
        .task {
            await vm.load()
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("MOCHY")
                    .font(.caption.weight(.heavy))
                    .tracking(3)
                    .foregroundColor(.purple)

                Text(greeting)
                    .font(.largeTitle.bold())
                    .foregroundColor(.white)
            }

            Spacer()

            Image(systemName: "waveform")
                .font(.title2.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 48, height: 48)
                .background(Color.purple.opacity(0.25))
                .clipShape(Circle())
        }
        .padding(.horizontal, 20)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(HomeFilter.allCases) { filter in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            vm.filter = filter
                        }
                    } label: {
                        Text(filter.title)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 17)
                            .padding(.vertical, 10)
                            .foregroundColor(vm.filter == filter ? .white : .secondary)
                            .background(vm.filter == filter ? Color.purple : Color.white.opacity(0.08))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

private struct ShelfRow: View {
    let shelf: Shelf
    let onTap: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(shelf.title)
                .font(.title3.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(shelf.tracks.enumerated()), id: \.element.id) { index, track in
                        SongCard(track: track, onPlay: {
                            onTap(index)
                        })
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}

private struct SongCard: View {
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var offline = OfflineDownloads.shared

    let track: Track
    let onPlay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .top) {
                Button(action: onPlay) {
                    artwork
                        .frame(width: 148, height: 148)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)

                HStack {
                    downloadButton
                    Spacer()
                    favoriteButton
                }
                .padding(8)
            }

            Button(action: onPlay) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(track.title)
                        .font(.subheadline.weight(.semibold))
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
        }
        .frame(width: 148, alignment: .leading)
    }

    private var downloadButton: some View {
        Button {
            if offline.isDownloaded(track) {
                offline.remove(track)
            } else {
                offline.download(track)
            }
        } label: {
            Group {
                if offline.downloadingIDs.contains(track.id) {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: offline.isDownloaded(track) ? "checkmark" : "arrow.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                }
            }
            .frame(width: 34, height: 34)
            .background(.black.opacity(0.58))
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(offline.isDownloaded(track) ? "Xóa bản tải xuống" : "Tải xuống")
    }

    private var favoriteButton: some View {
        Button {
            library.toggleFavorite(track)
        } label: {
            Image(systemName: library.isFavorite(track) ? "heart.fill" : "heart")
                .font(.subheadline.weight(.bold))
                .foregroundColor(library.isFavorite(track) ? .pink : .white)
                .frame(width: 34, height: 34)
                .background(.black.opacity(0.58))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(library.isFavorite(track) ? "Bỏ yêu thích" : "Thêm vào yêu thích")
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
            LinearGradient(
                colors: [Color.purple.opacity(0.8), Color.blue.opacity(0.5), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .font(.largeTitle)
                .foregroundColor(.white.opacity(0.8))
        }
    }
}

private struct ContentUnavailableViewCompat: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundColor(.secondary)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 30)
    }
}

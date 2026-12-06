import SwiftUI

enum HomeFilter: CaseIterable {
    case all, vietnam, global, new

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
    @Published var statusMessage: String?

    var visibleShelves: [Shelf] {
        shelves.filter { filter.matches($0) }
    }

    func load(force: Bool = false) async {
        if isLoading { return }
        if !force, let cached = HomeCache.loadToday() {
            shelves = cached
            return
        }
        isLoading = true
        errorMessage = nil
        let result = await HomeFeedService.fetchAll()
        isLoading = false
        if result.isEmpty {
            errorMessage = "Không tải được gợi ý. Kéo xuống để thử lại."
        } else {
            shelves = result
            HomeCache.save(result)
        }
    }

    /// Plays the tapped song right away, then finds the next ones in the background and adds them to the queue.
    func play(shelf: Shelf, at index: Int) async {
        guard index >= 0 && index < shelf.tracks.count else { return }
        statusMessage = "Đang tìm bản phát…"
        guard let first = await TrackResolver.resolve(shelf.tracks[index]) else {
            statusMessage = "Không tìm thấy bản phát cho bài này."
            return
        }
        statusMessage = nil
        PlayerService.shared.play(queue: [first], startingAt: first)

        for next in shelf.tracks.dropFirst(index + 1).prefix(10) {
            // The user started something else: stop adding songs
            guard PlayerService.shared.queue.contains(first) else { return }
            if let resolved = await TrackResolver.resolve(next) {
                PlayerService.shared.append([resolved])
            }
        }
    }
}

struct HomeView: View {
    @StateObject private var vm = HomeViewModel()

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 5 { return "Chào buổi tối" }
        if hour < 12 { return "Chào buổi sáng" }
        if hour < 18 { return "Chào buổi chiều" }
        return "Chào buổi tối"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(greeting)
                        .font(.largeTitle.bold())
                        .padding(.horizontal)

                    chips

                    if let status = vm.statusMessage {
                        Text(status)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                    }

                    if vm.isLoading && vm.shelves.isEmpty {
                        ProgressView("Đang tìm nhạc…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else if let error = vm.errorMessage, vm.shelves.isEmpty {
                        Text(error)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }

                    ForEach(vm.visibleShelves) { shelf in
                        ShelfRow(shelf: shelf) { index in
                            Task { await vm.play(shelf: shelf, at: index) }
                        }
                    }
                }
                .padding(.vertical)
            }
            .refreshable {
                await vm.load(force: true)
            }

            MiniPlayerView()
        }
        .task {
            await vm.load()
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HomeFilter.allCases, id: \.self) { filter in
                    Button {
                        vm.filter = filter
                    } label: {
                        Text(filter.title)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(vm.filter == filter ? Color.accentColor : Color(.secondarySystemBackground))
                            .foregroundColor(vm.filter == filter ? .white : .primary)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.horizontal)
        }
    }
}

struct ShelfRow: View {
    let shelf: Shelf
    let onTap: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(shelf.title)
                .font(.title3.bold())
                .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(shelf.tracks.enumerated()), id: \.element.id) { index, track in
                        SongCard(track: track)
                            .onTapGesture { onTap(index) }
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct SongCard: View {
    let track: Track

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: track.thumbnailURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.3)
            }
            .frame(width: 140, height: 140)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text(track.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(track.subtitle)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(width: 140, alignment: .leading)
    }
}

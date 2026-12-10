import SwiftUI

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var query = ""
    @Published var results: [Track] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isLoading else { return }

        isLoading = true
        errorMessage = nil
        results = []

        do {
            results = try await InnerTubeClient.shared.searchSongs(query: trimmed)
            if results.isEmpty {
                errorMessage = "Không tìm thấy bài hát."
            }
        } catch {
            errorMessage = "Tìm kiếm thất bại: \(error.localizedDescription)"
        }

        isLoading = false
    }

    func play(_ track: Track) {
        PlayerService.shared.play(queue: results, startingAt: track)
    }
}

struct SearchView: View {
    @StateObject private var vm = SearchViewModel()
    @ObservedObject private var offline = OfflineDownloads.shared

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Tìm kiếm")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)
                        .padding(.top, 12)

                    searchField

                    if let message = offline.errorMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundColor(.red)
                            .padding(.horizontal, 4)
                    }

                    if vm.isLoading {
                        ProgressView("Đang tìm bài hát…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 24)
                    } else if let message = vm.errorMessage {
                        VStack(spacing: 9) {
                            Image(systemName: "music.magnifyingglass")
                                .font(.largeTitle)
                                .foregroundColor(.secondary)
                            Text(message)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 36)
                    } else if !vm.results.isEmpty {
                        Text("KẾT QUẢ")
                            .font(.caption.weight(.bold))
                            .tracking(1.5)
                            .foregroundColor(.secondary)
                            .padding(.top, 4)

                        LazyVStack(spacing: 0) {
                            ForEach(vm.results) { track in
                                SearchTrackRow(track: track) {
                                    vm.play(track)
                                }
                                Divider()
                                    .overlay(Color.white.opacity(0.07))
                                    .padding(.leading, 76)
                            }
                        }
                    } else {
                        searchHint
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 22)
            }

            MiniPlayerView()
        }
        .background(Color.black.ignoresSafeArea())
    }

    private var searchField: some View {
        HStack(spacing: 11) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .foregroundColor(.purple)

            TextField("Bài hát, nghệ sĩ", text: $vm.query)
                .font(.body)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit {
                    Task { await vm.search() }
                }

            if !vm.query.isEmpty {
                Button {
                    vm.query = ""
                    vm.results = []
                    vm.errorMessage = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }

            Button {
                Task { await vm.search() }
            } label: {
                Text("Tìm")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(Color.purple)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(vm.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(vm.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var searchHint: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.system(size: 38, weight: .medium))
                .foregroundColor(.purple.opacity(0.8))
            Text("Tìm bài hát bạn muốn nghe")
                .font(.headline)
                .foregroundColor(.white)
            Text("Nhập tên bài hát hoặc nghệ sĩ vào ô tìm kiếm.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 56)
    }
}

private struct SearchTrackRow: View {
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var offline = OfflineDownloads.shared

    let track: Track
    let onPlay: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Button(action: onPlay) {
                artwork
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

            Button {
                if offline.isDownloaded(track) {
                    offline.remove(track)
                } else {
                    offline.download(track)
                }
            } label: {
                Group {
                    if offline.downloadingIDs.contains(track.id) {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: offline.isDownloaded(track) ? "checkmark" : "arrow.down")
                            .font(.body.weight(.semibold))
                            .foregroundColor(offline.isDownloaded(track) ? .green : .secondary)
                    }
                }
                .frame(width: 34, height: 42)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(offline.isDownloaded(track) ? "Xóa bản tải xuống" : "Tải xuống")

            Button {
                library.toggleFavorite(track)
            } label: {
                Image(systemName: library.isFavorite(track) ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundColor(library.isFavorite(track) ? .pink : .secondary)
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

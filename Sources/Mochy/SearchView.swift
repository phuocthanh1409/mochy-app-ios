import SwiftUI

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var query = ""
    @Published var results: [Track] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        isLoading = true
        errorMessage = nil
        do {
            results = try await InnerTubeClient.shared.searchSongs(query: trimmed)
            if results.isEmpty {
                errorMessage = "No results"
            }
        } catch {
            results = []
            errorMessage = "Search failed: \(error.localizedDescription)"
        }
        isLoading = false
    }
}

struct SearchView: View {
    @StateObject private var vm = SearchViewModel()

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Songs, artists...", text: $vm.query)
                        .submitLabel(.search)
                        .onSubmit {
                            Task { await vm.search() }
                        }
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                .padding(10)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal)
                .padding(.vertical, 8)

                if vm.isLoading {
                    ProgressView().padding()
                }
                if let message = vm.errorMessage {
                    Text(message)
                        .foregroundColor(.secondary)
                        .padding()
                }

                List(vm.results) { track in
                    TrackRow(track: track)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            PlayerService.shared.play(queue: vm.results, startingAt: track)
                        }
                }
                .listStyle(.plain)

                MiniPlayerView()
            }
            .navigationTitle("Search")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct TrackRow: View {
    let track: Track

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: track.thumbnailURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.3)
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .lineLimit(1)
                Text(track.subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

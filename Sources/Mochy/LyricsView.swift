import SwiftUI

@MainActor
final class LyricsViewModel: ObservableObject {
    @Published var result: LyricsResult?
    @Published var isLoading = false
    @Published var notFound = false

    private var cache: [String: LyricsResult] = [:]

    func load(for track: Track?, duration: Double) async {
        result = nil
        notFound = false
        guard let track = track else { return }

        if let cached = cache[track.id] {
            result = cached
            return
        }
        isLoading = true
        let fetched = await LyricsService.fetch(for: track, duration: duration)
        isLoading = false
        guard !Task.isCancelled else { return }   // another song started meanwhile

        if let fetched = fetched {
            cache[track.id] = fetched
            result = fetched
        } else {
            notFound = true
        }
    }
}

struct LyricsView: View {
    @ObservedObject private var player = PlayerService.shared
    @StateObject private var vm = LyricsViewModel()

    private var activeIndex: Int? {
        guard let lines = vm.result?.synced, !lines.isEmpty else { return nil }
        let time = player.currentTime + 0.3
        return lines.lastIndex(where: { $0.time <= time })
    }

    var body: some View {
        Group {
            if vm.isLoading {
                ProgressView("Đang tìm lời…")
            } else if let result = vm.result {
                content(result)
            } else if vm.notFound {
                Text("Không tìm thấy lời cho bài này.")
                    .foregroundColor(.secondary)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: player.current?.id) {
            await vm.load(for: player.current, duration: player.duration)
        }
    }

    @ViewBuilder
    private func content(_ result: LyricsResult) -> some View {
        if !result.synced.isEmpty {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(result.synced) { line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(.title2.weight(.bold))
                                .foregroundColor(line.id == activeIndex ? .primary : .secondary)
                                .opacity(line.id == activeIndex ? 1 : 0.55)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                                .onTapGesture {
                                    player.seek(to: line.time)
                                }
                        }
                    }
                    .padding(20)
                }
                .onChange(of: activeIndex) { index in
                    guard let index = index else { return }
                    withAnimation(.easeInOut(duration: 0.4)) {
                        proxy.scrollTo(index, anchor: .center)
                    }
                }
            }
        } else if let plain = result.plain {
            ScrollView {
                Text(plain)
                    .font(.body)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct LyricsSheet: View {
    @Environment(\.presentationMode) private var presentationMode
    @ObservedObject private var player = PlayerService.shared

    var body: some View {
        NavigationView {
            LyricsView()
                .navigationTitle(player.current?.title ?? "Lời bài hát")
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
    }
}

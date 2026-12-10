import Foundation
import Combine

@MainActor
final class OfflineDownloads: ObservableObject {
    static let shared = OfflineDownloads()

    @Published private(set) var tracks: [Track] = []
    @Published private(set) var downloadingIDs: Set<String> = []
    @Published var errorMessage: String?

    private struct Store: Codable {
        var tracks: [Track]
    }

    private var audioDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OfflineAudio", isDirectory: true)
    }

    private var indexURL: URL {
        audioDirectory.appendingPathComponent("offline-library.json")
    }

    private init() {
        try? FileManager.default.createDirectory(
            at: audioDirectory,
            withIntermediateDirectories: true
        )
        load()
    }

    func fileURL(for videoID: String) -> URL? {
        let url = audioDirectory.appendingPathComponent("\(safeName(videoID)).m4a")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func isDownloaded(_ track: Track) -> Bool {
        fileURL(for: track.id) != nil
    }

    func download(_ track: Track) {
        guard !track.id.hasPrefix("sp:") else {
            errorMessage = "Bài gợi ý chưa được chuyển thành bài có thể tải."
            return
        }
        guard !isDownloaded(track), !downloadingIDs.contains(track.id) else { return }

        downloadingIDs.insert(track.id)
        errorMessage = nil

        Task {
            do {
                let stream = try await InnerTubeClient.shared.audioStream(videoId: track.id)
                let temporaryURL = try await AudioDownloader.download(stream: stream, videoId: track.id)
                try FileManager.default.createDirectory(
                    at: audioDirectory,
                    withIntermediateDirectories: true
                )

                let destination = audioDirectory
                    .appendingPathComponent("\(safeName(track.id)).m4a")

                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }

                try FileManager.default.copyItem(at: temporaryURL, to: destination)

                if !tracks.contains(where: { $0.id == track.id }) {
                    tracks.insert(track, at: 0)
                }
                save()
            } catch {
                errorMessage = error.localizedDescription
            }
            downloadingIDs.remove(track.id)
        }
    }

    func remove(_ track: Track) {
        if let url = fileURL(for: track.id) {
            try? FileManager.default.removeItem(at: url)
        }
        tracks.removeAll { $0.id == track.id }
        save()
    }

    func removeAll() {
        for track in tracks {
            if let url = fileURL(for: track.id) {
                try? FileManager.default.removeItem(at: url)
            }
        }
        tracks.removeAll()
        save()
    }

    func recordPlayed(_ track: Track) {}

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let stored = try? JSONDecoder().decode(Store.self, from: data) else {
            return
        }
        tracks = stored.tracks.filter { fileURL(for: $0.id) != nil }
    }

    private func save() {
        let stored = Store(tracks: tracks)
        guard let data = try? JSONEncoder().encode(stored) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func safeName(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return String(value.unicodeScalars.map {
            allowed.contains($0) ? Character($0) : "_"
        })
    }
}

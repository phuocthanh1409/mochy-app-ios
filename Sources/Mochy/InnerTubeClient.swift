import Foundation

struct Track: Identifiable, Hashable, Codable {
    let id: String          // YouTube videoId ("sp:..." for a Spotify suggestion not matched yet)
    let title: String
    let subtitle: String    // e.g. "Song • Artist • Album • 3:45"
    let thumbnailURL: URL?
    var duration: Double = 0   // seconds, 0 if unknown
}

enum InnerTubeError: Error {
    case badResponse
}

final class InnerTubeClient {
    static let shared = InnerTubeClient()

    private let endpoint = URL(string: "https://music.youtube.com/youtubei/v1/search?prettyPrint=false")!
    // Filter: songs only
    private let songsFilter = "EgWKAQIIAWoMEA4QChADEAQQCRAF"

    func searchSongs(query: String) async throws -> [Track] {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )

        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": "1.20241127.01.00",
                    "hl": "en",
                    "gl": "US"
                ]
            ],
            "query": query,
            "params": songsFilter
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw InnerTubeError.badResponse
        }

        let json = try JSONSerialization.jsonObject(with: data)
        var tracks: [Track] = []
        collect(json, into: &tracks)

        // Remove duplicates, keep order
        var seen = Set<String>()
        return tracks.filter { seen.insert($0.id).inserted }
    }

    // Walk the JSON tree and pick up every song row
    private func collect(_ node: Any, into tracks: inout [Track]) {
        if let dict = node as? [String: Any] {
            if let item = dict["musicResponsiveListItemRenderer"] as? [String: Any],
               let track = parse(item) {
                tracks.append(track)
                return
            }
            for value in dict.values {
                collect(value, into: &tracks)
            }
        } else if let array = node as? [Any] {
            for value in array {
                collect(value, into: &tracks)
            }
        }
    }

    private func parse(_ item: [String: Any]) -> Track? {
        guard let playlistData = item["playlistItemData"] as? [String: Any],
              let videoId = playlistData["videoId"] as? String else {
            return nil
        }

        let columns = item["flexColumns"] as? [[String: Any]] ?? []

        func texts(at index: Int) -> [String] {
            guard index < columns.count,
                  let renderer = columns[index]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any],
                  let text = renderer["text"] as? [String: Any],
                  let parts = text["runs"] as? [[String: Any]] else {
                return []
            }
            return parts.compactMap { $0["text"] as? String }
        }

        let title = texts(at: 0).joined()
        guard !title.isEmpty else { return nil }
        let subtitle = texts(at: 1).joined()

        var thumbnail: URL?
        if let thumbContainer = item["thumbnail"] as? [String: Any],
           let renderer = thumbContainer["musicThumbnailRenderer"] as? [String: Any],
           let inner = renderer["thumbnail"] as? [String: Any],
           let list = inner["thumbnails"] as? [[String: Any]],
           let urlString = list.last?["url"] as? String {
            thumbnail = URL(string: urlString)
        }

        return Track(id: videoId, title: title, subtitle: subtitle, thumbnailURL: thumbnail)
    }
}

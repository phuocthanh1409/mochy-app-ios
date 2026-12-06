import Foundation

/// One horizontal row on the Home screen.
struct Shelf: Identifiable, Codable {
    let title: String
    let tag: String        // "vn" / "global" / "new": used by the filter chips
    var tracks: [Track]

    var id: String { tag + "-" + title }
}

/// Suggestions for the Home screen: public editorial playlists from Spotify's embed pages (no login needed).
/// Those songs only carry Spotify info (id "sp:..."); when tapped, TrackResolver finds a playable match.
/// Idea adapted from Mochy iOS by HGPhutJB (GPL-3.0), see NOTICE.
enum HomeFeedService {
    private struct ListInfo {
        let id: String
        let title: String
        let tag: String
    }

    private struct RawTrack {
        let id: String
        let title: String
        let artist: String
        let seconds: Double
    }

    private static let lists: [ListInfo] = [
        ListInfo(id: "37i9dQZEVXbLdGSmz6xilI", title: "Top 50 Việt Nam", tag: "vn"),
        ListInfo(id: "37i9dQZF1DX4JAvHpjipBk", title: "Nhạc mới mỗi thứ Sáu", tag: "new"),
        ListInfo(id: "37i9dQZEVXbMDoHDwVN2tF", title: "Top 50 Toàn cầu", tag: "global"),
        ListInfo(id: "37i9dQZEVXbLiRSasKsNU9", title: "Đang viral toàn cầu", tag: "global"),
        ListInfo(id: "37i9dQZF1DXcBWIGoYBM5M", title: "Hot hôm nay", tag: "global")
    ]

    private static let browserUA =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1"

    // MARK: - Fetching

    static func fetchAll() async -> [Shelf] {
        await withTaskGroup(of: (Int, Shelf?).self) { group in
            for (index, list) in lists.enumerated() {
                group.addTask {
                    return (index, await fetchShelf(list))
                }
            }
            var found: [Int: Shelf] = [:]
            for await (index, shelf) in group {
                if let shelf = shelf { found[index] = shelf }
            }
            return lists.indices.compactMap { found[$0] }
        }
    }

    private static func fetchShelf(_ list: ListInfo) async -> Shelf? {
        guard let raws = await embedTracks(list.id), raws.count >= 3 else { return nil }
        let top = Array(raws.prefix(12))

        let tracks: [Track] = await withTaskGroup(of: (Int, Track).self) { group in
            for (index, raw) in top.enumerated() {
                group.addTask {
                    return (index, await makeTrack(raw))
                }
            }
            var out: [(Int, Track)] = []
            for await item in group { out.append(item) }
            return out.sorted { $0.0 < $1.0 }.map { $0.1 }
        }
        return Shelf(title: list.title, tag: list.tag, tracks: tracks)
    }

    private static func makeTrack(_ raw: RawTrack) async -> Track {
        let cover = await coverURL(forSpotifyId: raw.id)
        return Track(id: "sp:" + raw.id, title: raw.title, subtitle: raw.artist,
                     thumbnailURL: cover, duration: raw.seconds)
    }

    /// Public oEmbed gives the cover of a track without any login.
    private static func coverURL(forSpotifyId id: String) async -> URL? {
        guard let url = URL(string: "https://open.spotify.com/oembed?url=https://open.spotify.com/track/\(id)"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = json["thumbnail_url"] as? String else { return nil }
        return URL(string: text)
    }

    private static func embedTracks(_ playlistId: String) async -> [RawTrack]? {
        guard let url = URL(string: "https://open.spotify.com/embed/playlist/\(playlistId)") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(browserUA, forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let html = String(data: data, encoding: .utf8),
              let json = nextData(in: html),
              let list = dig(json, ["props", "pageProps", "state", "data", "entity", "trackList"]) as? [[String: Any]] else {
            return nil
        }

        var out: [RawTrack] = []
        for item in list {
            guard let title = item["title"] as? String,
                  let uri = item["uri"] as? String,
                  let id = uri.components(separatedBy: ":").last, !id.isEmpty else { continue }
            let artist = ((item["subtitle"] as? String) ?? "").replacingOccurrences(of: "\u{00a0}", with: " ")
            let millis = (item["duration"] as? Double) ?? Double((item["duration"] as? Int) ?? 0)
            out.append(RawTrack(id: id, title: title, artist: artist, seconds: millis / 1000))
        }
        return out
    }

    /// The page stores its data as JSON inside <script id="__NEXT_DATA__">.
    private static func nextData(in html: String) -> [String: Any]? {
        guard let marker = html.range(of: "__NEXT_DATA__"),
              let open = html.range(of: ">", range: marker.upperBound..<html.endIndex),
              let close = html.range(of: "</script>", range: open.upperBound..<html.endIndex) else { return nil }
        let body = html[open.upperBound..<close.lowerBound]
        return (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
    }

    private static func dig(_ root: Any?, _ path: [String]) -> Any? {
        var current = root
        for key in path {
            current = (current as? [String: Any])?[key]
        }
        return current
    }
}

// MARK: - Daily cache

private struct CachedHome: Codable {
    let day: String
    let shelves: [Shelf]
}

enum HomeCache {
    private static var fileURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("home-feed.json")
    }

    private static func today() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: Date())
    }

    static func loadToday() -> [Shelf]? {
        guard let data = try? Data(contentsOf: fileURL),
              let cached = try? JSONDecoder().decode(CachedHome.self, from: data),
              cached.day == today(), !cached.shelves.isEmpty else { return nil }
        return cached.shelves
    }

    static func save(_ shelves: [Shelf]) {
        let cached = CachedHome(day: today(), shelves: shelves)
        if let data = try? JSONEncoder().encode(cached) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

// MARK: - Spotify suggestion -> playable YouTube Music song

private actor ResolveCache {
    static let shared = ResolveCache()
    private var store: [String: Track] = [:]

    func get(_ key: String) -> Track? { store[key] }
    func set(_ key: String, _ track: Track) { store[key] = track }
}

enum TrackResolver {
    /// Returns a playable track. Spotify info (title, artist, cover) is kept; only the id becomes a YouTube video id.
    static func resolve(_ track: Track) async -> Track? {
        guard track.id.hasPrefix("sp:") else { return track }
        if let hit = await ResolveCache.shared.get(track.id) { return hit }

        let query = track.title + " " + track.subtitle
        guard let results = try? await InnerTubeClient.shared.searchSongs(query: query),
              let match = best(for: track, in: results) else { return nil }

        let resolved = Track(id: match.id, title: track.title, subtitle: track.subtitle,
                             thumbnailURL: track.thumbnailURL ?? match.thumbnailURL,
                             duration: track.duration)
        await ResolveCache.shared.set(track.id, resolved)
        return resolved
    }

    private static func fold(_ text: String) -> String {
        let plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        return String(plain.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    /// "Ngọt • Thấy Chưa • 3:55" -> 235
    private static func seconds(fromSubtitle subtitle: String) -> Double? {
        guard let last = subtitle.components(separatedBy: CharacterSet(charactersIn: "•·")).last else { return nil }
        let parts = last.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Double($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : nil
    }

    private static func best(for target: Track, in results: [Track]) -> Track? {
        let wanted = fold(target.title)
        let sameTitle = results.filter {
            let title = fold($0.title)
            return !wanted.isEmpty && (title.contains(wanted) || wanted.contains(title))
        }
        let pool = sameTitle.isEmpty ? results : sameTitle
        guard target.duration > 0 else { return pool.first }

        let timed: [(Track, Double)] = pool.compactMap { candidate in
            guard let length = seconds(fromSubtitle: candidate.subtitle) else { return nil }
            return (candidate, abs(length - target.duration))
        }
        if let nearest = timed.min(by: { $0.1 < $1.1 }), nearest.1 <= 8 {
            return nearest.0
        }
        return pool.first
    }
}

import Foundation

struct LyricLine: Identifiable {
    let id: Int
    let time: Double      // seconds
    let text: String
}

struct LyricsResult {
    let synced: [LyricLine]
    let plain: String?
}

/// Lyrics from LRCLIB (https://lrclib.net), a free community lyrics database.
/// Lookup approach adapted from Mochy iOS by HGPhutJB (GPL-3.0), see NOTICE.
enum LyricsService {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = [
            "User-Agent": "MochyIOSLearning (+https://github.com/phuocthanh1409/mochy-app-ios)",
            "Accept": "application/json"
        ]
        return URLSession(configuration: config)
    }()

    static func fetch(for track: Track, duration: Double) async -> LyricsResult? {
        let title = cleanTitle(track.title)
        let artist = cleanArtist(artistName(from: track.subtitle))
        let wanted = duration > 0 ? duration : track.duration

        var candidates: [[String: Any]] = []

        // 1) exact lookup
        var exact = [URLQueryItem(name: "track_name", value: title),
                     URLQueryItem(name: "artist_name", value: artist)]
        if wanted > 0 {
            exact.append(URLQueryItem(name: "duration", value: String(Int(wanted.rounded()))))
        }
        if let object = await json(path: "/api/get", query: exact) as? [String: Any] {
            candidates = [object]
        }
        // 2) search by name and artist
        if candidates.isEmpty {
            let query = [URLQueryItem(name: "track_name", value: title),
                         URLQueryItem(name: "artist_name", value: artist)]
            if let list = await json(path: "/api/search", query: query) as? [[String: Any]] {
                candidates = list
            }
        }
        // 3) free text search
        if candidates.isEmpty {
            let query = [URLQueryItem(name: "q", value: title + " " + artist)]
            if let list = await json(path: "/api/search", query: query) as? [[String: Any]] {
                candidates = list
            }
        }

        // Prefer synced lyrics and the closest length
        let synced = candidates.filter { (($0["syncedLyrics"] as? String) ?? "").isEmpty == false }
        let pool = synced.isEmpty ? candidates : synced
        func length(_ item: [String: Any]) -> Double { (item["duration"] as? Double) ?? 0 }

        let pick: [String: Any]?
        if wanted > 0 {
            pick = pool.min { abs(length($0) - wanted) < abs(length($1) - wanted) }
        } else {
            pick = pool.first
        }
        guard let item = pick else { return nil }
        if wanted > 0, length(item) > 0, abs(length(item) - wanted) > 15 { return nil }

        let lines = parseLRC((item["syncedLyrics"] as? String) ?? "")
        let plain = item["plainLyrics"] as? String
        if lines.isEmpty && (plain ?? "").isEmpty { return nil }
        return LyricsResult(synced: lines, plain: plain)
    }

    private static func json(path: String, query: [URLQueryItem]) async -> Any? {
        var components = URLComponents(string: "https://lrclib.net" + path)
        components?.queryItems = query
        guard let url = components?.url,
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    // MARK: - Parsing and cleaning

    /// "[01:23.45] some words" -> LyricLine(time: 83.45, text: "some words")
    static func parseLRC(_ text: String) -> [LyricLine] {
        guard let stamp = try? NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]") else { return [] }

        var raw: [(Double, String)] = []
        for line in text.components(separatedBy: .newlines) {
            let ns = line as NSString
            let matches = stamp.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let body = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)

            for match in matches {
                let minutes = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: match.range(at: 2))) ?? 0
                var fraction = 0.0
                if match.range(at: 3).location != NSNotFound {
                    let digits = ns.substring(with: match.range(at: 3))
                    fraction = (Double(digits) ?? 0) / pow(10, Double(digits.count))
                }
                raw.append((minutes * 60 + seconds + fraction, body))
            }
        }
        return raw.sorted { $0.0 < $1.0 }
            .enumerated()
            .map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }

    /// "Ngọt • Thấy Chưa • 3:55" -> "Ngọt"
    static func artistName(from subtitle: String) -> String {
        let first = subtitle.components(separatedBy: CharacterSet(charactersIn: "•·")).first ?? subtitle
        return first.trimmingCharacters(in: .whitespaces)
    }

    static func cleanTitle(_ title: String) -> String {
        var result = title
        let patterns = [
            "\\s*[\\(\\[][^\\)\\]]*(official|video|audio|lyric|visualizer|hd|hq|4k|remaster|live|mv)[^\\)\\]]*[\\)\\]]",
            "\\s*\\|.*$",
            "\\s*[\\(\\[]?(feat|ft)\\.?[^\\)\\]]*[\\)\\]]?$"
        ]
        for pattern in patterns {
            result = result.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// Several artists: keep the first one.
    static func cleanArtist(_ artist: String) -> String {
        var result = artist
        for separator in [" & ", " and ", ", ", " x ", " feat. ", " ft. ", " with "] {
            if let range = result.range(of: separator, options: .caseInsensitive) {
                result = String(result[..<range.lowerBound])
                break
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }
}

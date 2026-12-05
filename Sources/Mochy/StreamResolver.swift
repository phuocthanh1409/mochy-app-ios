import Foundation

enum StreamError: LocalizedError {
    case notPlayable(String)
    case noAudioFormat

    var errorDescription: String? {
        switch self {
        case .notPlayable(let status): return "Video not playable (\(status))"
        case .noAudioFormat: return "No direct audio stream found"
        }
    }
}

extension InnerTubeClient {
    static let iosUserAgent = "com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)"

    /// Asks YouTube for the audio-only stream of a video, using the iOS client.
    func audioStreamURL(videoId: String) async throws -> URL {
        let endpoint = URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(InnerTubeClient.iosUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("5", forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue("19.45.4", forHTTPHeaderField: "X-YouTube-Client-Version")

        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "IOS",
                    "clientVersion": "19.45.4",
                    "deviceMake": "Apple",
                    "deviceModel": "iPhone16,2",
                    "osName": "iPhone",
                    "osVersion": "18.1.0.22B83",
                    "hl": "en",
                    "gl": "US"
                ]
            ],
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw InnerTubeError.badResponse
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        if let playability = json?["playabilityStatus"] as? [String: Any],
           let status = playability["status"] as? String,
           status != "OK" {
            throw StreamError.notPlayable(status)
        }

        guard let streaming = json?["streamingData"] as? [String: Any],
              let formats = streaming["adaptiveFormats"] as? [[String: Any]] else {
            throw StreamError.noAudioFormat
        }

        // Audio-only AAC/M4A streams that come with a direct URL
        let audioFormats = formats.filter { format in
            let mime = format["mimeType"] as? String ?? ""
            return mime.hasPrefix("audio/mp4") && format["url"] is String
        }

        guard let best = audioFormats.max(by: { a, b in
                  (a["bitrate"] as? Int ?? 0) < (b["bitrate"] as? Int ?? 0)
              }),
              let urlString = best["url"] as? String,
              let url = URL(string: urlString) else {
            throw StreamError.noAudioFormat
        }
        return url
    }
}

import Foundation

struct StreamInfo {
    let url: URL
    let userAgent: String
}

enum StreamError: LocalizedError {
    case http(client: String, code: Int, message: String)
    case notPlayable(client: String, status: String)
    case noAudioFormat(client: String)
    case allFailed([String])

    var errorDescription: String? {
        switch self {
        case .http(let client, let code, let message):
            return "\(client): HTTP \(code) \(message)"
        case .notPlayable(let client, let status):
            return "\(client): not playable (\(status))"
        case .noAudioFormat(let client):
            return "\(client): no direct audio stream"
        case .allFailed(let reasons):
            return reasons.joined(separator: " | ")
        }
    }
}

private struct PlayerClient {
    let name: String
    let clientNumber: String
    let version: String
    let userAgent: String
    let fields: [String: Any]

    var context: [String: Any] {
        var client: [String: Any] = [
            "clientName": name,
            "clientVersion": version,
            "hl": "en",
            "gl": "US"
        ]
        for (key, value) in fields { client[key] = value }
        return ["client": client]
    }
}

private let playerClients: [PlayerClient] = [
    PlayerClient(
        name: "ANDROID_VR",
        clientNumber: "28",
        version: "1.60.19",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        fields: [
            "deviceMake": "Oculus",
            "deviceModel": "Quest 3",
            "osName": "Android",
            "osVersion": "12L",
            "androidSdkVersion": 32
        ]
    ),
    PlayerClient(
        name: "IOS",
        clientNumber: "5",
        version: "19.45.4",
        userAgent: "com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)",
        fields: [
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,2",
            "osName": "iPhone",
            "osVersion": "18.1.0.22B83"
        ]
    )
]

extension InnerTubeClient {
    /// Tries several YouTube clients in turn and returns the first audio-only stream that works.
    func audioStream(videoId: String) async throws -> StreamInfo {
        var failures: [String] = []
        for client in playerClients {
            do {
                return try await fetchStream(videoId: videoId, client: client)
            } catch {
                failures.append(error.localizedDescription)
            }
        }
        throw StreamError.allFailed(failures)
    }

    private func fetchStream(videoId: String, client: PlayerClient) async throws -> StreamInfo {
        let endpoint = URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(client.clientNumber, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")

        let body: [String: Any] = [
            "context": client.context,
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]

        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let errorInfo = json?["error"] as? [String: Any]
            let message = errorInfo?["message"] as? String ?? ""
            throw StreamError.http(client: client.name, code: http.statusCode, message: message)
        }

        if let playability = json?["playabilityStatus"] as? [String: Any],
           let status = playability["status"] as? String,
           status != "OK" {
            let reason = playability["reason"] as? String ?? status
            throw StreamError.notPlayable(client: client.name, status: reason)
        }

        guard let streaming = json?["streamingData"] as? [String: Any],
              let formats = streaming["adaptiveFormats"] as? [[String: Any]] else {
            throw StreamError.noAudioFormat(client: client.name)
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
            throw StreamError.noAudioFormat(client: client.name)
        }
        return StreamInfo(url: url, userAgent: client.userAgent)
    }
}

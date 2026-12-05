import Foundation

struct StreamInfo {
    let url: URL
    let userAgent: String
}

enum StreamError: LocalizedError {
    case http(client: String, code: Int, message: String)
    case notPlayable(client: String, status: String)
    case noAudioFormat(client: String)
    case allFailed([String], hadVisitorData: Bool)

    var errorDescription: String? {
        switch self {
        case .http(let client, let code, let message):
            return "\(client): HTTP \(code) \(message)"
        case .notPlayable(let client, let status):
            return "\(client): not playable (\(status))"
        case .noAudioFormat(let client):
            return "\(client): no direct audio stream"
        case .allFailed(let reasons, let hadVisitorData):
            return reasons.joined(separator: " | ") + " [visitorData: \(hadVisitorData ? "yes" : "no")]"
        }
    }
}

// MARK: - Visitor id (anonymous token YouTube hands to signed-out visitors)

private actor VisitorStore {
    static let shared = VisitorStore()
    private var cached: String?

    func get() async -> String? {
        if let existing = cached { return existing }
        let fetched = await fetch()
        cached = fetched
        return fetched
    }

    func reset() {
        cached = nil
    }

    private func fetch() async -> String? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/visitor_id?prettyPrint=false") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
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
            ]
        ]
        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        request.httpBody = httpBody

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let responseContext = json?["responseContext"] as? [String: Any]
            return responseContext?["visitorData"] as? String
        } catch {
            return nil
        }
    }
}

// MARK: - Player clients

private struct PlayerClient {
    let name: String
    let clientNumber: String
    let version: String
    let userAgent: String
    let fields: [String: Any]

    func context(visitorData: String?) -> [String: Any] {
        var client: [String: Any] = [
            "clientName": name,
            "clientVersion": version,
            "hl": "en",
            "gl": "US"
        ]
        for (key, value) in fields { client[key] = value }
        if let visitorData = visitorData {
            client["visitorData"] = visitorData
        }
        return ["client": client]
    }
}

private let playerClients: [PlayerClient] = [
    PlayerClient(
        name: "IOS",
        clientNumber: "5",
        version: "20.10.4",
        userAgent: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
        fields: [
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,2",
            "osName": "iPhone",
            "osVersion": "18.3.2.22D82"
        ]
    ),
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
    )
]

extension InnerTubeClient {
    /// Tries several YouTube clients in turn and returns the first audio-only stream that works.
    func audioStream(videoId: String) async throws -> StreamInfo {
        let visitorData = await VisitorStore.shared.get()

        var failures: [String] = []
        for client in playerClients {
            do {
                return try await fetchStream(videoId: videoId, client: client, visitorData: visitorData)
            } catch {
                failures.append(error.localizedDescription)
            }
        }

        // Next attempt will ask for a fresh visitor id
        await VisitorStore.shared.reset()
        throw StreamError.allFailed(failures, hadVisitorData: visitorData != nil)
    }

    private func fetchStream(videoId: String, client: PlayerClient, visitorData: String?) async throws -> StreamInfo {
        let endpoint = URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(client.clientNumber, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let visitorData = visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }

        let body: [String: Any] = [
            "context": client.context(visitorData: visitorData),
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

import Foundation

struct StreamInfo {
    let url: URL
    let userAgent: String
    var clientName: String = ""
    var contentLength: Int64 = 0
    var durationSeconds: Double = 0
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

// MARK: - Player clients
// Client parameters adapted from Mochy iOS by HGPhutJB (pucpucpuc), GPL-3.0:
// https://github.com/HGPhutJB/Mochy-iOS  (see NOTICE)

private struct PlayerClient {
    let name: String
    let clientNumber: String
    let version: String
    let userAgent: String
    let origin: String
    var apiFormat: String = "1"
    var ownVisitor: Bool = false
    var fields: [String: Any] = [:]

    func contextClient(visitorData: String?) -> [String: Any] {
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
        return client
    }
}

private let playerClients: [PlayerClient] = [
    // Apple Vision Pro app: still returns full AAC audio without a PO token.
    PlayerClient(
        name: "VISIONOS",
        clientNumber: "101",
        version: "1.04",
        userAgent: "com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)",
        origin: "https://www.youtube.com",
        apiFormat: "2",
        ownVisitor: true,
        fields: [
            "osName": "visionOS",
            "osVersion": "26.6.0.23O770",
            "deviceMake": "Apple",
            "deviceModel": "RealityDevice17,1",
            "clientScreen": "WATCH",
            "utcOffsetMinutes": 0,
            "platform": "MOBILE"
        ]
    ),
    PlayerClient(
        name: "ANDROID_VR",
        clientNumber: "28",
        version: "1.61.48",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)",
        origin: "https://music.youtube.com",
        fields: [
            "osName": "Android",
            "osVersion": "12",
            "deviceMake": "Oculus",
            "deviceModel": "Quest 3",
            "androidSdkVersion": "32"
        ]
    ),
    PlayerClient(
        name: "IOS",
        clientNumber: "5",
        version: "21.03.1",
        userAgent: "com.google.ios.youtube/21.03.1 (iPhone16,2; U; CPU iOS 18_2 like Mac OS X;)",
        origin: "https://music.youtube.com",
        fields: [
            "osName": "iPhone",
            "osVersion": "18.2.22C152",
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,2"
        ]
    )
]

// MARK: - Visitor id (one per client, handed out to signed-out visitors)

private actor VisitorStore {
    static let shared = VisitorStore()
    private var cache: [String: String] = [:]

    func get(for client: PlayerClient) async -> String? {
        if let existing = cache[client.name] { return existing }
        guard let fetched = await fetch(client) else { return nil }
        cache[client.name] = fetched
        return fetched
    }

    func reset() {
        cache.removeAll()
    }

    private func fetch(_ client: PlayerClient) async -> String? {
        guard let url = URL(string: client.origin + "/youtubei/v1/visitor_id?prettyPrint=false") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.apiFormat, forHTTPHeaderField: "X-Goog-Api-Format-Version")
        request.setValue(client.clientNumber, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")

        let body: [String: Any] = ["context": ["client": client.contextClient(visitorData: nil)]]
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

// MARK: - Resolver

extension InnerTubeClient {
    /// Tries each client in turn. A link only counts if its last byte can be fetched:
    /// truncated links (YouTube cuts them after ~1 MB without a token) are refused there.
    func audioStream(videoId: String) async throws -> StreamInfo {
        var notes: [String] = []
        var fallback: StreamInfo?

        for client in playerClients {
            var visitor: String?
            if client.ownVisitor {
                visitor = await VisitorStore.shared.get(for: client)
            }
            do {
                let info = try await fetchStream(videoId: videoId, client: client, visitorData: visitor)
                if await isFullLength(info) {
                    return info
                }
                notes.append("\(client.name): link truncated")
                if fallback == nil { fallback = info }
            } catch {
                var note = error.localizedDescription
                if client.ownVisitor {
                    note += visitor != nil ? " [visitor ok]" : " [no visitor]"
                }
                notes.append(note)
            }
        }

        if let fallback = fallback {
            return fallback
        }
        // Next attempt asks for fresh visitor ids
        await VisitorStore.shared.reset()
        throw StreamError.allFailed(notes)
    }

    /// Full links answer a request for the very last byte; truncated links answer 403.
    private func isFullLength(_ info: StreamInfo) async -> Bool {
        guard info.contentLength > 1 else { return true }
        var request = URLRequest(url: info.url)
        request.timeoutInterval = 8
        request.setValue(info.userAgent, forHTTPHeaderField: "User-Agent")
        let last = info.contentLength - 1
        request.setValue("bytes=\(last)-\(last)", forHTTPHeaderField: "Range")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse {
                return (200..<300).contains(http.statusCode)
            }
            return true
        } catch {
            return true   // temporary network error: don't reject the client
        }
    }

    private func fetchStream(videoId: String, client: PlayerClient, visitorData: String?) async throws -> StreamInfo {
        guard let endpoint = URL(string: client.origin + "/youtubei/v1/player?prettyPrint=false") else {
            throw StreamError.noAudioFormat(client: client.name)
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.apiFormat, forHTTPHeaderField: "X-Goog-Api-Format-Version")
        request.setValue(client.clientNumber, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        if let visitorData = visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }

        let body: [String: Any] = [
            "context": ["client": client.contextClient(visitorData: visitorData)],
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

        func rate(_ format: [String: Any]) -> Int {
            return (format["averageBitrate"] as? Int) ?? (format["bitrate"] as? Int) ?? 0
        }

        guard let best = audioFormats.max(by: { rate($0) < rate($1) }),
              let urlString = best["url"] as? String,
              let url = URL(string: urlString) else {
            throw StreamError.noAudioFormat(client: client.name)
        }

        var info = StreamInfo(url: url, userAgent: client.userAgent)
        info.clientName = client.name
        info.contentLength = Int64((best["contentLength"] as? String) ?? "") ?? 0
        if let ms = Double((best["approxDurationMs"] as? String) ?? "") {
            info.durationSeconds = ms / 1000
        } else if let details = json?["videoDetails"] as? [String: Any],
                  let seconds = Double((details["lengthSeconds"] as? String) ?? "") {
            info.durationSeconds = seconds
        }
        return info
    }
}

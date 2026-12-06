import Foundation

enum DownloadError: LocalizedError {
    case badStatus(Int)
    case emptyChunk

    var errorDescription: String? {
        switch self {
        case .badStatus(let code): return "Download failed (HTTP \(code))"
        case .emptyChunk: return "Download failed (empty data)"
        }
    }
}

/// Downloads a stream in small chunks (the way YouTube expects) and keeps it in the cache folder.
enum AudioDownloader {
    private static let chunkSize = 4 * 1024 * 1024

    static func download(stream: StreamInfo, videoId: String) async throws -> URL {
        let fileManager = FileManager.default
        let folder = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("audio", isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let fileURL = folder.appendingPathComponent("\(videoId).m4a")
        if fileManager.fileExists(atPath: fileURL.path) {
            return fileURL
        }

        var buffer = Data()
        var total = Int.max

        while buffer.count < total {
            let start = buffer.count
            let end = start + chunkSize - 1

            var request = URLRequest(url: stream.url)
            request.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200 || http.statusCode == 206 else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                throw DownloadError.badStatus(code)
            }

            if http.statusCode == 200 {
                // The server ignored the range and sent the whole file
                buffer = data
                break
            }

            if let contentRange = http.value(forHTTPHeaderField: "Content-Range"),
               let totalText = contentRange.split(separator: "/").last,
               let parsedTotal = Int(totalText) {
                total = parsedTotal
            }

            if data.isEmpty { throw DownloadError.emptyChunk }
            buffer.append(data)

            if total == Int.max {
                // No total length given: stop when a chunk comes back short
                if data.count < chunkSize { break }
            }
        }

        try buffer.write(to: fileURL, options: .atomic)
        return fileURL
    }
}

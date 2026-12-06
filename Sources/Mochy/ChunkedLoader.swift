import AVFoundation
import Foundation

/// YouTube cuts long single downloads, so AVPlayer is given a "virtual file" (custom URL scheme)
/// and this loader fetches the real bytes in small ranges, on demand.
/// Idea adapted from Mochy iOS by HGPhutJB (GPL-3.0), see NOTICE.
final class ChunkedLoader: NSObject, AVAssetResourceLoaderDelegate {
    static let scheme = "mochychunk"
    private static let chunkSize: Int64 = 768 * 1024

    let queue = DispatchQueue(label: "mochy.chunkloader")
    private(set) var assetURL: URL

    private let stream: StreamInfo
    private let totalLength: Int64
    private let session: URLSession
    private let lock = NSLock()
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    /// Needs the total file size; returns nil when it is unknown.
    init?(stream: StreamInfo) {
        guard stream.contentLength > 0,
              var components = URLComponents(url: stream.url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.scheme = ChunkedLoader.scheme
        guard let customURL = components.url else { return nil }

        self.stream = stream
        self.totalLength = stream.contentLength
        self.assetURL = customURL

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.httpAdditionalHeaders = [
            "User-Agent": stream.userAgent,
            "Accept": "*/*"
        ]
        self.session = URLSession(configuration: config)
        super.init()
    }

    deinit {
        session.invalidateAndCancel()
    }

    // MARK: - Task bookkeeping (kept synchronous because of NSLock)

    private func store(_ task: Task<Void, Never>, for request: AVAssetResourceLoadingRequest) {
        lock.lock()
        tasks[ObjectIdentifier(request)] = task
        lock.unlock()
    }

    private func takeTask(for request: AVAssetResourceLoadingRequest) -> Task<Void, Never>? {
        lock.lock()
        let task = tasks.removeValue(forKey: ObjectIdentifier(request))
        lock.unlock()
        return task
    }

    // MARK: - AVAssetResourceLoaderDelegate

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        guard loadingRequest.request.url?.scheme == ChunkedLoader.scheme else { return false }
        let task = Task<Void, Never> { [weak self] in
            guard let self = self else { return }
            await self.serve(loadingRequest)
        }
        store(task, for: loadingRequest)
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        takeTask(for: loadingRequest)?.cancel()
    }

    // MARK: - Serving requests

    private func serve(_ request: AVAssetResourceLoadingRequest) async {
        if let info = request.contentInformationRequest {
            info.contentType = "com.apple.m4a-audio"
            info.isByteRangeAccessSupported = true
            info.contentLength = totalLength
        }

        guard let dataRequest = request.dataRequest else {
            request.finishLoading()
            _ = takeTask(for: request)
            return
        }

        var offset = dataRequest.requestedOffset
        let end: Int64 = dataRequest.requestsAllDataToEndOfResource
            ? totalLength
            : min(dataRequest.requestedOffset + Int64(dataRequest.requestedLength), totalLength)

        while offset < end {
            if Task.isCancelled || request.isCancelled { return }

            let last = min(offset + ChunkedLoader.chunkSize, end) - 1
            guard let data = await fetchWithRetry(offset, last) else {
                if !request.isCancelled {
                    request.finishLoading(with: NSError(
                        domain: "Mochy", code: -2,
                        userInfo: [NSLocalizedDescriptionKey: "Stream interrupted"]
                    ))
                }
                _ = takeTask(for: request)
                return
            }
            dataRequest.respond(with: data)
            offset += Int64(data.count)
        }

        if !request.isCancelled {
            request.finishLoading()
        }
        _ = takeTask(for: request)
    }

    private func fetchWithRetry(_ start: Int64, _ end: Int64) async -> Data? {
        for attempt in 0..<3 {
            if Task.isCancelled { return nil }
            if let data = await fetch(start, end) { return data }
            if attempt < 2 {
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
        }
        return nil
    }

    /// Fetches bytes [start, end] (both included): first with the `range=` URL parameter, then with a Range header.
    private func fetch(_ start: Int64, _ end: Int64) async -> Data? {
        var requests: [URLRequest] = []

        if var components = URLComponents(url: stream.url, resolvingAgainstBaseURL: false) {
            var items = (components.queryItems ?? []).filter { $0.name != "range" }
            items.append(URLQueryItem(name: "range", value: "\(start)-\(end)"))
            components.queryItems = items
            if let url = components.url {
                requests.append(URLRequest(url: url))
            }
        }

        var headerRequest = URLRequest(url: stream.url)
        headerRequest.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
        requests.append(headerRequest)

        for request in requests {
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode),
                      !data.isEmpty else {
                    continue
                }
                let wanted = Int(end - start + 1)
                if http.statusCode == 200 && data.count > wanted {
                    // The server ignored the range and sent the whole file: cut out the part we need
                    guard data.count >= Int(end) + 1 else { continue }
                    return data.subdata(in: Int(start)..<(Int(end) + 1))
                }
                return data
            } catch {
                if Task.isCancelled { return nil }
                continue
            }
        }
        return nil
    }
}

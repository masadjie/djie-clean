import Foundation
import Network
import SwiftUI

struct SpeedResult: Codable, Identifiable {
    var id: Date { date }
    let date: Date
    let down, up, ping: Double
    let cellular: Bool
}

/// Measures against Apple's network quality servers, the same ones the Mac app uses.
/// Each direction runs four parallel transfers for a few seconds.
@MainActor
final class SpeedTest: ObservableObject {
    enum Phase: Equatable { case idle, connecting, download, upload, done, failed }
    static let shared = SpeedTest()

    @Published var phase = Phase.idle
    @Published var down = 0.0
    @Published var up = 0.0
    @Published var ping: Double?
    @Published var used: Int64 = 0
    @Published var cellular = false
    @Published var history: [SpeedResult] = {
        UserDefaults.standard.data(forKey: "speedHistory").flatMap { try? JSONDecoder().decode([SpeedResult].self, from: $0) } ?? []
    }()
    private var task: Task<Void, Never>?
    private let path = NWPathMonitor()

    private init() {
        path.pathUpdateHandler = { p in
            let c = p.usesInterfaceType(.cellular)
            Task { @MainActor in SpeedTest.shared.cellular = c }
        }
        path.start(queue: .main)
    }

    var running: Bool { [.connecting, .download, .upload].contains(phase) }

    private struct Config: Decodable {
        struct URLs: Decodable { let small_https_download_url, large_https_download_url, https_upload_url: URL }
        let urls: URLs
    }

    func start() {
        guard !running else { return }
        down = 0; up = 0; ping = nil; used = 0
        phase = .connecting
        task = Task {
            do {
                let (d, _) = try await URLSession.shared.data(from: URL(string: "https://mensura.cdn-apple.com/api/v1/gm/config")!)
                let urls = try JSONDecoder().decode(Config.self, from: d).urls
                ping = try await latency(urls.small_https_download_url)
                phase = .download
                down = try await measure(urls.large_https_download_url, upload: false) { self.down = $0 }
                phase = .upload
                up = try await measure(urls.https_upload_url, upload: true) { self.up = $0 }
                guard down > 0, up > 0 else { throw URLError(.networkConnectionLost) }
                history = Array(([SpeedResult(date: .now, down: down, up: up, ping: ping ?? 0, cellular: cellular)] + history).prefix(10))
                if let d = try? JSONEncoder().encode(history) { UserDefaults.standard.set(d, forKey: "speedHistory") }
                phase = .done
            } catch {
                phase = Task.isCancelled ? .idle : .failed
                if phase == .idle { down = 0; up = 0; ping = nil }
            }
        }
    }

    func cancel() { task?.cancel() }

    private func latency(_ url: URL) async throws -> Double {
        let s = URLSession(configuration: .ephemeral)
        defer { s.invalidateAndCancel() }
        var best = Double.infinity
        for i in 0..<6 {
            var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            r.httpMethod = "HEAD"
            let t = ContinuousClock.now
            _ = try await s.data(for: r)
            let ms = Double((ContinuousClock.now - t).components.attoseconds) / 1e15 + Double((ContinuousClock.now - t).components.seconds) * 1000
            if i > 0 { best = min(best, ms) }   // the first one includes the TLS handshake
        }
        return best
    }

    private func measure(_ url: URL, upload: Bool, live: @escaping (Double) -> Void) async throws -> Double {
        let counter = TransferCounter()
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpMaximumConnectionsPerHost = 4
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: cfg, delegate: counter, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let payload = upload ? Data(count: 24_000_000) : Data()
        counter.restart = { [weak session] in
            guard let session else { return }
            if upload {
                var r = URLRequest(url: url); r.httpMethod = "POST"
                r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
                session.uploadTask(with: r, from: payload).resume()
            } else {
                session.dataTask(with: url).resume()
            }
        }
        for _ in 0..<4 { counter.restart?() }
        defer { counter.restart = nil }

        let begin = ContinuousClock.now, already = used
        var marks: [(t: Double, bytes: Int64)] = [(0, 0)]
        var speed = 0.0
        for _ in 0..<32 {   // 8 seconds
            try await Task.sleep(for: .milliseconds(250))
            let e = (ContinuousClock.now - begin).components
            let t = Double(e.seconds) + Double(e.attoseconds) / 1e18
            if counter.failed && counter.bytes == 0 { throw URLError(.notConnectedToInternet) }
            marks.append((t, counter.bytes))
            // Rate over the last 3 seconds: ignores the slow start.
            let from = marks.first { $0.t >= t - 3 } ?? marks[0]
            if t > from.t { speed = Double(counter.bytes - from.bytes) * 8 / (t - from.t) / 1e6 }
            live(speed)
            used = already + counter.bytes
        }
        return speed
    }
}

private final class TransferCounter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _bytes: Int64 = 0, _failed = false, _restart: (() -> Void)?
    var bytes: Int64 { lock.withLock { _bytes } }
    var failed: Bool { lock.withLock { _failed } }
    var restart: (() -> Void)? {
        get { lock.withLock { _restart } }
        set { lock.withLock { _restart = newValue } }
    }
    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard !(dataTask is URLSessionUploadTask) else { return }
        lock.withLock { _bytes += Int64(data.count) }
    }
    func urlSession(_ s: URLSession, task: URLSessionTask, didSendBodyData n: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        lock.withLock { _bytes += n }
    }
    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if error == nil { restart?() } else { lock.withLock { _failed = true } }
    }
}

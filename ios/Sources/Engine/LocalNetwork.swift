import Foundation
import Network

struct NetDevice: Identifiable, Hashable, Sendable {
    let ip: String
    var name: String?
    var ports: [Int]
    var id: String { ip }
    var last: Int { Int(ip.split(separator: ".").last ?? "0") ?? 0 }
}

enum LocalNetwork {
    /// This iPhone's Wi-Fi address.
    static func wifiIP() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let a = p.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), String(cString: p.pointee.ifa_name) == "en0" else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 { return String(cString: host) }
        }
        return nil
    }

    static func publicIP() async -> String? {
        var r = URLRequest(url: URL(string: "https://api.ipify.org")!, timeoutInterval: 6)
        r.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (d, _) = try? await URLSession.shared.data(for: r) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static let ports = [80, 443, 22, 53, 445, 554, 8080, 9100, 62078, 7000]

    /// iOS gives apps no ARP table, so a device is found when it answers (or actively refuses) a TCP connection.
    static func sweep(_ ip: String, progress: @escaping @Sendable (Double) -> Void) async -> [NetDevice] {
        let base = ip.split(separator: ".").prefix(3).joined(separator: ".")
        var found: [NetDevice] = []
        let hosts = (1...254).map { "\(base).\($0)" }
        var next = 0, done = 0
        await withTaskGroup(of: NetDevice?.self) { group in
            func add() { if next < hosts.count, !Task.isCancelled { let h = hosts[next]; next += 1; group.addTask { await check(h) } } }
            for _ in 0..<24 { add() }
            for await r in group {
                done += 1; progress(Double(done) / Double(hosts.count))
                if let r { found.append(r) }
                add()
            }
        }
        return found.sorted { $0.last < $1.last }
    }

    private static func check(_ ip: String) async -> NetDevice? {
        let results = await withTaskGroup(of: (Int, Reply).self) { g in
            for p in ports { g.addTask { (p, await probe(ip, p)) } }
            var r: [(Int, Reply)] = []
            for await x in g { r.append(x) }
            return r
        }
        guard results.contains(where: { $0.1 != .silent }) else { return nil }
        return NetDevice(ip: ip, name: reverseName(ip), ports: results.filter { $0.1 == .open }.map(\.0).sorted())
    }

    enum Reply { case open, refused, silent }

    private static func probe(_ ip: String, _ port: Int) async -> Reply {
        let c = NWConnection(host: NWEndpoint.Host(ip), port: NWEndpoint.Port(integerLiteral: UInt16(port)), using: .tcp)
        let once = Once()
        return await withCheckedContinuation { k in
            let end: @Sendable (Reply) -> Void = { r in if once.first() { c.cancel(); k.resume(returning: r) } }
            c.stateUpdateHandler = { s in
                switch s {
                case .ready: end(.open)
                case .waiting(let e), .failed(let e):
                    if case .posix(let code) = e, code == .ECONNREFUSED { end(.refused) } else { end(.silent) }
                default: break
                }
            }
            c.start(queue: .global(qos: .utility))
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.9) { end(.silent) }
        }
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock(); private var used = false
        func first() -> Bool { lock.withLock { defer { used = true }; return !used } }
    }

    private static func reverseName(_ ip: String) -> String? {
        var a = sockaddr_in()
        a.sin_family = sa_family_t(AF_INET); a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        guard inet_pton(AF_INET, ip, &a.sin_addr) == 1 else { return nil }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            getnameinfo($0, socklen_t(MemoryLayout<sockaddr_in>.size), &host, socklen_t(host.count), nil, 0, NI_NAMEREQD)
        } }
        return r == 0 ? String(cString: host) : nil
    }

    static func portName(_ p: Int) -> String {
        [80: "HTTP", 443: "HTTPS", 22: "SSH", 53: "DNS", 445: "SMB", 554: "RTSP", 8080: "HTTP 8080", 9100: "Printer", 62078: "iPhone/iPad", 7000: "AirPlay"][p] ?? "\(p)"
    }
}

import Foundation
import Network
import CoreWLAN
import CoreImage.CIFilterBuiltins
import AppKit

struct NetInfo: Sendable {
    var iface = "en0"
    var ip: String?
    var mask: String?
    var gateway: String?
    var ssid: String?
}

struct NetDevice: Identifiable, Hashable, Sendable {
    var id: String { ip }
    let ip: String
    var mac: String?
    var name: String?
    var isGateway = false
    var isSelf = false
    var ports: [Int]? = nil

    var kind: (icon: String, label: String) {
        let n = (name ?? "").lowercased()
        if isSelf { return ("laptopcomputer", L("Mac ini")) }
        if isGateway { return ("wifi.router.fill", L("Router")) }
        if n.contains("iphone") { return ("iphone", "iPhone") }
        if n.contains("ipad") { return ("ipad", "iPad") }
        if n.contains("macbook") || n.contains("imac") || n.contains("mac") { return ("desktopcomputer", "Mac") }
        if n.contains("tv") || n.contains("chromecast") || n.contains("roku") { return ("tv", "TV") }
        if n.contains("print") || n.contains("epson") || n.contains("canon") || n.contains("brother") || n.contains("hp") { return ("printer.fill", "Printer") }
        if n.contains("android") || n.contains("galaxy") || n.contains("redmi") || n.contains("oppo") || n.contains("vivo") { return ("candybarphone", "Ponsel") }
        if let p = ports {
            if p.contains(9100) || p.contains(631) { return ("printer.fill", "Printer") }
            if p.contains(554) { return ("video.fill", "Kamera/CCTV") }
            if p.contains(3389) || p.contains(445) { return ("pc", "Komputer") }
        }
        return ("questionmark.circle", L("Perangkat"))
    }
}

enum NetScanner {
    static let commonPorts = [21, 22, 23, 53, 80, 139, 443, 445, 548, 554, 631, 3389, 5000, 5900, 8080, 9100]

    static func info() -> NetInfo {
        var info = NetInfo()
        let route = Shell.run("/sbin/route -n get default")
        for line in route.output.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            if parts[0] == "gateway" { info.gateway = parts[1] }
            if parts[0] == "interface" { info.iface = parts[1] }
        }
        var ptr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ptr) == 0, let first = ptr {
            defer { freeifaddrs(ptr) }
            for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
                let ifa = p.pointee
                guard String(cString: ifa.ifa_name) == info.iface, let a = ifa.ifa_addr, a.pointee.sa_family == UInt8(AF_INET) else { continue }
                info.ip = numeric(a)
                if let m = ifa.ifa_netmask { info.mask = numeric(m) }
            }
        }
        info.ssid = WiFi.currentSSID()
        return info
    }

    private static func numeric(_ a: UnsafeMutablePointer<sockaddr>) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
        return String(cString: host)
    }

    private static func toInt(_ s: String) -> UInt32? {
        let p = s.split(separator: ".").compactMap { UInt32($0) }
        guard p.count == 4 else { return nil }
        return p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]
    }
    private static func toStr(_ v: UInt32) -> String { "\(v >> 24 & 255).\(v >> 16 & 255).\(v >> 8 & 255).\(v & 255)" }

    /// Pokes every address on the subnet with a UDP packet (fills the ARP table), then reads `arp -an`.
    static func sweep(_ info: NetInfo) async -> [NetDevice] {
        guard let ipS = info.ip, let ip = toInt(ipS) else { return [] }
        var mask = info.mask.flatMap(toInt) ?? 0xFFFF_FF00
        if mask < 0xFFFF_FC00 { mask = 0xFFFF_FC00 } // cap at /22 (1022 hosts)
        let net = ip & mask, bcast = net | ~mask
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        if fd >= 0 {
            var payload: UInt8 = 0
            for round in 0..<2 {
                var h = net + 1
                while h < bcast {
                    var addr = sockaddr_in()
                    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                    addr.sin_family = sa_family_t(AF_INET)
                    addr.sin_port = in_port_t(9).bigEndian
                    addr.sin_addr = in_addr(s_addr: h.bigEndian)
                    _ = withUnsafePointer(to: &addr) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, &payload, 1, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
                    }
                    h += 1
                }
                try? await Task.sleep(for: .milliseconds(round == 0 ? 1200 : 1800))
            }
            close(fd)
        }
        var devices: [String: NetDevice] = [:]
        for line in Shell.run("/usr/sbin/arp -an").output.split(separator: "\n") {
            // ? (192.168.1.1) at a0:b1:c2:d3:e4:f5 on en0 ifscope [ethernet]
            guard line.contains(" on \(info.iface)"), !line.contains("incomplete"),
                  let l = line.firstIndex(of: "("), let r = line.firstIndex(of: ")") else { continue }
            let addr = String(line[line.index(after: l)..<r])
            guard let v = toInt(addr), v & mask == net, v != bcast else { continue }
            let mac = line.components(separatedBy: " at ").dropFirst().first?.components(separatedBy: " ").first
            devices[addr] = NetDevice(ip: addr, mac: mac, isGateway: addr == info.gateway)
        }
        devices[ipS] = NetDevice(ip: ipS, mac: nil, name: Host.current().localizedName, isSelf: true)
        // Names (reverse DNS / mDNS), in parallel
        let list = Array(devices.values)
        let named = await withTaskGroup(of: NetDevice.self) { g -> [NetDevice] in
            for d in list { g.addTask { var d = d; if d.name == nil { d.name = reverseName(d.ip) }; return d } }
            var out: [NetDevice] = []
            for await d in g { out.append(d) }
            return out
        }
        return named.sorted { (toInt($0.ip) ?? 0) < (toInt($1.ip) ?? 0) }
    }

    private static func reverseName(_ ip: String) -> String? {
        var sa = sockaddr_in()
        sa.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); sa.sin_family = sa_family_t(AF_INET)
        inet_pton(AF_INET, ip, &sa.sin_addr)
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let r = withUnsafePointer(to: &sa) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getnameinfo($0, socklen_t(MemoryLayout<sockaddr_in>.size), &host, socklen_t(host.count), nil, 0, NI_NAMEREQD)
            }
        }
        guard r == 0 else { return nil }
        let n = String(cString: host)
        return n.hasSuffix(".local") ? String(n.dropLast(6)) : n
    }

    /// Which common ports answer (TCP connect, 0.8 s each, all in parallel).
    static func openPorts(_ ip: String) async -> [Int] {
        await withTaskGroup(of: Int?.self) { g in
            for port in commonPorts { g.addTask { await probe(ip, port) ? port : nil } }
            var out: [Int] = []
            for await p in g { if let p { out.append(p) } }
            return out.sorted()
        }
    }

    private static func probe(_ ip: String, _ port: Int) async -> Bool {
        await withCheckedContinuation { cont in
            let c = NWConnection(host: NWEndpoint.Host(ip), port: NWEndpoint.Port(integerLiteral: UInt16(port)), using: .tcp)
            let once = OnceFlag()
            c.stateUpdateHandler = { s in
                switch s {
                case .ready: if once.set() { c.cancel(); cont.resume(returning: true) }
                case .failed, .cancelled, .waiting: if once.set() { c.cancel(); cont.resume(returning: false) }
                default: break
                }
            }
            c.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.8) { if once.set() { c.cancel(); cont.resume(returning: false) } }
        }
    }

    static func portName(_ p: Int) -> String {
        [21: L("FTP"), 22: L("SSH"), 23: L("Telnet"), 53: L("DNS"), 80: "HTTP", 139: L("NetBIOS"), 443: "HTTPS", 445: L("SMB"), 548: L("AFP"),
         554: "RTSP", 631: L("IPP"), 3389: L("RDP"), 5000: L("UPnP"), 5900: L("VNC"), 8080: L("HTTP-alt"), 9100: L("Printer")][p] ?? "\(p)"
    }

    static func publicIP() async -> String? {
        guard let url = URL(string: "https://api.ipify.org") else { return nil }
        guard let (d, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

final class OnceFlag: @unchecked Sendable {
    private var done = false
    private let lock = NSLock()
    func set() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
}

enum WiFi {
    static func device() -> String {
        let out = Shell.run("/usr/sbin/networksetup -listallhardwareports").output
        var lines = out.split(separator: "\n").makeIterator()
        while let l = lines.next() {
            if l.contains("Wi-Fi") || l.contains("AirPort"), let d = lines.next(), d.hasPrefix("Device:") {
                return d.replacingOccurrences(of: "Device:", with: "").trimmingCharacters(in: .whitespaces)
            }
        }
        return "en0"
    }

    static func currentSSID() -> String? {
        if let s = CWWiFiClient.shared().interface()?.ssid(), !s.isEmpty { return s }
        for line in Shell.run("/usr/sbin/ipconfig getsummary \(device())").output.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("SSID :") {
                let v = t.replacingOccurrences(of: "SSID :", with: "").trimmingCharacters(in: .whitespaces)
                if !v.isEmpty && !v.contains("redacted") { return v }
            }
        }
        return nil
    }

    static func savedNetworks() -> [String] {
        Shell.run("/usr/sbin/networksetup -listpreferredwirelessnetworks \(device())").output
            .split(separator: "\n").dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Reads a saved Wi-Fi password from the System keychain. macOS shows its own prompt and the user
    /// authorises it; nothing is stored by Djie Clean.
    static func password(for ssid: String) -> (password: String?, error: String?) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-D", "AirPort network password", "-a", ssid, "-w"]
        let out = Pipe(), err = Pipe()
        p.standardOutput = out; p.standardError = err
        do { try p.run() } catch { return (nil, error.localizedDescription) }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let e = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        let pw = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
        if p.terminationStatus == 0, !pw.isEmpty { return (pw, nil) }
        if e.contains("could not be found") { return (nil, L("Password jaringan ini tidak tersimpan di Mac.")) }
        return (nil, L("Dibatalkan atau tidak diizinkan."))
    }
}

enum QR {
    static func image(_ text: String, size: CGFloat = 220) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8); f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        let scaled = out.transformed(by: CGAffineTransform(scaleX: size / out.extent.width, y: size / out.extent.height))
        let rep = NSCIImageRep(ciImage: scaled)
        let img = NSImage(size: rep.size); img.addRepresentation(rep)
        return img
    }
    static func wifi(ssid: String, password: String) -> String {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;").replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: ":", with: "\\:") }
        return "WIFI:T:WPA;S:\(esc(ssid));P:\(esc(password));;"
    }
}

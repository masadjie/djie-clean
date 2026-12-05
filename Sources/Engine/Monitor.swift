import Foundation
import Darwin
import IOKit.ps
import ServiceManagement
import UserNotifications
import SwiftUI
import AppKit

/// Live machine stats for the menu bar dashboard and the Monitor page.
@MainActor
final class SystemMonitor: ObservableObject {
    static let shared = SystemMonitor()

    struct Proc: Identifiable, Hashable {
        var id: Int32 { pid }; let pid: Int32; let name: String; let cpu: Double; let memMB: Double
        var display: String = ""; var appPath: String? = nil      // resolved off the main thread
    }
    struct Battery: Equatable { let percent: Int; let charging: Bool; let onAC: Bool; let minutesLeft: Int? }

    @Published var cpu: Double = 0                 // 0...1
    @Published var cpuHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var memUsed: UInt64 = 0
    @Published var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    @Published var diskFree: Int64 = 0
    @Published var diskTotal: Int64 = 0
    @Published var down: Double = 0                // bytes / s
    @Published var up: Double = 0
    @Published var downHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var upHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var battery: Battery?
    @Published var localIP: String = "–"
    @Published var topProcs: [Proc] = []
    var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private var timer: Timer?
    private var lastTicks: (busy: UInt64, total: UInt64)?
    private var lastNet: (rx: UInt64, tx: UInt64, at: Date)?
    private var tick = 0
    private var subscribers = 0
    private var background = false

    /// Keeps sampling in the background (for health alerts) even when no window is open.
    func startBackground() { guard !background else { return }; background = true; start() }

    /// Start sampling while someone is looking; stop when nobody is.
    func start() {
        subscribers += 1
        guard timer == nil else { return }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
    }
    func stop() {
        subscribers = max(0, subscribers - 1)
        if subscribers == 0 { timer?.invalidate(); timer = nil }
    }

    private func sample() {
        tick += 1
        // CPU
        if let t = Self.cpuTicks() {
            if let l = lastTicks, t.total > l.total {
                cpu = Double(t.busy - l.busy) / Double(t.total - l.total)
            }
            lastTicks = t
        }
        cpuHistory = Array((cpuHistory + [cpu]).suffix(40))
        // Memory & disk
        memUsed = Self.memoryUsed()
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]) {
            diskTotal = Int64(v.volumeTotalCapacity ?? 0)
            diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
        }
        // Network
        let n = Self.netBytes()
        let now = Date()
        if let l = lastNet {
            let dt = max(now.timeIntervalSince(l.at), 0.5)
            down = Double(n.rx &- l.rx) / dt
            up = Double(n.tx &- l.tx) / dt
            if down < 0 || down > 1e11 { down = 0 }
            if up < 0 || up > 1e11 { up = 0 }
        }
        lastNet = (n.rx, n.tx, now)
        downHistory = Array((downHistory + [down]).suffix(40))
        upHistory = Array((upHistory + [up]).suffix(40))
        if localIP != (n.ip ?? "–") { localIP = n.ip ?? "–" }
        let b = Self.readBattery(); if b != battery { battery = b }
        HealthAlerts.shared.evaluate(self)
        if tick % 2 == 1 && subscribers > (background ? 1 : 0) {
            Task.detached { let p = Self.topProcesses(); await MainActor.run { if self.topProcs != p { self.topProcs = p } } }
        }
    }

    // MARK: readers

    nonisolated static func cpuTicks() -> (busy: UInt64, total: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return nil }
        let user = UInt64(info.cpu_ticks.0), sys = UInt64(info.cpu_ticks.1), idle = UInt64(info.cpu_ticks.2), nice = UInt64(info.cpu_ticks.3)
        return (user + sys + nice, user + sys + nice + idle)
    }

    nonisolated static func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return 0 }
        let page = UInt64(vm_kernel_page_size)
        return (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    /// Total bytes in/out over physical interfaces, plus the first IPv4 address found on en*.
    nonisolated static func netBytes() -> (rx: UInt64, tx: UInt64, ip: String?) {
        var ptr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ptr) == 0, let first = ptr else { return (0, 0, nil) }
        defer { freeifaddrs(ptr) }
        var rx: UInt64 = 0, tx: UInt64 = 0, ip: String?
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = p.pointee
            let name = String(cString: ifa.ifa_name)
            guard let addr = ifa.ifa_addr else { continue }
            let fam = addr.pointee.sa_family
            if fam == UInt8(AF_LINK), name.hasPrefix("en") || name.hasPrefix("pdp_ip") || name.hasPrefix("utun"),
               let d = ifa.ifa_data?.assumingMemoryBound(to: if_data.self).pointee {
                if name.hasPrefix("utun") { continue } // VPN traffic is already counted on en*
                rx += UInt64(d.ifi_ibytes); tx += UInt64(d.ifi_obytes)
            }
            if fam == UInt8(AF_INET), name.hasPrefix("en"), ip == nil {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    ip = String(cString: host)
                }
            }
        }
        return (rx, tx, ip)
    }

    nonisolated static func readBattery() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0, max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let charging = d[kIOPSIsChargingKey] as? Bool ?? false
            let onAC = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let mins = (d[kIOPSTimeToEmptyKey] as? Int).flatMap { $0 > 0 ? $0 : nil }
            return Battery(percent: max > 0 ? cur * 100 / max : cur, charging: charging, onAC: onAC, minutesLeft: onAC ? nil : mins)
        }
        return nil
    }

    nonisolated static func topProcesses() -> [Proc] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-Aceo", "pid=,pcpu=,rss=,comm=", "-r"]
        let out = Pipe(); p.standardOutput = out; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").prefix(6).compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let pid = Int32(parts[0]), let c = Double(parts[1]), let rss = Double(parts[2]) else { return nil }
            let app = NSRunningApplication(processIdentifier: pid)
            return Proc(pid: pid, name: String(parts[3]), cpu: c, memMB: rss / 1024,
                        display: app?.localizedName ?? String(parts[3]), appPath: app?.bundleURL?.path)
        }
    }
}

/// Start at login (System Settings › General › Login Items).
enum LoginItem {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }
    @discardableResult
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch { return error.localizedDescription }
    }
    /// The user asked for auto start: turn it on once on first launch; afterwards respect their toggle.
    static func setupOnFirstLaunch() {
        let key = "didSetupLoginItem"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        set(true)
    }
}

extension Double {
    /// Network speed like "1,2 MB/s".
    var rate: String { ByteCountFormatter.string(fromByteCount: Int64(self), countStyle: .file) + "/s" }
}


// MARK: - Mac health

struct HealthIssue: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let detail: String
    let icon: String
    let module: Module
}

extension SystemMonitor {
    var issues: [HealthIssue] {
        var out: [HealthIssue] = []
        if diskTotal > 0 {
            let freePct = Double(diskFree) / Double(diskTotal)
            if freePct < 0.12 || diskFree < 15_000_000_000 {
                out.append(HealthIssue(title: L("Disk hampir penuh"), detail: L("Tersisa {}", diskFree.bytes), icon: "internaldrive.fill", module: .spaceLens))
            }
        }
        if memTotal > 0, Double(memUsed) / Double(memTotal) > 0.92 {
            out.append(HealthIssue(title: L("Memori penuh"), detail: L("{} dari {} dipakai", memUsed.bytes, memTotal.bytes), icon: "memorychip.fill", module: .maintenance))
        }
        let recent = cpuHistory.suffix(10)
        if recent.count == 10, recent.reduce(0, +) / 10 > 0.85 {
            out.append(HealthIssue(title: L("CPU bekerja keras"), detail: L("Rata-rata {}% beberapa detik terakhir", Int(recent.reduce(0, +) * 10)), icon: "cpu.fill", module: .monitor))
        }
        if let b = battery, !b.onAC, b.percent <= 15 {
            out.append(HealthIssue(title: L("Baterai lemah"), detail: L("Tersisa {}%", b.percent), icon: "battery.25", module: .monitor))
        }
        return out
    }

    var health: (label: String, color: Color) {
        switch issues.count {
        case 0: (L("Baik"), Theme.lime)
        case 1: (L("Cukup"), Theme.amber)
        default: (L("Perlu perhatian"), Theme.coral)
        }
    }
}


/// Notifications when the Mac needs attention. Each kind is sent at most once every 6 hours.
@MainActor
final class HealthAlerts {
    static let shared = HealthAlerts()
    private var lastSent: [String: Date] = [:]
    private var highCPUSince: Date?

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "healthAlerts") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "healthAlerts"); if newValue { requestPermission() } }
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func evaluate(_ m: SystemMonitor) {
        guard enabled else { return }
        if m.diskTotal > 0, m.diskFree < 10_000_000_000 || Double(m.diskFree) / Double(m.diskTotal) < 0.08 {
            send("disk", L("Disk hampir penuh"), L("Tersisa {}. Buka Djie Clean untuk melegakan ruang.", m.diskFree.bytes))
        }
        if m.cpu > 0.9 { highCPUSince = highCPUSince ?? Date() } else { highCPUSince = nil }
        if let s = highCPUSince, Date().timeIntervalSince(s) > 120 {
            let top = m.topProcs.first.map { L(" Paling berat: {}.", $0.name) } ?? ""
            send("cpu", L("CPU penuh lebih dari 2 menit"), L("Mac bisa terasa lambat dan panas.{}", top))
        }
        if m.memTotal > 0, Double(m.memUsed) / Double(m.memTotal) > 0.95 {
            send("mem", L("Memori hampir habis"), L("Tutup aplikasi yang tidak dipakai atau jalankan Perawatan › Lega-kan memori."))
        }
        if let b = m.battery, !b.onAC, b.percent <= 10 {
            send("bat", L("Baterai {}%", b.percent), L("Sambungkan pengisi daya."))
        }
    }

    private func send(_ key: String, _ title: String, _ body: String) {
        if let last = lastSent[key], Date().timeIntervalSince(last) < 6 * 3600 { return }
        lastSent[key] = Date()
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "djie.\(key).\(Date().timeIntervalSince1970)", content: c, trigger: nil))
    }
}

/// Quit / force-quit a process from the "heaviest" lists.
enum ProcessKiller {
    static func quit(_ pid: Int32, force: Bool) -> Bool {
        if let app = NSRunningApplication(processIdentifier: pid) {
            return force ? app.forceTerminate() : app.terminate()
        }
        return kill(pid, force ? SIGKILL : SIGTERM) == 0
    }
}

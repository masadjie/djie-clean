import Foundation
import AppKit
import Darwin

// MARK: - Startup items (LaunchAgents / LaunchDaemons)

enum StartupScope: String, Sendable {
    case user = "Pengguna", agent = "Semua pengguna", daemon = "Sistem (root)"
}

struct StartupItem: Identifiable, Hashable, Sendable {
    var id: String { plist.path }
    let plist: URL
    let label: String
    let program: String?
    let scope: StartupScope
    let sign: SignStatus?
    let disabled: Bool

    var adminCommand: String {
        let domain = scope == .daemon ? "system" : "gui/$(id -u)"
        return "sudo launchctl bootout \(domain)/\(label); sudo rm '\(plist.path)'"
    }
}

enum StartupScanner {
    static func scan() -> [StartupItem] {
        let dirs: [(URL, StartupScope)] = [
            (FS.library.appendingPathComponent("LaunchAgents"), .user),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .agent),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .daemon),
        ]
        var out: [StartupItem] = []
        for (dir, scope) in dirs {
            for p in FS.children(dir) where p.pathExtension == "plist" {
                guard let data = try? Data(contentsOf: p),
                      let d = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { continue }
                let label = d["Label"] as? String ?? p.deletingPathExtension().lastPathComponent
                let prog = d["Program"] as? String ?? (d["ProgramArguments"] as? [String])?.first
                let sign = prog.flatMap { FS.exists(URL(fileURLWithPath: $0)) ? SignStatus.of(URL(fileURLWithPath: $0)) : nil }
                out.append(StartupItem(plist: p, label: label, program: prog, scope: scope, sign: sign,
                                       disabled: d["Disabled"] as? Bool ?? false))
            }
        }
        return out.sorted { $0.label < $1.label }
    }

    /// Unloads and trashes a per-user LaunchAgent. System ones need admin, done by the user.
    static func removeUserAgent(_ item: StartupItem) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = ["bootout", "gui/\(getuid())/\(item.label)"]
        try? p.run(); p.waitUntilExit()
        try FS.fm.trashItem(at: item.plist, resultingItemURL: nil)
    }
}

// MARK: - Machine stats

struct SystemStats: Sendable {
    var diskTotal: Int64 = 0
    var diskFree: Int64 = 0
    var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var memUsed: UInt64 = 0
    var model: String = ""
    var osVersion: String = ProcessInfo.processInfo.operatingSystemVersionString

    static func read() -> SystemStats {
        var s = SystemStats()
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]) {
            s.diskTotal = Int64(v.volumeTotalCapacity ?? 0)
            s.diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
        }
        s.memUsed = memoryUsed()
        var len = 0
        sysctlbyname("hw.model", nil, &len, nil, 0)
        if len > 0 {
            var buf = [CChar](repeating: 0, count: len)
            sysctlbyname("hw.model", &buf, &len, nil, 0)
            s.model = String(cString: buf)
        }
        return s
    }

    private static func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return 0 }
        let page = UInt64(vm_kernel_page_size)
        return (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }
}

// MARK: - Permissions & Trash

enum PermissionKind: String, CaseIterable, Identifiable, Sendable {
    case fullDisk, appManagement

    var id: String { rawValue }
    var title: String {
        switch self {
        case .fullDisk: L("Akses Disk Penuh")
        case .appManagement: L("Manajemen Aplikasi")
        }
    }
    var why: String {
        switch self {
        case .fullDisk: L("Wajib. Supaya Djie Clean bisa memindai cache, log, Tempat Sampah dan folder yang dilindungi macOS.")
        case .appManagement: L("Untuk Uninstaller. Tanpa izin ini macOS melarang Djie Clean menghapus aplikasi lain.")
        }
    }
    var icon: String {
        switch self {
        case .fullDisk: "externaldrive.fill.badge.checkmark"
        case .appManagement: "square.stack.3d.down.right.fill"
        }
    }
    var required: Bool { self == .fullDisk }
    var settingsURL: URL {
        switch self {
        case .fullDisk: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
        case .appManagement: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles")!
        }
    }
}

enum Permissions {
    /// Full Disk Access is needed to read protected folders such as ~/Library/Safari and the Trash.
    static func hasFullDiskAccess() -> Bool {
        let probes = ["Library/Safari", "Library/Containers/com.apple.stocks", "Library/Mail"]
        for p in probes {
            let u = FS.home.appendingPathComponent(p)
            guard FS.exists(u) else { continue }
            return (try? FS.fm.contentsOfDirectory(atPath: u.path)) != nil
        }
        return (try? FS.fm.contentsOfDirectory(atPath: FS.home.appendingPathComponent(".Trash").path)) != nil
    }

    @MainActor static func openFullDiskAccessSettings() { open(.fullDisk) }
    @MainActor static func open(_ kind: PermissionKind) { NSWorkspace.shared.open(kind.settingsURL) }

    /// Relaunches the app (some permissions only apply to a fresh process).
    @MainActor static func relaunch() {
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.7; open \"$0\"", path]
        try? p.run()
        NSApp.terminate(nil)
    }
    @MainActor static func openLoginItemsSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
    }
}

enum TrashBin {
    static var url: URL { FS.home.appendingPathComponent(".Trash") }

    struct Failure: Identifiable, Hashable, Sendable {
        var id: String { name }
        let name: String
        let reason: String
    }

    /// Visible items in the Trash, or nil when it cannot be read (no Full Disk Access).
    static func items() -> [URL]? {
        guard let all = try? FS.fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: []) else { return nil }
        return all.filter { $0.lastPathComponent != ".DS_Store" }
    }

    static func size() -> (bytes: Int64, count: Int)? {
        guard let items = items() else { return nil }
        return (items.reduce(0) { $0 + FS.size(of: $1) }, items.count)
    }

    /// Permanently deletes one Trash item. Retries after unlocking (`chflags nouchg`) and making it
    /// writable, since a single locked or read-only file makes FileManager give up on the whole folder.
    static func remove(_ u: URL) -> Failure? {
        if (try? FS.fm.removeItem(at: u)) != nil { return nil }
        run("/usr/bin/chflags", ["-R", "nouchg", u.path])
        run("/bin/chmod", ["-R", "u+rwX", u.path])
        do {
            try FS.fm.removeItem(at: u)
            return nil
        } catch {
            if !FS.exists(u) { return nil }
            return Failure(name: u.lastPathComponent, reason: describe(error, u))
        }
    }

    /// Last resort: ask Finder to empty the Trash. Finder can remove admin-owned items
    /// (it asks for the password itself). Needs the user's OK for automation once.
    static func emptyWithFinder() -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "tell application \"Finder\" to empty trash"]
        let err = Pipe(); p.standardError = err
        do { try p.run() } catch { return error.localizedDescription }
        p.waitUntilExit()
        if p.terminationStatus == 0 { return nil }
        let msg = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return msg.contains("-1743") ? L("Djie Clean belum diizinkan mengontrol Finder.") : msg.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func describe(_ error: Error, _ u: URL) -> String {
        let ns = error as NSError
        let posix = (ns.userInfo[NSUnderlyingErrorKey] as? NSError)?.code
        if posix == Int(EPERM) || posix == Int(EACCES) || ns.code == NSFileWriteNoPermissionError {
            return u.pathExtension == "app" ? L("Dilindungi macOS (butuh izin Manajemen Aplikasi)") : L("Milik sistem / butuh password admin")
        }
        if posix == Int(EBUSY) { return L("Sedang dipakai aplikasi lain") }
        return ns.localizedDescription
    }

    @discardableResult
    private static func run(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardError = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}

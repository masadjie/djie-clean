import Foundation
import AppKit

/// Deep Clean looks past the everyday caches: browser data caches, sandboxed app caches,
/// Electron app caches, Mail attachment downloads, old iPhone backups and firmware,
/// Xcode leftovers, stale build folders (node_modules / Rust target) and old installers.
enum DeepGroup: String, CaseIterable, Identifiable, Sendable {
    case browser, appCaches, electron, mail, iosBackups, iosUpdates, xcode, buildDirs, installers

    var id: String { rawValue }
    var title: String {
        switch self {
        case .browser: L("Cache browser")
        case .appCaches: L("Cache aplikasi sandbox")
        case .electron: L("Cache aplikasi web (Electron)")
        case .mail: L("Lampiran Mail yang diunduh")
        case .iosBackups: L("Backup iPhone / iPad")
        case .iosUpdates: L("File update iOS (.ipsw)")
        case .xcode: L("Sisa Xcode")
        case .buildDirs: L("Folder build lama")
        case .installers: L("Installer di Downloads")
        }
    }
    var detail: String {
        switch self {
        case .browser: L("Cache halaman & service worker. Tutup browsernya dulu. Login & riwayat tidak dihapus.")
        case .appCaches: L("Cache di ~/Library/Containers yang dibuat ulang otomatis.")
        case .electron: L("Cache, Code Cache & GPUCache milik Slack, Discord, VS Code, WhatsApp dll.")
        case .mail: L("Salinan lampiran yang pernah dibuka di Mail. Email aslinya tetap ada.")
        case .iosBackups: L("Backup lama perangkat. Pastikan kamu punya backup terbaru sebelum menghapus.")
        case .iosUpdates: L("Firmware yang sudah terpasang dan tidak diperlukan lagi.")
        case .xcode: L("Archive build lama, cache Xcode dan device support watchOS.")
        case .buildDirs: L("node_modules & target Rust yang tidak disentuh 30+ hari. Bisa dibuat ulang (npm install / cargo build).")
        case .installers: L(".dmg / .pkg yang lebih dari 7 hari di Downloads.")
        }
    }
    var icon: String {
        switch self {
        case .browser: "globe"
        case .appCaches: "shippingbox.fill"
        case .electron: "atom"
        case .mail: "envelope.fill"
        case .iosBackups: "iphone"
        case .iosUpdates: "arrow.down.circle.fill"
        case .xcode: "hammer.fill"
        case .buildDirs: "cube.box.fill"
        case .installers: "opticaldiscdrive.fill"
        }
    }
}

struct DeepItem: Identifiable, Hashable, Sendable {
    var id: String { urls.first?.path ?? name }
    let name: String
    let urls: [URL]
    let size: Int64
    let group: DeepGroup
    /// Safe items are pre-selected; the rest need a look first.
    let safe: Bool
    var note: String? = nil

    var asCleanItem: CleanItem { CleanItem(name: name, urls: urls, size: size, kind: nil) }
}

enum DeepScanner {
    private static let minSize: Int64 = 2_000_000

    static func scan() -> [DeepItem] {
        var out: [DeepItem] = []
        let lib = FS.library, home = FS.home

        func add(_ urls: [URL], _ g: DeepGroup, _ name: String, safe: Bool = true, note: String? = nil, min: Int64 = minSize) {
            let existing = urls.filter { FS.exists($0) }
            guard !existing.isEmpty else { return }
            let size = existing.reduce(Int64(0)) { $0 + FS.size(of: $1) }
            if size >= min { out.append(DeepItem(name: name, urls: existing, size: size, group: g, safe: safe, note: note)) }
        }

        // Browsers: top-level cache folders
        let browserCaches: [(String, [String])] = [
            ("Safari", ["Library/Caches/com.apple.Safari", "Library/Containers/com.apple.Safari/Data/Library/Caches"]),
            (L("Google Chrome"), ["Library/Caches/Google/Chrome"]),
            (L("Microsoft Edge"), ["Library/Caches/Microsoft Edge"]),
            ("Brave", ["Library/Caches/BraveSoftware"]),
            ("Firefox", ["Library/Caches/Firefox"]),
            ("Arc", ["Library/Caches/Arc", "Library/Caches/company.thebrowser.Browser"]),
            ("Opera", ["Library/Caches/com.operasoftware.Opera"]),
        ]
        for (n, paths) in browserCaches { add(paths.map { home.appendingPathComponent($0) }, .browser, n) }

        // Chromium profiles: web caches inside each profile
        let chromium: [(String, String)] = [
            (L("Chrome"), "Application Support/Google/Chrome"), (L("Edge"), "Application Support/Microsoft Edge"),
            ("Brave", "Application Support/BraveSoftware/Brave-Browser"), ("Arc", "Application Support/Arc/User Data"),
        ]
        let profileCaches = ["Service Worker/CacheStorage", "Service Worker/ScriptCache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache"]
        for (n, root) in chromium {
            for p in FS.children(lib.appendingPathComponent(root)) where p.lastPathComponent == "Default" || p.lastPathComponent.hasPrefix("Profile ") {
                add(profileCaches.map { p.appendingPathComponent($0) }, .browser, "\(n) · \(p.lastPathComponent) (cache web)")
            }
        }

        // Sandboxed app caches
        for c in FS.children(lib.appendingPathComponent("Containers")) where c.lastPathComponent != "com.apple.Safari" {
            add([c.appendingPathComponent("Data/Library/Caches")], .appCaches, appName(forBundleID: c.lastPathComponent), min: 5_000_000)
        }

        // Electron / Chromium-based apps
        let electronDirs = ["Cache", "Code Cache", "GPUCache", "CachedData", "Service Worker/CacheStorage", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache"]
        let skipSupport: Set<String> = [L("Google"), L("Microsoft Edge"), L("BraveSoftware"), "Arc", L("MobileSync"), "Firefox"]
        for a in FS.children(lib.appendingPathComponent("Application Support")) where !skipSupport.contains(a.lastPathComponent) {
            add(electronDirs.map { a.appendingPathComponent($0) }, .electron, a.lastPathComponent, min: 5_000_000)
        }

        // Mail downloads
        add([lib.appendingPathComponent("Containers/com.apple.mail/Data/Library/Mail Downloads")], .mail, "Mail Downloads")

        // iOS backups (never pre-selected)
        for b in FS.children(lib.appendingPathComponent("Application Support/MobileSync/Backup")) {
            let info = NSDictionary(contentsOf: b.appendingPathComponent("Info.plist"))
            let device = info?["Device Name"] as? String ?? b.lastPathComponent
            let date = (info?["Last Backup Date"] as? Date).map { $0.formatted(date: .abbreviated, time: .omitted) }
            add([b], .iosBackups, device, safe: false, note: date.map { L("Backup terakhir {}", $0) })
        }

        // iOS firmware
        for d in ["Library/iTunes/iPhone Software Updates", "Library/iTunes/iPad Software Updates", "Library/Group Containers/K36BKF7T3D.group.com.apple.configurator/Library/Caches/Assets/TTU"] {
            for f in FS.children(home.appendingPathComponent(d)) { add([f], .iosUpdates, f.lastPathComponent) }
        }

        // Xcode leftovers
        add([lib.appendingPathComponent("Caches/com.apple.dt.Xcode")], .xcode, "Cache Xcode")
        for d in FS.children(lib.appendingPathComponent("Developer/Xcode/watchOS DeviceSupport")) { add([d], .xcode, "watchOS DeviceSupport · \(d.lastPathComponent)") }
        for d in FS.children(lib.appendingPathComponent("Developer/Xcode/Archives")) { add([d], .xcode, "Archive · \(d.lastPathComponent)", safe: false) }

        // Stale build folders + old installers
        out += staleBuildDirs()
        out += oldInstallers()

        return out.sorted { $0.size > $1.size }
    }

    /// node_modules and Rust `target` folders untouched for 30+ days, anywhere in the home folder.
    private static func staleBuildDirs() -> [DeepItem] {
        let cutoff = Date().addingTimeInterval(-30 * 86_400)
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey]
        guard let e = FS.fm.enumerator(at: FS.home, includingPropertiesForKeys: keys,
                                       options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                       errorHandler: { _, _ in true }) else { return [] }
        var out: [DeepItem] = []
        for case let u as URL in e {
            if u.path == FS.library.path { e.skipDescendants(); continue }
            guard (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let name = u.lastPathComponent
            let parent = u.deletingLastPathComponent()
            let isNode = name == "node_modules"
            let isRust = name == "target" && FS.exists(parent.appendingPathComponent("Cargo.toml"))
            guard isNode || isRust else { continue }
            e.skipDescendants()
            // Age of the project itself (its manifest), not of the build folder.
            let manifest = parent.appendingPathComponent(isNode ? "package.json" : "Cargo.toml")
            let modified = (try? manifest.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                ?? (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            guard modified < cutoff else { continue }
            let size = FS.size(of: u)
            guard size >= 20_000_000 else { continue }
            let days = Int(Date().timeIntervalSince(modified) / 86_400)
            out.append(DeepItem(name: "\(parent.lastPathComponent) · \(name)", urls: [u], size: size, group: .buildDirs,
                                safe: false, note: L("{} · tidak diubah {} hari", FS.pretty(parent), days)))
        }
        return out
    }

    private static func oldInstallers() -> [DeepItem] {
        let cutoff = Date().addingTimeInterval(-7 * 86_400)
        let exts: Set<String> = ["dmg", "pkg", "mpkg", "xip", "ipsw"]
        return FS.children(FS.home.appendingPathComponent("Downloads")).compactMap { f in
            guard exts.contains(f.pathExtension.lowercased()) else { return nil }
            let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            guard date < cutoff else { return nil }
            let size = FS.size(of: f)
            guard size >= 1_000_000 else { return nil }
            return DeepItem(name: f.lastPathComponent, urls: [f], size: size, group: .installers, safe: false,
                            note: L("Diunduh {}", date.formatted(.relative(presentation: .named))))
        }
    }

    private static func appName(forBundleID id: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
           let n = Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleName") as? String { return n }
        return id
    }
}


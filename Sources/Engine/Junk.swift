import Foundation

enum JunkKind: String, CaseIterable, Identifiable, Sendable {
    case userCache, logs, crashReports, savedState, xcode, devCache

    var id: String { rawValue }
    var title: String {
        switch self {
        case .userCache: "Cache aplikasi"
        case .logs: "Log aplikasi"
        case .crashReports: "Laporan crash"
        case .savedState: "Status jendela tersimpan"
        case .xcode: "Sampah Xcode"
        case .devCache: "Cache developer"
        }
    }
    var detail: String {
        switch self {
        case .userCache: "File sementara yang dibuat ulang otomatis oleh tiap aplikasi."
        case .logs: "Catatan aktivitas aplikasi yang sudah tidak diperlukan."
        case .crashReports: "Laporan crash lama di ~/Library/Logs/DiagnosticReports."
        case .savedState: "Posisi jendela lama dari aplikasi yang ditutup."
        case .xcode: "DerivedData, device support dan cache simulator."
        case .devCache: "Cache npm, pip, cargo, gradle dan bun."
        }
    }
    var icon: String {
        switch self {
        case .userCache: "shippingbox"
        case .logs: "doc.text"
        case .crashReports: "exclamationmark.triangle"
        case .savedState: "macwindow"
        case .xcode: "hammer"
        case .devCache: "terminal"
        }
    }
}

struct CleanItem: Identifiable, Hashable, Sendable {
    var id: String { urls.first?.path ?? name }
    let name: String
    let urls: [URL]
    let size: Int64
    let kind: JunkKind?
    var needsAdmin = false
}

enum JunkScanner {
    /// Cache folders we never touch (system-critical or our own).
    private static let protectedCachePrefixes = ["com.apple.", "CloudKit", "id.djie.clean", "FamilyCircle", "familycircled"]

    static func scan() -> [CleanItem] {
        var out: [CleanItem] = []
        let lib = FS.library

        func add(_ url: URL, _ kind: JunkKind, name: String? = nil) {
            let s = FS.size(of: url)
            if s > 0 { out.append(CleanItem(name: name ?? url.lastPathComponent, urls: [url], size: s, kind: kind)) }
        }

        for c in FS.children(lib.appendingPathComponent("Caches"))
        where !protectedCachePrefixes.contains(where: { c.lastPathComponent.hasPrefix($0) }) {
            add(c, .userCache)
        }

        for l in FS.children(lib.appendingPathComponent("Logs")) where l.lastPathComponent != "DiagnosticReports" {
            add(l, .logs)
        }

        let reports = FS.children(lib.appendingPathComponent("Logs/DiagnosticReports"))
        if !reports.isEmpty {
            let s = reports.reduce(Int64(0)) { $0 + FS.size(of: $1) }
            if s > 0 { out.append(CleanItem(name: "\(reports.count) laporan crash", urls: reports, size: s, kind: .crashReports)) }
        }

        for s in FS.children(lib.appendingPathComponent("Saved Application State")) { add(s, .savedState) }

        let dev = lib.appendingPathComponent("Developer")
        for d in FS.children(dev.appendingPathComponent("Xcode/DerivedData")) {
            add(d, .xcode, name: "DerivedData · " + d.lastPathComponent.components(separatedBy: "-").first!)
        }
        for d in FS.children(dev.appendingPathComponent("Xcode/iOS DeviceSupport")) {
            add(d, .xcode, name: "iOS DeviceSupport · " + d.lastPathComponent)
        }
        add(dev.appendingPathComponent("CoreSimulator/Caches"), .xcode, name: "Cache simulator")

        let h = FS.home
        let devCaches: [(String, String)] = [
            (".npm/_cacache", "npm"), (".npm/_npx", "npx"), (".npm/_logs", "log npm"),(".cache/pip", "pip"), (".cargo/registry/cache", "Cargo"),
            (".gradle/caches", "Gradle"), (".bun/install/cache", "Bun"), (".cache/yarn", "Yarn"),
        ]
        for (p, n) in devCaches { add(h.appendingPathComponent(p), .devCache, name: "Cache " + n) }

        return out.sorted { $0.size > $1.size }
    }
}

enum Cleaner {
    struct Result: Sendable { var freed: Int64 = 0; var failed: [String] = []; var deniedApp = false; var denied = false }

    /// Moves everything to the Trash (recoverable). Nothing is deleted permanently here.
    static func trash(_ items: [CleanItem]) -> Result {
        var r = Result()
        for item in items {
            var ok = true
            for u in item.urls where FS.exists(u) {
                do { try FS.fm.trashItem(at: u, resultingItemURL: nil) }
                catch {
                    ok = false; r.failed.append(FS.pretty(u))
                    let ns = error as NSError
                    let perm = ns.code == NSFileWriteNoPermissionError || ns.code == NSFileReadNoPermissionError
                        || (ns.underlyingErrors.first as NSError?)?.code == Int(EPERM)
                        || (ns.underlyingErrors.first as NSError?)?.code == Int(EACCES)
                    if perm { r.denied = true; if u.pathExtension == "app" { r.deniedApp = true } }
                }
            }
            if ok { r.freed += item.size }
        }
        return r
    }
}

import Foundation

enum JunkKind: String, CaseIterable, Identifiable, Sendable {
    case userCache, logs, crashReports, savedState, xcode, devCache

    var id: String { rawValue }
    var title: String {
        switch self {
        case .userCache: L("Cache aplikasi")
        case .logs: L("Log aplikasi")
        case .crashReports: L("Laporan crash")
        case .savedState: L("Status jendela tersimpan")
        case .xcode: L("Sampah Xcode")
        case .devCache: L("Cache developer")
        }
    }
    var detail: String {
        switch self {
        case .userCache: L("File sementara yang dibuat ulang otomatis oleh tiap aplikasi.")
        case .logs: L("Catatan aktivitas aplikasi yang sudah tidak diperlukan.")
        case .crashReports: L("Laporan crash lama di ~/Library/Logs/DiagnosticReports.")
        case .savedState: L("Posisi jendela lama dari aplikasi yang ditutup.")
        case .xcode: L("DerivedData, device support dan cache simulator.")
        case .devCache: L("Cache npm, pip, cargo, gradle dan bun.")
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
            if s > 0 { out.append(CleanItem(name: L("{} laporan crash", reports.count), urls: reports, size: s, kind: .crashReports)) }
        }

        for s in FS.children(lib.appendingPathComponent("Saved Application State")) { add(s, .savedState) }

        let dev = lib.appendingPathComponent("Developer")
        for d in FS.children(dev.appendingPathComponent("Xcode/DerivedData")) {
            add(d, .xcode, name: L("DerivedData · ") + d.lastPathComponent.components(separatedBy: "-").first!)
        }
        for d in FS.children(dev.appendingPathComponent("Xcode/iOS DeviceSupport")) {
            add(d, .xcode, name: L("iOS DeviceSupport · ") + d.lastPathComponent)
        }
        add(dev.appendingPathComponent("CoreSimulator/Caches"), .xcode, name: "Cache simulator")

        let h = FS.home
        let devCaches: [(String, String)] = [
            (".npm/_cacache", "npm"), (".npm/_npx", "npx"), (".npm/_logs", L("log npm")),(".cache/pip", "pip"), (".cargo/registry/cache", L("Cargo")),
            (".gradle/caches", L("Gradle")), (".bun/install/cache", L("Bun")), (".cache/yarn", L("Yarn")),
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

import Foundation
import CoreServices

struct AppInfo: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String?
    let version: String?
    let size: Int64
    let sign: SignStatus
    var lastUsed: Date? = nil
}

enum AppScanner {
    static func scan() -> [AppInfo] {
        let roots = [URL(fileURLWithPath: "/Applications"), FS.home.appendingPathComponent("Applications")]
        var urls: [URL] = []
        for r in roots {
            for c in FS.children(r) {
                if c.pathExtension == "app" { urls.append(c) }
                else if c.hasDirectoryPath || (try? c.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    urls += FS.children(c).filter { $0.pathExtension == "app" } // e.g. /Applications/Utilities-like folders
                }
            }
        }
        let own = Bundle.main.bundleURL.standardizedFileURL.path
        return urls.filter { $0.standardizedFileURL.path != own }.map { u in
            let b = Bundle(url: u)
            let name = (b?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (b?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? u.deletingPathExtension().lastPathComponent
            return AppInfo(url: u, name: name, bundleID: b?.bundleIdentifier,
                           version: b?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                           size: FS.size(of: u), sign: SignStatus.of(u),
                           lastUsed: MDItemCreateWithURL(nil, u as CFURL).flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date })
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Files an app leaves behind in Library folders, matched by bundle ID (or exact app name).
    static func leftovers(for app: AppInfo) -> [CleanItem] {
        let lib = FS.library
        let userDirs = ["Application Support", "Caches", "Preferences", "Containers", "Group Containers", "Logs",
                        "Saved Application State", "HTTPStorages", "WebKit", "Cookies", "LaunchAgents", "Application Scripts"]
        let systemDirs = ["/Library/LaunchAgents", "/Library/LaunchDaemons", "/Library/PrivilegedHelperTools",
                          "/Library/Application Support", "/Library/Preferences"]
        let bid = app.bundleID?.lowercased()
        let appName = app.url.deletingPathExtension().lastPathComponent.lowercased()

        func matches(_ u: URL) -> Bool {
            let n = u.lastPathComponent.lowercased()
            if let bid, bid.count > 3, n.contains(bid) { return true }
            let base = (n as NSString).deletingPathExtension
            return base == appName || base == app.name.lowercased()
        }

        var out: [CleanItem] = []
        for d in userDirs {
            for c in FS.children(lib.appendingPathComponent(d), hidden: true) where matches(c) {
                out.append(CleanItem(name: d + " · " + c.lastPathComponent, urls: [c], size: FS.size(of: c), kind: nil))
            }
        }
        for d in systemDirs {
            for c in FS.children(URL(fileURLWithPath: d), hidden: true) where matches(c) {
                out.append(CleanItem(name: d + " · " + c.lastPathComponent, urls: [c], size: FS.size(of: c), kind: nil,
                                     needsAdmin: !FS.fm.isDeletableFile(atPath: c.path)))
            }
        }
        return out
    }
}

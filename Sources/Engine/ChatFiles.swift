import Foundation
import SQLite3

/// Media & files that chat apps keep on disk (photos, videos, voice notes, documents).
enum ChatApp: String, CaseIterable, Identifiable, Sendable {
    case whatsapp, whatsappBusiness, telegram, messages, signal, zoom

    var id: String { rawValue }
    var name: String {
        switch self {
        case .whatsapp: L("WhatsApp")
        case .whatsappBusiness: L("WhatsApp Business")
        case .telegram: L("Telegram")
        case .messages: L("Pesan (iMessage)")
        case .signal: L("Signal")
        case .zoom: L("Rekaman Zoom")
        }
    }
    var bundleID: String {
        switch self {
        case .whatsapp: "net.whatsapp.WhatsApp"
        case .whatsappBusiness: "net.whatsapp.WhatsAppSMB"
        case .telegram: "ru.keepcoder.Telegram"
        case .messages: "com.apple.MobileSMS"
        case .signal: "org.whispersystems.signal-desktop"
        case .zoom: "us.zoom.xos"
        }
    }
    /// Folders whose first path component under the root is the chat.
    var roots: [URL] {
        let lib = FS.library, home = FS.home
        switch self {
        case .whatsapp: return [lib.appendingPathComponent("Group Containers/group.net.whatsapp.WhatsApp.shared/Message/Media")]
        case .whatsappBusiness: return [lib.appendingPathComponent("Group Containers/group.net.whatsapp.WhatsAppSMB.shared/Message/Media")]
        case .telegram:
            var r = [home.appendingPathComponent("Downloads/Telegram Desktop"),
                     lib.appendingPathComponent("Application Support/Telegram Desktop/tdata/user_data")]
            let gc = lib.appendingPathComponent("Group Containers/6N38VWS5BX.ru.keepcoder.Telegram")
            for v in FS.children(gc) { for a in FS.children(v) where a.lastPathComponent.hasPrefix("account-") {
                r.append(a.appendingPathComponent("postbox/media"))
            } }
            return r
        case .messages: return [lib.appendingPathComponent("Messages/Attachments")]
        case .signal: return [lib.appendingPathComponent("Application Support/Signal/attachments.noindex")]
        case .zoom: return [home.appendingPathComponent("Documents/Zoom")]
        }
    }
    /// Extra folders shown as one named group (app caches). WhatsApp rebuilds these when needed.
    var labeledRoots: [(URL, String)] {
        let lib = FS.library
        switch self {
        case .whatsapp:
            return [(lib.appendingPathComponent("Containers/net.whatsapp.WhatsApp/Data/Library/Caches"), ChatScanner.cacheName),
                    (lib.appendingPathComponent("Group Containers/group.net.whatsapp.WhatsApp.shared/Library/Caches"), ChatScanner.cacheName)]
        case .whatsappBusiness:
            return [(lib.appendingPathComponent("Containers/net.whatsapp.WhatsAppSMB/Data/Library/Caches"), ChatScanner.cacheName),
                    (lib.appendingPathComponent("Group Containers/group.net.whatsapp.WhatsAppSMB.shared/Library/Caches"), ChatScanner.cacheName)]
        default: return []
        }
    }
    var groupsByChat: Bool { self == .whatsapp || self == .whatsappBusiness || self == .zoom }
    var dbPath: URL? {
        switch self {
        case .whatsapp: FS.library.appendingPathComponent("Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite")
        case .whatsappBusiness: FS.library.appendingPathComponent("Group Containers/group.net.whatsapp.WhatsAppSMB.shared/ChatStorage.sqlite")
        default: nil
        }
    }
}

enum MediaType: String, CaseIterable, Identifiable, Sendable {
    case photo, video, audio, document, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .photo: L("Foto")
        case .video: L("Video")
        case .audio: L("Suara")
        case .document: L("Dokumen")
        case .other: L("Lainnya")
        }
    }
    var icon: String {
        switch self {
        case .photo: "photo.fill"
        case .video: "video.fill"
        case .audio: "waveform"
        case .document: "doc.fill"
        case .other: "shippingbox.fill"
        }
    }
    static func of(_ ext: String) -> MediaType {
        switch ext.lowercased() {
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "tiff", "bmp": .photo
        case "mp4", "mov", "m4v", "avi", "mkv", "3gp", "webm": .video
        case "opus", "ogg", "m4a", "mp3", "aac", "wav", "caf", "amr": .audio
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "csv", "zip", "rar", "apk", "key", "pages", "numbers", "rtf": .document
        default: .other
        }
    }
}

struct ChatFile: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let date: Date
    let type: MediaType
    let chat: String
}

enum ChatScanner {
    static func installed(_ app: ChatApp) -> Bool { app.roots.contains { FS.exists($0) } }
    /// Media from WhatsApp Status (stories) lives in the "status@broadcast" chat folder.
    static var statusName: String { L("Status (story)") }
    static var cacheName: String { L("Cache WhatsApp") }
    static func isSpecial(_ chat: String) -> Bool { chat == statusName || chat == cacheName }

    static func scan(_ app: ChatApp) -> [ChatFile] {
        let names = chatNames(app)
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentModificationDateKey]
        var out: [ChatFile] = []
        let all: [(URL, String?)] = app.roots.map { ($0, nil) } + app.labeledRoots.map { ($0.0, Optional($0.1)) }
        for (root, label) in all where FS.exists(root) {
            guard let e = FS.fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles],
                                           errorHandler: { _, _ in true }) else { continue }
            let rootCount = root.pathComponents.count
            for case let u as URL in e {
                guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
                if u.pathExtension == "thumb" { continue }
                let size = Int64(v.totalFileAllocatedSize ?? 0)
                guard size > 0 else { continue }
                var chat = label ?? app.name
                if label == nil, app.groupsByChat, u.pathComponents.count > rootCount + 1 {
                    let key = u.pathComponents[rootCount]
                    chat = key.hasPrefix("status@") ? statusName : (names[key] ?? prettyJID(key))
                }
                out.append(ChatFile(url: u, size: size, date: v.contentModificationDate ?? .distantPast,
                                    type: MediaType.of(u.pathExtension), chat: chat))
            }
        }
        return out.sorted { $0.date > $1.date }
    }

    /// WhatsApp keeps media in folders named after the chat JID; its own database maps JIDs to names.
    /// Opened read-only and immutable, so WhatsApp's data is never touched.
    static func chatNames(_ app: ChatApp) -> [String: String] {
        guard let path = app.dbPath, FS.exists(path) else { return [:] }
        var db: OpaquePointer?
        let uri = "file:\(path.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path.path)?immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else { sqlite3_close(db); return [:] }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT ZCONTACTJID, ZPARTNERNAME FROM ZWACHATSESSION", -1, &stmt, nil) == SQLITE_OK else { return [:] }
        defer { sqlite3_finalize(stmt) }
        var map: [String: String] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let j = sqlite3_column_text(stmt, 0) else { continue }
            let jid = String(cString: j)
            if let n = sqlite3_column_text(stmt, 1) { map[jid] = String(cString: n) }
        }
        return map
    }

    static func prettyJID(_ jid: String) -> String {
        let num = jid.components(separatedBy: "@").first ?? jid
        if jid.hasSuffix("@g.us") { return "Grup \(num.prefix(8))…" }
        return num.allSatisfy(\.isNumber) ? "+\(num)" : num
    }
}

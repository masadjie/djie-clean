import CryptoKit
import Foundation

struct FileItem: Identifiable, Hashable, Sendable {
    let url: URL
    let size: Int64
    let date: Date
    var id: String { url.path }
}

struct FileGroup: Identifiable, Sendable {
    var files: [FileItem]   // oldest first; that one is kept
    var id: String { files[0].id }
    var reclaim: Int64 { files.dropFirst().reduce(0) { $0 + $1.size } }
}

struct FolderScan: Sendable {
    var root: URL
    var files: [FileItem] = []        // largest first
    var duplicates: [FileGroup] = []
    var cloudOnly = 0
    var bytes: Int64 { files.reduce(0) { $0 + $1.size } }
}

/// iOS only lets an app read folders the user picks in Files. The permission is remembered as a bookmark.
enum Folders {
    private static let key = "folder.bookmark"

    static func remember(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        UserDefaults.standard.set(try? url.bookmarkData(), forKey: key)
    }

    static func remembered() -> URL? {
        guard let d = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: d, bookmarkDataIsStale: &stale)
    }

    static func scan(_ root: URL, progress: @escaping @Sendable (String) -> Void) throws -> FolderScan {
        let ok = root.startAccessingSecurityScopedResource()
        defer { if ok { root.stopAccessingSecurityScopedResource() } }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey]
        var out = FolderScan(root: root)
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles],
                                                     errorHandler: { _, _ in true }) else { throw CocoaError(.fileReadNoPermission) }
        for case let u as URL in e {
            try Task.checkCancellation()
            guard let v = try? u.resourceValues(forKeys: keys), v.isRegularFile == true, let size = v.fileSize, size > 0 else { continue }
            if (v.totalFileAllocatedSize ?? size) == 0 { out.cloudOnly += 1; continue }   // only in the cloud: takes no space here
            out.files.append(FileItem(url: u, size: Int64(size), date: v.contentModificationDate ?? .distantPast))
            if out.files.count % 200 == 0 { progress(L("{} file dibaca", out.files.count)) }
        }
        out.files.sort { $0.size > $1.size }

        progress(L("Membandingkan isi file…"))
        for same in Dictionary(grouping: out.files, by: \.size).values where same.count > 1 {
            var byHash: [String: [FileItem]] = [:]
            for f in same { try Task.checkCancellation(); if let h = sha256(f.url) { byHash[h, default: []].append(f) } }
            out.duplicates += byHash.values.filter { $0.count > 1 }.map { FileGroup(files: $0.sorted { ($0.date, $0.id) < ($1.date, $1.id) }) }
        }
        out.duplicates.sort { ($0.reclaim, $0.id) > ($1.reclaim, $1.id) }
        return out
    }

    private static func sha256(_ u: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        var sha = SHA256()
        do { while let d = try h.read(upToCount: 1 << 20), !d.isEmpty { sha.update(data: d) } } catch { return nil }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Returns the files that are really gone.
    static func delete(_ files: [FileItem], in root: URL) -> [FileItem] {
        let ok = root.startAccessingSecurityScopedResource()
        defer { if ok { root.stopAccessingSecurityScopedResource() } }
        return files.filter { f in
            // trashItem coordinates its own access; wrapping it in a coordinator deadlocks.
            if (try? FileManager.default.trashItem(at: f.url, resultingItemURL: nil)) != nil { return true }
            var gone = false
            NSFileCoordinator().coordinate(writingItemAt: f.url, options: .forDeleting, error: nil) { u in
                gone = (try? FileManager.default.removeItem(at: u)) != nil
            }
            return gone
        }
    }
}

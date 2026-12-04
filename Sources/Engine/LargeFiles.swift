import Foundation

struct LargeFile: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let lastUsed: Date?
    var kindLabel: String {
        switch url.pathExtension.lowercased() {
        case "mov", "mp4", "mkv", "avi", "m4v": L("Video")
        case "dmg", "iso", "pkg": L("Installer")
        case "zip", "rar", "7z", "gz", "tar", "xz": L("Arsip")
        case "jpg", "jpeg", "png", "heic", "psd", "tiff": L("Gambar")
        case "mp3", "wav", "aiff", "flac", "m4a": L("Audio")
        case "pdf", "docx", "pptx", "xlsx", "key": L("Dokumen")
        default: L("Lainnya")
        }
    }
}

enum LargeFileScanner {
    /// Scans the home folder (except ~/Library and hidden folders) for files above `minBytes`.
    static func scan(minBytes: Int64, limit: Int = 500) -> [LargeFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentAccessDateKey, .isDirectoryKey]
        let skip: Set<String> = [FS.library.path, FS.home.appendingPathComponent(".Trash").path]
        guard let e = FS.fm.enumerator(at: FS.home, includingPropertiesForKeys: keys,
                                       options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                       errorHandler: { _, _ in true }) else { return [] }
        var out: [LargeFile] = []
        for case let u as URL in e {
            if skip.contains(u.path) { e.skipDescendants(); continue }
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            let s = Int64(v.totalFileAllocatedSize ?? 0)
            if s >= minBytes { out.append(LargeFile(url: u, size: s, lastUsed: v.contentAccessDate)) }
        }
        return Array(out.sorted { $0.size > $1.size }.prefix(limit))
    }
}

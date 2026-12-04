import SwiftUI
import CryptoKit

struct DupGroup: Identifiable, Hashable, Sendable {
    var id: String { hash }
    let hash: String
    let size: Int64           // size of one copy
    let files: [URL]          // newest first
    var wasted: Int64 { size * Int64(files.count - 1) }
}

enum DuplicateScanner {
    /// Size → first 64 KB hash → full SHA-256, so only real duplicates survive.
    static func scan(root: URL, minSize: Int64, progress: @Sendable (String) -> Void) -> [DupGroup] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey]
        guard let e = FS.fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                       errorHandler: { _, _ in true }) else { return [] }
        var bySize: [Int64: [URL]] = [:]
        var n = 0
        for case let u as URL in e {
            if u.path.hasPrefix(FS.library.path) { e.skipDescendants(); continue }
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, v.isSymbolicLink != true else { continue }
            let s = Int64(v.fileSize ?? 0)
            guard s >= minSize else { continue }
            bySize[s, default: []].append(u)
            n += 1
            if n % 500 == 0 { progress(L("{} file diperiksa…", n)) }
        }
        var groups: [DupGroup] = []
        let candidates = bySize.filter { $0.value.count > 1 }
        var done = 0
        for (size, urls) in candidates {
            done += 1
            if done % 20 == 0 { progress(L("Membandingkan isi… {}/{}", done, candidates.count)) }
            let byHead = Dictionary(grouping: urls) { hash($0, limit: 65_536) ?? UUID().uuidString }
            for (_, same) in byHead where same.count > 1 {
                let byFull = Dictionary(grouping: same) { hash($0, limit: nil) ?? UUID().uuidString }
                for (h, files) in byFull where files.count > 1 {
                    let sorted = files.sorted {
                        let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                        let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                        return a > b
                    }
                    groups.append(DupGroup(hash: h, size: size, files: sorted))
                }
            }
        }
        return groups.sorted { $0.wasted > $1.wasted }
    }

    private static func hash(_ url: URL, limit: Int?) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        var h = SHA256()
        var read = 0
        while true {
            let chunk = (try? fh.read(upToCount: 1 << 20)) ?? nil
            guard let chunk, !chunk.isEmpty else { break }
            h.update(data: chunk)
            read += chunk.count
            if let limit, read >= limit { break }
        }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

@MainActor
final class DuplicatesModel: ObservableObject {
    static let shared = DuplicatesModel()
    @Published var root = FS.home
    @Published var minMB = 1
    @Published var groups: [DupGroup] = []
    @Published var scanning = false
    @Published var scanned = false
    @Published var status = ""
    @Published var selection: Set<String> = []

    func scan() async {
        scanning = true; status = L("Mengumpulkan file…")
        let root = root, min = Int64(minMB) * 1_000_000
        let r = await Task.detached {
            DuplicateScanner.scan(root: root, minSize: min) { s in Task { @MainActor in DuplicatesModel.shared.status = s } }
        }.value
        withAnimation(.spring) {
            groups = r
            // keep the newest copy, select the rest
            selection = Set(r.flatMap { $0.files.dropFirst().map(\.path) })
            scanning = false; scanned = true
        }
    }
    var selectedSize: Int64 {
        groups.reduce(0) { acc, g in acc + Int64(g.files.filter { selection.contains($0.path) }.count) * g.size }
    }
}

struct DuplicatesView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = DuplicatesModel.shared
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !m.scanned || m.scanning {
                Hero(module: .duplicates, title: m.scanning ? L("Mencari kembaran…") : L("File Duplikat"),
                     subtitle: m.scanning ? m.status : L("Temukan file yang isinya persis sama (dicek byte demi byte), simpan satu, buang sisanya."),
                     busy: m.scanning)
                HStack(spacing: 10) {
                    Spacer()
                    PillButton(title: FS.pretty(m.root), icon: "folder") {
                        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false
                        if p.runModal() == .OK, let u = p.url { m.root = u }
                    }
                    Picker("", selection: $m.minMB) { Text(L("≥ 1 MB")).tag(1); Text(L("≥ 10 MB")).tag(10); Text(L("≥ 100 MB")).tag(100) }
                        .labelsHidden().frame(width: 100)
                    Spacer()
                }
                HStack { Spacer(); RoundActionButton(title: L("Pindai"), busy: m.scanning) { Task { await m.scan() } }; Spacer() }
            } else if m.groups.isEmpty {
                Hero(module: .duplicates, title: L("Tidak ada duplikat"), subtitle: L("Semua file di {} unik.", FS.pretty(m.root)), done: true)
                HStack { Spacer(); RoundActionButton(title: L("Pindai")) { Task { await m.scan() } }; Spacer() }
            } else {
                ModuleHeader(module: .duplicates,
                             subtitle: L("{} kelompok · {} terbuang", m.groups.count, m.groups.reduce(Int64(0)) { $0 + $1.wasted }.bytes)) {
                    PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await m.scan() } }
                }
                let copies = m.groups.flatMap { $0.files.dropFirst().map(\.path) }
                SelectionBar(total: copies.count, selected: m.selection.count, size: m.selectedSize.bytes,
                             all: { m.selection = Set(copies) }, none: { m.selection = [] },
                             quick: [(L("Simpan yang terbaru"), { m.selection = Set(copies) })])
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(m.groups.enumerated()), id: \.element.id) { i, g in
                            group(g).staggerIn(min(i, 10))
                        }
                    }
                    .padding(.bottom, 4)
                }
                HStack { Spacer()
                    RoundActionButton(title: L("Hapus"), disabled: m.selection.isEmpty,
                                      caption: L("{} salinan · {}", m.selection.count, m.selectedSize.bytes)) { confirm = true }
                    Spacer() }
            }
        }
        .confirmationDialog(L("Pindahkan {} salinan ke Trash?", m.selection.count), isPresented: $confirm) {
            Button(L("Pindahkan ke Trash"), role: .destructive) {
                let items = m.groups.flatMap { g in g.files.filter { m.selection.contains($0.path) }
                    .map { CleanItem(name: $0.lastPathComponent, urls: [$0], size: g.size, kind: nil) } }
                Task {
                    let r = await Task.detached { Cleaner.trash(items) }.value
                    state.toast = L("{} dipindahkan ke Trash.", r.freed.bytes)
                    state.freedThisSession += r.freed
                    if r.failed.isEmpty { state.celebrate += 1 }
                    await m.scan()
                }
            }
        } message: { Text(L("Satu salinan di tiap kelompok selalu disimpan. Masih bisa dikembalikan dari Trash.")) }
    }

    private func group(_ g: DupGroup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(nsImage: IconCache.icon(g.files[0].path)).resizable().frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(g.files[0].lastPathComponent).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(L("{} salinan · {} per file", g.files.count, g.size.bytes)).font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Text("\(g.wasted.bytes) terbuang").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Theme.amber)
            }
            ForEach(Array(g.files.enumerated()), id: \.offset) { i, u in
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(
                        get: { m.selection.contains(u.path) },
                        set: { on in
                            if on {
                                // never allow selecting every copy
                                let others = g.files.filter { $0 != u }
                                if others.allSatisfy({ m.selection.contains($0.path) }) { return }
                                m.selection.insert(u.path)
                            } else { m.selection.remove(u.path) }
                        })).toggleStyle(.checkbox).labelsHidden()
                    Text(FS.pretty(u.deletingLastPathComponent())).font(.caption).lineLimit(1).truncationMode(.middle)
                    if i == 0 { Text("terbaru").font(.system(size: 9, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 1).background(Theme.lime.opacity(0.3), in: Capsule()) }
                    Spacer()
                    Button { FS.reveal(u) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.borderless)
                }
                .padding(.leading, 34)
            }
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }
}

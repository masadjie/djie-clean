import SwiftUI
import UniformTypeIdentifiers

/// Permanently deletes files right away (no Trash), including locked ones.
/// On SSDs with APFS, overwriting a file does not reliably erase its old blocks, so Djie Clean does not
/// pretend to "shred" — it deletes immediately; FileVault keeps the leftover blocks encrypted.
enum Shredder {
    static func delete(_ urls: [URL]) -> (freed: Int64, failed: [URL], needAdmin: [URL]) {
        var freed: Int64 = 0, failed: [URL] = [], admin: [URL] = []
        for u in urls {
            let size = FS.size(of: u)
            if (try? FS.fm.removeItem(at: u)) != nil { freed += size; continue }
            _ = Shell.run("/usr/bin/chflags -R nouchg '\(u.path.replacingOccurrences(of: "'", with: "'\\''"))'; /bin/chmod -R u+rwX '\(u.path.replacingOccurrences(of: "'", with: "'\\''"))'")
            if (try? FS.fm.removeItem(at: u)) != nil { freed += size } else { admin.append(u) }
        }
        if !admin.isEmpty {
            let list = admin.map { "'\($0.path.replacingOccurrences(of: "'", with: "'\\''"))'" }.joined(separator: " ")
            let r = Shell.run("/bin/rm -rf \(list)", admin: true)
            for u in admin {
                if FS.exists(u) { failed.append(u) } else if r.ok { freed += 0 }
            }
        }
        return (freed, failed, admin)
    }
}

struct ShredderView: View {
    @EnvironmentObject var state: AppState
    @State private var files: [URL] = []
    @State private var sizes: [URL: Int64] = [:]
    @State private var targeted = false
    @State private var confirm = false
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModuleHeader(module: .shredder, subtitle: L("Hapus permanen tanpa lewat Trash, termasuk file yang terkunci atau \"sedang dipakai\"")) {
                if !files.isEmpty { PillButton(title: L("Kosongkan daftar"), icon: "xmark") { withAnimation { files = [] } } }
            }
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .foregroundStyle(.white.opacity(targeted ? 0.9 : 0.35))
                    .background(Color.white.opacity(targeted ? 0.12 : 0.04), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                if files.isEmpty {
                    VStack(spacing: 14) {
                        Illustration(module: .shredder, size: 120, working: targeted)
                        Text(L("Seret file atau folder ke sini")).font(.system(size: 20, weight: .bold, design: .rounded))
                        PillButton(title: L("Pilih file…"), icon: "plus") { pick() }
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(files, id: \.self) { u in
                                HStack(spacing: 10) {
                                    Image(nsImage: IconCache.icon(u.path)).resizable().frame(width: 24, height: 24)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(u.lastPathComponent).lineLimit(1)
                                        Text(FS.pretty(u.deletingLastPathComponent())).font(.caption).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                                    }
                                    Spacer()
                                    Text((sizes[u] ?? 0).bytes).font(.callout).monospacedDigit().foregroundStyle(.white.opacity(0.75))
                                    Button { withAnimation { files.removeAll { $0 == u } } } label: { Image(systemName: "xmark.circle.fill") }
                                        .buttonStyle(.borderless)
                                }
                                .padding(10)
                                .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
                                .transition(.scale.combined(with: .opacity))
                            }
                            PillButton(title: L("Tambah file…"), icon: "plus") { pick() }.padding(.top, 6)
                        }
                        .padding(14)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                for p in providers {
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        if let url { Task { @MainActor in add([url]) } }
                    }
                }
                return true
            }
            Label(L("Di SSD, file yang dihapus permanen tidak bisa dipulihkan dari Trash. Nyalakan FileVault supaya sisa datanya tetap terenkripsi."),
                  systemImage: "info.circle").font(.caption).foregroundStyle(.white.opacity(0.65))
            HStack { Spacer()
                RoundActionButton(title: L("Hapus"), busy: working, disabled: files.isEmpty,
                                  caption: files.isEmpty ? nil : L("{} item · {}", files.count, files.reduce(Int64(0)) { $0 + (sizes[$1] ?? 0) }.bytes)) { confirm = true }
                Spacer() }
        }
        .confirmationDialog(L("Hapus {} item secara PERMANEN?", files.count), isPresented: $confirm) {
            Button(L("Hapus permanen"), role: .destructive) {
                working = true
                let list = files
                Task {
                    let r = await Task.detached { Shredder.delete(list) }.value
                    state.freedThisSession += r.freed
                    state.toast = r.failed.isEmpty ? L("{} item dihapus permanen.", list.count) : L("{} item gagal dihapus.", r.failed.count)
                    if r.failed.isEmpty { state.celebrate += 1 }
                    withAnimation { files = r.failed }
                    working = false
                }
            }
        } message: { Text(L("Tidak lewat Trash dan tidak bisa dikembalikan.")) }
    }

    private func pick() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = true; p.allowsMultipleSelection = true
        if p.runModal() == .OK { add(p.urls) }
    }
    private func add(_ urls: [URL]) {
        let protected = ["/System", "/usr", "/bin", "/sbin", "/Library/Apple"]
        let ok = urls.filter { u in !protected.contains { u.path.hasPrefix($0) } && u.path != FS.home.path && u.path != "/" }
        withAnimation(.spring) { for u in ok where !files.contains(u) { files.append(u) } }
        for u in ok where sizes[u] == nil {
            Task { let s = await Task.detached { FS.size(of: u) }.value; sizes[u] = s }
        }
    }
}

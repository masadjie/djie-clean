import SwiftUI

@MainActor
final class FolderModel: ObservableObject {
    @Published var scan: FolderScan?
    @Published var busy = false
    @Published var status = ""
    @Published var error: String?
    private var task: Task<Void, Never>?
    let remembered = Folders.remembered()

    func start(_ url: URL) {
        Folders.remember(url)
        busy = true; error = nil; status = L("Membaca folder…")
        task?.cancel()
        task = Task {
            let work = Task.detached(priority: .userInitiated) {
                try Folders.scan(url) { s in Task { @MainActor in self.status = s } }
            }
            do {
                let r = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
                withAnimation(.snappy) { scan = r }
            } catch is CancellationError {} catch { self.error = L("Folder ini tidak bisa dibaca.") }
            busy = false
        }
    }
    func cancel() { task?.cancel() }

    func delete(_ files: [FileItem]) async -> [FileItem] {
        guard let root = scan?.root else { return [] }
        let gone = await Task.detached { Folders.delete(files, in: root) }.value
        let ids = Set(gone.map(\.id))
        withAnimation(.snappy) {
            scan?.files.removeAll { ids.contains($0.id) }
            scan?.duplicates = (scan?.duplicates ?? []).compactMap { g in
                let left = g.files.filter { !ids.contains($0.id) }
                return left.count > 1 ? FileGroup(files: left) : nil
            }
        }
        return gone
    }
}

/// Large files, duplicate files and the space map share one folder scan.
struct FolderView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var folder: FolderModel
    let tool: Tool
    @State private var picking = false
    @State private var confirming = false
    @State private var selection: Set<String> = []

    var body: some View {
        content.toolScreen(tool)
            .toolbar { if folder.scan != nil, !folder.busy { Button { picking = true } label: { Image(systemName: "folder.badge.plus") }.accessibilityLabel(L("Pilih folder lain")) } }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { r in
                if case .success(let u) = r { selection = []; folder.start(u) }
            }
            .alert(L("Hapus {} file?", picked.count), isPresented: $confirming) {
                Button(L("Hapus"), role: .destructive) { remove() }
                Button(L("Batal"), role: .cancel) {}
            } message: { Text(L("File dipindahkan ke Baru Dihapus di app File kalau lokasinya mendukung. Kalau tidak, file langsung terhapus permanen.")) }
    }

    private var picked: [FileItem] { (folder.scan?.files ?? []).filter { selection.contains($0.id) } }

    private func remove() {
        let files = picked
        Task {
            let gone = await folder.delete(files), bytes = gone.reduce(Int64(0)) { $0 + $1.size }
            selection.subtract(gone.map(\.id)); model.count(bytes)
            model.say(gone.count == files.count ? L("{} file dihapus ({}).", gone.count, bytes.bytes) : L("{} file dihapus, {} gagal.", gone.count, files.count - gone.count))
        }
    }

    @ViewBuilder private var content: some View {
        if folder.busy {
            VStack(spacing: 18) {
                ProgressView().controlSize(.large)
                Text(folder.status).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
                Button(L("Batal")) { folder.cancel() }.font(.headline).frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let s = folder.scan {
            switch tool {
            case .spaceMap: SpaceMap(scan: s)
            case .fileDuplicates: duplicates(s)
            default: large(s)
            }
        } else {
            Notice(tool: tool, title: tool.title, text: folder.error ?? L("iOS hanya mengizinkan app membaca folder yang kamu pilih, misalnya Unduhan, Di iPhone Saya, atau iCloud Drive.")) {
                VStack(spacing: 12) {
                    if let r = folder.remembered { WideButton(title: L("Pindai lagi {}", r.lastPathComponent), icon: "arrow.clockwise") { folder.start(r) } }
                    WideButton(title: L("Pilih folder"), icon: "folder.fill", tint: tool.accent) { picking = true }
                }
            }
        }
    }

    private func summary(_ s: FolderScan) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.root.lastPathComponent).font(.system(.title3, design: .rounded, weight: .bold))
            Text(L("{} file · {}", s.files.count, s.bytes.bytes) + (s.cloudOnly > 0 ? " · " + L("{} hanya di cloud", s.cloudOnly) : ""))
                .font(.subheadline).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func large(_ s: FolderScan) -> some View {
        if s.files.isEmpty { Notice(tool: tool, title: L("Folder kosong"), text: L("Tidak ada file yang tersimpan di iPhone di folder ini.")) {} } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    summary(s)
                    ForEach(s.files.prefix(200)) { fileRow($0) }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        }
    }

    @ViewBuilder private func duplicates(_ s: FolderScan) -> some View {
        if s.duplicates.isEmpty { Notice(tool: tool, title: L("Sudah bersih"), text: L("Tidak ada file dengan isi yang sama di {}.", s.root.lastPathComponent)) {} } else {
            ScrollView {
                LazyVStack(spacing: 16) {
                    summary(s)
                    ForEach(s.duplicates) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("{} file sama · {} bisa dilegakan", g.files.count, g.reclaim.bytes)).font(.subheadline.weight(.semibold))
                            ForEach(g.files) { f in fileRow(f, group: g) }
                        }
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
            .toolbar { Button(L("Pilih salinan")) { selection = Set(s.duplicates.flatMap { $0.files.dropFirst().map(\.id) }) } }
        }
    }

    private func fileRow(_ f: FileItem, group: FileGroup? = nil) -> some View {
        let on = selection.contains(f.id)
        return Button {
            if on { selection.remove(f.id) }
            else if let group, group.files.filter({ !selection.contains($0.id) }).count <= 1 { model.say(L("Sisakan minimal satu file di kelompok ini.")) }
            else { selection.insert(f.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "trash.circle.fill" : "circle").font(.title2).foregroundStyle(on ? Theme.coral : Theme.soft)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.url.lastPathComponent).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Text("\(f.url.deletingLastPathComponent().lastPathComponent) · \(f.date.medium)").font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(f.size.bytes).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            .panel(12).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityValue(on ? L("Akan dihapus") : L("Disimpan"))
    }

    private var bar: some View {
        WideButton(title: picked.isEmpty ? L("Pilih yang mau dihapus") : L("Hapus {} · {}", picked.count, picked.reduce(Int64(0)) { $0 + $1.size }.bytes),
                   icon: picked.isEmpty ? nil : "trash.fill", tint: picked.isEmpty ? .white : Theme.coral, disabled: picked.isEmpty) { confirming = true }
            .padding(.horizontal, 20).padding(.vertical, 12).background(.ultraThinMaterial)
    }
}

/// Drill down into the folders that take the most space.
private struct SpaceMap: View {
    let scan: FolderScan
    @State private var trail: [String] = []

    private struct Entry: Identifiable { let id: String; let bytes: Int64; let folder: Bool }

    private var entries: [Entry] {
        let base = scan.root.standardizedFileURL.pathComponents.count + trail.count
        var sums: [String: (Int64, Bool)] = [:]
        for f in scan.files {
            let c = f.url.standardizedFileURL.pathComponents
            guard c.count > base, Array(c[(base - trail.count)..<base]) == trail else { continue }
            let old = sums[c[base]] ?? (0, false)
            sums[c[base]] = (old.0 + f.size, old.1 || c.count > base + 1)
        }
        return sums.map { Entry(id: $0.key, bytes: $0.value.0, folder: $0.value.1) }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }
    }

    var body: some View {
        let list = entries, total = max(list.reduce(Int64(0)) { $0 + $1.bytes }, 1), biggest = max(list.first?.bytes ?? 1, 1)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if !trail.isEmpty {
                        Button { withAnimation(.snappy) { _ = trail.removeLast() } } label: { Image(systemName: "arrow.up").font(.headline).frame(width: 44, height: 44) }
                            .accessibilityLabel(L("Naik satu folder"))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trail.last ?? scan.root.lastPathComponent).font(.system(.title3, design: .rounded, weight: .bold))
                        Text(total.bytes).font(.subheadline).foregroundStyle(Theme.soft)
                    }
                }
                .padding(.bottom, 6)
                if list.isEmpty { Text(L("Tidak ada file yang tersimpan di iPhone di folder ini.")).font(.subheadline).foregroundStyle(Theme.soft) }
                ForEach(list.prefix(100)) { e in
                    Button { withAnimation(.snappy) { trail.append(e.id) } } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: e.folder ? "folder.fill" : "doc.fill").foregroundStyle(Tool.spaceMap.accent)
                                Text(e.id).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(e.bytes.bytes).font(.subheadline).monospacedDigit()
                                if e.folder { Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.soft) }
                            }
                            GeometryReader { g in
                                Capsule().fill(Tool.spaceMap.accent).frame(width: max(4, g.size.width * Double(e.bytes) / Double(biggest)))
                            }
                            .frame(height: 6)
                        }
                        .panel(12).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).disabled(!e.folder)
                }
            }
            .padding(20)
        }
    }
}

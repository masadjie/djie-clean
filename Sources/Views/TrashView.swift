import SwiftUI

struct TrashEntry: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let date: Date?
}

@MainActor
final class TrashModel: ObservableObject {
    static let shared = TrashModel()
    @Published var entries: [TrashEntry] = []
    @Published var loading = false
    @Published var selection: Set<String> = []

    func load() async {
        loading = true
        let r = await Task.detached { () -> [TrashEntry] in
            (TrashBin.items() ?? []).map { u in
                TrashEntry(url: u, size: FS.size(of: u),
                           date: (try? u.resourceValues(forKeys: [.attributeModificationDateKey]).attributeModificationDate))
            }.sorted { $0.size > $1.size }
        }.value
        withAnimation(.spring) { entries = r; selection = selection.intersection(Set(r.map(\.id))); loading = false }
    }
}

struct TrashView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = TrashModel.shared
    @State private var confirmAll = false
    @State private var confirmSelected = false
    @State private var working = false
    @State private var range = RangeSelection()

    private var selectedSize: Int64 { m.entries.filter { m.selection.contains($0.id) }.reduce(0) { $0 + $1.size } }

    var body: some View {
        VStack(spacing: 14) {
            if state.trashEmptying {
                let p = state.trashProgress
                Hero(module: .trash, title: L("Mengosongkan… {}/{}", p.done, p.total),
                     subtitle: L("Menghapus isi Tempat Sampah secara permanen."), busy: true)
                ProgressView(value: Double(p.done), total: Double(max(p.total, 1))).tint(.white).frame(width: 320)
                RoundActionButton(title: L("Kosongkan"), busy: true) {}
            } else if state.trash == nil {
                Hero(module: .trash, title: L("Tidak bisa membaca Tempat Sampah"),
                     subtitle: L("macOS melindungi folder ini. Beri Djie Clean Akses Disk Penuh untuk membukanya."))
                PillButton(title: L("Beri izin"), icon: "lock.open") { state.showPermissions = true }
                RoundActionButton(title: L("Kosongkan"), disabled: true) {}
            } else if m.entries.isEmpty && !m.loading {
                Hero(module: .trash, title: L("Tempat Sampah kosong"), subtitle: L("Tidak ada yang perlu dikosongkan."), done: true)
            } else {
                ModuleHeader(module: .trash, subtitle: L("{} item · {}", m.entries.count, m.entries.reduce(Int64(0)) { $0 + $1.size }.bytes)) {
                    HStack(spacing: 8) {
                        PillButton(title: L("Buka di Finder"), icon: "folder") { NSWorkspace.shared.open(TrashBin.url) }
                        PillButton(title: L("Kosongkan semua"), icon: "trash") { confirmAll = true }
                    }
                }
                if !state.trashFailures.isEmpty { failures }
                SelectionBar(total: m.entries.count, selected: m.selection.count, size: selectedSize.bytes,
                             all: { m.selection = Set(m.entries.map(\.id)) }, none: { m.selection = [] },
                             invert: { m.selection = Set(m.entries.map(\.id)).subtracting(m.selection) })
                ScrollView {
                    let ids = m.entries.map(\.id)
                    LazyVStack(spacing: 6) {
                        ForEach(Array(m.entries.enumerated()), id: \.element.id) { i, e in
                            row(e) { withAnimation(.spring(response: 0.3)) { range.click(i, ids: ids, selection: &m.selection) } }
                                .staggerIn(min(i, 12))
                        }
                        if m.loading { ProgressView().padding() }
                    }
                    .padding(.bottom, 4)
                }
                RoundActionButton(title: L("Hapus"), busy: working, disabled: m.selection.isEmpty,
                                  caption: m.selection.isEmpty ? L("Pilih item untuk dihapus permanen") : L("{} item · {}", m.selection.count, selectedSize.bytes)) {
                    confirmSelected = true
                }
            }
        }
        .task { await state.refreshStats(); await m.load() }
        .confirmationDialog(L("Kosongkan Tempat Sampah secara permanen?"), isPresented: $confirmAll) {
            Button(L("Kosongkan"), role: .destructive) { Task { await state.emptyTrash(); await m.load() } }
        } message: {
            Text(L("{} item ({}) akan dihapus selamanya dan tidak bisa dikembalikan.", state.trash?.count ?? 0, state.trash?.bytes.bytes ?? ""))
        }
        .confirmationDialog(L("Hapus {} item secara permanen?", m.selection.count), isPresented: $confirmSelected) {
            Button(L("Hapus permanen"), role: .destructive) { removeSelected() }
        } message: { Text(L("Item yang dipilih dihapus selamanya dan tidak bisa dikembalikan.")) }
    }

    private func row(_ e: TrashEntry, toggle: @escaping () -> Void) -> some View {
        let on = m.selection.contains(e.id)
        return HStack(spacing: 12) {
            CheckBox(on: on)
            Image(nsImage: IconCache.icon(e.url.path)).resizable().frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.url.lastPathComponent).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                if let d = e.date {
                    Text(L("Dibuang {}", d.formatted(.relative(presentation: .named)))).font(.caption).foregroundStyle(.white.opacity(0.55))
                }
            }
            Spacer()
            Text(e.size.bytes).font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Module.trash.accent.opacity(0.18) : Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Module.trash.accent.opacity(0.6) : Color.white.opacity(0.08)))
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .contextMenu { Button(L("Tampilkan di Finder")) { FS.reveal(e.url) } }
    }

    private func removeSelected() {
        working = true
        let chosen = m.entries.filter { m.selection.contains($0.id) }
        Task {
            var freed: Int64 = 0
            var failures: [TrashBin.Failure] = []
            for e in chosen {
                if let f = await Task.detached(operation: { TrashBin.remove(e.url) }).value { failures.append(f) } else { freed += e.size }
            }
            state.freedThisSession += freed
            state.trashFailures = failures
            state.toast = failures.isEmpty ? L("{} dilegakan.", freed.bytes) : L("{} dilegakan · {} item gagal", freed.bytes, failures.count)
            if failures.isEmpty && freed > 0 { state.celebrate += 1 }
            m.selection = []
            working = false
            await state.refreshStats()
            await m.load()
        }
    }

    private var failures: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(L("{} item belum bisa dihapus", state.trashFailures.count), systemImage: "exclamationmark.triangle.fill")
                .font(.callout.weight(.semibold)).foregroundStyle(Theme.amber)
            ForEach(state.trashFailures.prefix(4)) { f in
                HStack { Text(f.name).lineLimit(1); Spacer(); Text(f.reason).foregroundStyle(.white.opacity(0.65)).lineLimit(1) }.font(.caption)
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
    }
}

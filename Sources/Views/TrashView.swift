import SwiftUI

struct TrashView: View {
    @EnvironmentObject var state: AppState
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 14) {
            if state.trashEmptying {
                let p = state.trashProgress
                Hero(module: .trash, title: "Mengosongkan… \(p.done)/\(p.total)",
                     subtitle: "Menghapus isi Tempat Sampah secara permanen.", busy: true)
                ProgressView(value: Double(p.done), total: Double(max(p.total, 1)))
                    .tint(.white).frame(width: 320)
                RoundActionButton(title: "Kosongkan", busy: true) {}
            } else if let t = state.trash {
                Hero(module: .trash,
                     title: t.count == 0 ? "Tempat Sampah kosong" : "\(t.bytes.bytes) di Tempat Sampah",
                     subtitle: t.count == 0 ? "Tidak ada yang perlu dikosongkan."
                         : "\(t.count) item menunggu. Kosongkan untuk benar-benar melegakan ruang disk.",
                     done: t.count == 0)
                if !state.trashFailures.isEmpty { failures }
                HStack { PillButton(title: "Buka di Finder", icon: "folder") { NSWorkspace.shared.open(TrashBin.url) } }
                RoundActionButton(title: "Kosongkan", disabled: t.count == 0) { confirm = true }
            } else {
                Hero(module: .trash, title: "Tidak bisa membaca Tempat Sampah",
                     subtitle: "macOS melindungi folder ini. Beri Djie Clean Akses Disk Penuh untuk membukanya.")
                PillButton(title: "Beri izin", icon: "lock.open") { state.showPermissions = true }
                RoundActionButton(title: "Kosongkan", disabled: true) {}
            }
        }
        .task { await state.refreshStats() }
        .confirmationDialog("Kosongkan Tempat Sampah secara permanen?", isPresented: $confirm) {
            Button("Kosongkan", role: .destructive) { Task { await state.emptyTrash() } }
        } message: {
            Text("\(state.trash?.count ?? 0) item (\(state.trash?.bytes.bytes ?? "")) akan dihapus selamanya dan tidak bisa dikembalikan.")
        }
    }

    private var failures: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("\(state.trashFailures.count) item belum bisa dihapus", systemImage: "exclamationmark.triangle.fill")
                .font(.callout.weight(.semibold)).foregroundStyle(Theme.amber)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.trashFailures) { f in
                        HStack {
                            Text(f.name).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(f.reason).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                        }
                        .font(.caption)
                    }
                }
            }
            .frame(maxHeight: 90)
        }
        .padding(12)
        .frame(maxWidth: 560)
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
        .transition(.scale.combined(with: .opacity))
    }
}

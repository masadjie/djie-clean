import SwiftUI

struct JunkView: View {
    @EnvironmentObject var state: AppState
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 16) {
            if !state.junkScanned || state.junkScanning {
                Hero(module: .junk,
                     title: state.junkScanning ? L("Mencari sampah…") : L("Sampah Sistem"),
                     subtitle: L("Cache, log, laporan crash dan sisa build developer yang aman dibuang untuk melegakan ruang."),
                     busy: state.junkScanning)
                RoundActionButton(title: L("Pindai"), busy: state.junkScanning) { Task { await state.scanJunk() } }
            } else if state.junk.isEmpty {
                Hero(module: .junk, title: L("Sudah bersih!"), subtitle: L("Tidak ada sampah yang ditemukan."))
                RoundActionButton(title: L("Pindai")) { Task { await state.scanJunk() } }
            } else {
                ModuleHeader(module: .junk, subtitle: L("{} sampah ditemukan", state.junkTotal.bytes)) {
                    PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await state.scanJunk() } }
                }
                SelectionBar(total: state.junk.count, selected: state.junkSelection.count, size: state.junkSelectedSize.bytes,
                             all: { state.junkSelection = Set(state.junk.map(\.id)) }, none: { state.junkSelection = [] },
                             invert: { state.junkSelection = Set(state.junk.map(\.id)).subtracting(state.junkSelection) })
                List {
                    ForEach(JunkKind.allCases) { kind in
                        let items = state.junk.filter { $0.kind == kind }
                        if !items.isEmpty { section(kind, items) }
                    }
                }
                .listStyle(.inset)
                .glassPanel()
                RoundActionButton(title: L("Bersihkan"), disabled: state.junkSelection.isEmpty,
                                  caption: L("{} dipilih", state.junkSelectedSize.bytes)) { confirm = true }
            }
        }
        .confirmationDialog(L("Pindahkan {} ke Trash?", state.junkSelectedSize.bytes), isPresented: $confirm) {
            Button(L("Bersihkan")) { Task { await state.cleanJunk() } }
        } message: {
            Text(L("Tutup aplikasi yang sedang jalan supaya cache-nya tidak langsung dibuat lagi. File masih bisa dikembalikan dari Trash."))
        }
    }

    @ViewBuilder
    private func section(_ kind: JunkKind, _ items: [CleanItem]) -> some View {
        let ids = Set(items.map(\.id))
        let allOn = ids.isSubset(of: state.junkSelection)
        Section {
            ForEach(items) { item in
                HStack {
                    Toggle(isOn: Binding(
                        get: { state.junkSelection.contains(item.id) },
                        set: { on in if on { state.junkSelection.insert(item.id) } else { state.junkSelection.remove(item.id) } }
                    )) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).lineLimit(1)
                            Text(item.urls.count == 1 ? FS.pretty(item.urls[0]) : L("{} file", item.urls.count))
                                .font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    .toggleStyle(.checkbox)
                    Spacer()
                    Text(item.size.bytes).monospacedDigit().foregroundStyle(.white.opacity(0.75))
                    Button { FS.reveal(item.urls[0]) } label: { Image(systemName: "magnifyingglass") }
                        .buttonStyle(.borderless).help(L("Tampilkan di Finder"))
                }
                .listRowBackground(Color.clear)
            }
        } header: {
            HStack(spacing: 8) {
                Toggle("", isOn: Binding(
                    get: { allOn },
                    set: { on in if on { state.junkSelection.formUnion(ids) } else { state.junkSelection.subtract(ids) } }
                )).toggleStyle(.checkbox).labelsHidden()
                Image(systemName: kind.icon)
                VStack(alignment: .leading, spacing: 0) {
                    Text(kind.title).font(.headline).foregroundStyle(.white)
                    Text(kind.detail).font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Text(items.reduce(Int64(0)) { $0 + $1.size }.bytes).font(.headline).monospacedDigit().foregroundStyle(.white)
            }
            .padding(.vertical, 4)
        }
    }
}

import SwiftUI

struct LargeFilesView: View {
    @EnvironmentObject var state: AppState
    @State private var confirm = false
    @State private var filter = "Semua"
    @State private var sortOrder = [KeyPathComparator(\LargeFile.size, order: .reverse)]

    private var kinds: [String] { ["Semua"] + Array(Set(state.largeFiles.map(\.kindLabel))).sorted() }
    private var rows: [LargeFile] {
        (filter == "Semua" ? state.largeFiles : state.largeFiles.filter { $0.kindLabel == filter }).sorted(using: sortOrder)
    }
    private var selectedSize: Int64 {
        state.largeFiles.filter { state.largeSelection.contains($0.id) }.reduce(0) { $0 + $1.size }
    }

    private var sizePicker: some View {
        Picker("Ukuran minimal", selection: $state.largeMinMB) {
            Text("≥ 50 MB").tag(50); Text("≥ 100 MB").tag(100); Text("≥ 500 MB").tag(500); Text("≥ 1 GB").tag(1000)
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: 320)
    }

    var body: some View {
        VStack(spacing: 16) {
            if !state.largeScanned || state.largeScanning {
                Hero(module: .large,
                     title: state.largeScanning ? "Menelusuri folder…" : "File Besar & Lama",
                     subtitle: "Video, installer .dmg dan arsip lama yang sering lupa dihapus. Semua di folder rumah kamu, di luar ~/Library.",
                     busy: state.largeScanning)
                sizePicker
                RoundActionButton(title: "Pindai", busy: state.largeScanning) { Task { await state.scanLarge() } }
            } else if state.largeFiles.isEmpty {
                Hero(module: .large, title: "Tidak ada file besar", subtitle: "Tidak ada file di atas batas ukuran yang dipilih.")
                sizePicker
                RoundActionButton(title: "Pindai") { Task { await state.scanLarge() } }
            } else {
                ModuleHeader(module: .large, subtitle: "\(state.largeFiles.count) file · \(state.largeFiles.reduce(Int64(0)) { $0 + $1.size }.bytes)") {
                    PillButton(title: "Pindai ulang", icon: "arrow.clockwise") { Task { await state.scanLarge() } }
                }
                Picker("", selection: $filter) { ForEach(kinds, id: \.self) { Text($0).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()

                Table(rows, selection: $state.largeSelection, sortOrder: $sortOrder) {
                    TableColumn("Nama", value: \.url.lastPathComponent) { f in
                        HStack {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: f.url.path)).resizable().frame(width: 18, height: 18)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(f.url.lastPathComponent).lineLimit(1)
                                Text(FS.pretty(f.url.deletingLastPathComponent())).font(.caption).foregroundStyle(.secondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                        }
                    }
                    TableColumn("Jenis", value: \.kindLabel) { Text($0.kindLabel).foregroundStyle(.secondary) }.width(80)
                    TableColumn("Terakhir dibuka", value: \.lastUsedSort) { f in
                        Text(f.lastUsed.map { $0.formatted(.relative(presentation: .named)) } ?? "–").foregroundStyle(.secondary)
                    }.width(130)
                    TableColumn("Ukuran", value: \.size) { Text($0.size.bytes).monospacedDigit() }.width(90)
                }
                .contextMenu(forSelectionType: String.self) { ids in
                    if let id = ids.first { Button("Tampilkan di Finder") { FS.reveal(URL(fileURLWithPath: id)) } }
                }
                .glassPanel()

                RoundActionButton(title: "Hapus", disabled: state.largeSelection.isEmpty,
                                  caption: "\(state.largeSelection.count) file · \(selectedSize.bytes)") { confirm = true }
            }
        }
        .confirmationDialog("Pindahkan \(state.largeSelection.count) file (\(selectedSize.bytes)) ke Trash?", isPresented: $confirm) {
            Button("Pindahkan ke Trash", role: .destructive) { Task { await state.trashLarge() } }
        } message: { Text("Pastikan file ini memang tidak diperlukan. Masih bisa dikembalikan dari Trash.") }
    }
}

extension LargeFile {
    var lastUsedSort: Date { lastUsed ?? .distantPast }
}

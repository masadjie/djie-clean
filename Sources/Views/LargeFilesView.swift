import SwiftUI
import QuickLookThumbnailing

struct LargeFilesView: View {
    @EnvironmentObject var state: AppState
    @State private var confirm = false
    @State private var filter: String? = nil
    @State private var sort: Sort = .size
    @State private var minSize: Int64 = 0
    @State private var range = RangeSelection()

    enum Sort: String, CaseIterable { case size, opened, name }

    private var kinds: [(name: String, count: Int, size: Int64)] {
        Dictionary(grouping: state.largeFiles, by: \.kindLabel)
            .map { ($0.key, $0.value.count, $0.value.reduce(0) { $0 + $1.size }) }
            .sorted { $0.size > $1.size }
    }
    private var rows: [LargeFile] {
        let base = (filter.map { f in state.largeFiles.filter { $0.kindLabel == f } } ?? state.largeFiles).filter { $0.size >= minSize }
        switch sort {
        case .size: return base.sorted { $0.size > $1.size }
        case .opened: return base.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }
        case .name: return base.sorted { $0.url.lastPathComponent.localizedCaseInsensitiveCompare($1.url.lastPathComponent) == .orderedAscending }
        }
    }
    private var selectedSize: Int64 { state.largeFiles.filter { state.largeSelection.contains($0.id) }.reduce(0) { $0 + $1.size } }
    private var maxSize: Int64 { state.largeFiles.map(\.size).max() ?? 1 }

    var body: some View {
        VStack(spacing: 14) {
            if !state.largeScanned || state.largeScanning {
                Hero(module: .large,
                     title: state.largeScanning ? L("Menelusuri folder…") : L("File Besar & Lama"),
                     subtitle: L("Video, installer .dmg dan arsip lama yang sering lupa dihapus. Semua di folder rumah kamu, di luar ~/Library."),
                     busy: state.largeScanning)
                RoundActionButton(title: L("Pindai"), busy: state.largeScanning) { Task { await state.scanLarge() } }
            } else if state.largeFiles.isEmpty {
                Hero(module: .large, title: L("Tidak ada file besar"), subtitle: L("Tidak ada file di atas batas ukuran yang dipilih."), done: true)
                RoundActionButton(title: L("Pindai")) { Task { await state.scanLarge() } }
            } else {
                ModuleHeader(module: .large, subtitle: L("{} file · {}", state.largeFiles.count, state.largeFiles.reduce(Int64(0)) { $0 + $1.size }.bytes)) {
                    HStack(spacing: 8) {
                        Menu {
                            Picker(L("Urutkan"), selection: $sort) {
                                Text(L("Ukuran terbesar")).tag(Sort.size)
                                Text(L("Paling lama tidak dibuka")).tag(Sort.opened)
                                Text(L("Nama")).tag(Sort.name)
                            }
                            .pickerStyle(.inline)
                        } label: { Label(L("Urutkan"), systemImage: "arrow.up.arrow.down") }
                            .menuStyle(.borderlessButton).fixedSize()
                        PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await state.scanLarge() } }
                    }
                }
                chips
                SelectionBar(total: rows.count, selected: rows.filter { state.largeSelection.contains($0.id) }.count,
                             size: selectedSize.bytes,
                             all: { state.largeSelection.formUnion(rows.map(\.id)) },
                             none: { state.largeSelection.subtract(rows.map(\.id)) },
                             invert: { let ids = Set(rows.map(\.id)); state.largeSelection = state.largeSelection.symmetricDifference(ids) },
                             quick: [(L("Tak dibuka > 6 bulan"), {
                                 let cutoff = Date().addingTimeInterval(-182 * 86_400)
                                 state.largeSelection.formUnion(rows.filter { ($0.lastUsed ?? .distantPast) < cutoff }.map(\.id))
                             }), (L("> 1 GB"), { state.largeSelection.formUnion(rows.filter { $0.size >= 1_000_000_000 }.map(\.id)) })])
                ScrollView {
                    LazyVStack(spacing: 6) {
                        let list = rows
                        let ids = list.map(\.id)
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, f in
                            FileRow(file: f, selected: state.largeSelection.contains(f.id), maxSize: maxSize) {
                                range.click(i, ids: ids, selection: &state.largeSelection)
                            }
                            
                        }
                    }
                    .padding(.bottom, 4)
                }
                RoundActionButton(title: L("Hapus"), disabled: state.largeSelection.isEmpty,
                                  caption: L("{} file · {}", state.largeSelection.count, selectedSize.bytes)) { confirm = true }
            }
        }
        .confirmationDialog(L("Pindahkan {} file ({}) ke Trash?", state.largeSelection.count, selectedSize.bytes), isPresented: $confirm) {
            Button(L("Pindahkan ke Trash"), role: .destructive) { Task { await state.trashLarge() } }
        } message: { Text(L("Pastikan file ini memang tidak diperlukan. Masih bisa dikembalikan dari Trash.")) }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(L("Semua"), icon: "square.grid.2x2.fill", count: state.largeFiles.count, on: filter == nil) { filter = nil }
                ForEach(kinds, id: \.name) { k in
                    chip(k.name, icon: Self.icon(for: k.name), count: k.count, on: filter == k.name, size: k.size) { filter = k.name }
                }
                Divider().frame(height: 18).overlay(Color.white.opacity(0.25)).padding(.horizontal, 4)
                ForEach([(Int64(0), L("Semua ukuran")), (Int64(100_000_000), "> 100 MB"), (Int64(500_000_000), "> 500 MB"), (Int64(1_000_000_000), "> 1 GB")], id: \.0) { v, t in
                    sizeChip(t, on: minSize == v) { minSize = v }
                }
            }
        }
    }

    private func chip(_ title: String, icon: String, count: Int, on: Bool, size: Int64? = nil, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.spring(response: 0.35)) { action() } } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(size.map { $0.bytes } ?? "\(count)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(on ? AnyShapeStyle(LinearGradient(colors: [Module.large.accent.opacity(0.7), Module.large.tint], startPoint: .leading, endPoint: .trailing))
                           : AnyShapeStyle(Color.white.opacity(0.1)), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(on ? 0.4 : 0.12)))
        }
        .buttonStyle(PressableStyle())
    }

    private func sizeChip(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.spring(response: 0.35)) { action() } } label: {
            Text(title).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.white.opacity(on ? 0.28 : 0.08), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(on ? 0.5 : 0.12)))
        }
        .buttonStyle(PressableStyle())
    }

    static func icon(for kind: String) -> String {
        switch kind {
        case L("Video"): "film.fill"
        case L("Installer"): "shippingbox.fill"
        case L("Arsip"): "archivebox.fill"
        case L("Gambar"): "photo.fill"
        case L("Audio"): "waveform"
        case L("Dokumen"): "doc.text.fill"
        default: "doc.fill"
        }
    }
}

private struct FileRow: View {
    let file: LargeFile
    let selected: Bool
    let maxSize: Int64
    let toggle: () -> Void
    @State private var thumb: NSImage?
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            CheckBox(on: selected)
            ZStack {
                if let thumb { Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fill) }
                else { Image(nsImage: IconCache.icon(file.url.path)).resizable().padding(4) }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
            VStack(alignment: .leading, spacing: 3) {
                Text(file.url.lastPathComponent).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                Text(FS.pretty(file.url.deletingLastPathComponent())).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 10)
            Label(file.kindLabel, systemImage: LargeFilesView.icon(for: file.kindLabel))
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Color.white.opacity(0.1), in: Capsule())
                .frame(width: 100, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(L("Terakhir dibuka")).font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
                Text(file.lastUsed.map { $0.formatted(.relative(presentation: .named)) } ?? "–").font(.system(size: 11, weight: .medium))
            }
            .frame(width: 110, alignment: .leading)
            VStack(alignment: .trailing, spacing: 4) {
                Text(file.size.bytes).font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                GeometryReader { g in
                    Capsule().fill(Color.white.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule().fill(LinearGradient(colors: [Module.large.accent, Module.large.tint], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(4, g.size.width * CGFloat(Double(file.size) / Double(max(maxSize, 1)))))
                        }
                }
                .frame(width: 90, height: 4)
            }
            .frame(width: 96, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(selected ? Module.large.accent.opacity(0.16) : Color.white.opacity(hover ? 0.1 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(selected ? Module.large.accent.opacity(0.6) : Color.white.opacity(0.08)))
        .animation(.easeOut(duration: 0.15), value: hover)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(file.url) }
        .onTapGesture(perform: toggle)
        .contextMenu {
            Button(L("Buka")) { NSWorkspace.shared.open(file.url) }
            Button(L("Tampilkan di Finder")) { FS.reveal(file.url) }
        }
        .help(L("Klik untuk memilih · Shift-klik untuk memilih rentang · klik dua kali untuk membuka"))
        .task(id: file.id) {
            let req = QLThumbnailGenerator.Request(fileAt: file.url, size: CGSize(width: 46, height: 46), scale: 2, representationTypes: .thumbnail)
            if let r = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { thumb = r.nsImage }
        }
    }
}

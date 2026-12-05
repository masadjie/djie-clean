import SwiftUI
import QuickLookThumbnailing

@MainActor
final class ChatFilesModel: ObservableObject {
    static let shared = ChatFilesModel()
    @Published var app: ChatApp = .whatsapp
    @Published var files: [ChatApp: [ChatFile]] = [:]
    @Published var scanning: Set<ChatApp> = []
    @Published var selection: Set<String> = []
    @Published var chat: String? = nil
    @Published var type: MediaType? = nil
    @Published var olderThanDays = 0

    var installedApps: [ChatApp] { ChatApp.allCases.filter(ChatScanner.installed) }

    func scan(_ a: ChatApp) async {
        scanning.insert(a)
        let r = await Task.detached { ChatScanner.scan(a) }.value
        withAnimation(.spring) { files[a] = r; scanning.remove(a) }
    }

    var current: [ChatFile] {
        let cutoff = Date().addingTimeInterval(-Double(olderThanDays) * 86_400)
        return (files[app] ?? []).filter {
            (chat == nil || $0.chat == chat) && (type == nil || $0.type == type) && (olderThanDays == 0 || $0.date < cutoff)
        }
    }
    var chats: [(name: String, size: Int64, count: Int)] {
        Dictionary(grouping: files[app] ?? [], by: \.chat)
            .map { ($0.key, $0.value.reduce(0) { $0 + $1.size }, $0.value.count) }
            // Status (story) and cache first: they are the easiest wins and safe to clear
            .sorted { a, b in
                let sa = ChatScanner.isSpecial(a.0), sb = ChatScanner.isSpecial(b.0)
                return sa != sb ? sa : a.1 > b.1
            }
    }
    var selectedFiles: [ChatFile] { (files[app] ?? []).filter { selection.contains($0.id) } }
}

struct ChatFilesView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = ChatFilesModel.shared
    @State private var confirm = false
    @State private var range = RangeSelection()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModuleHeader(module: .chatFiles, subtitle: L("Foto, video, voice note & dokumen dari aplikasi chat")) {
                if m.files[m.app] != nil {
                    PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await m.scan(m.app) } }
                }
            }
            appChips
            if !state.hasFullDiskAccess {
                Label(L("Butuh Akses Disk Penuh untuk membaca media WhatsApp & Pesan."), systemImage: "lock.fill")
                    .font(.callout).foregroundStyle(Theme.amber)
            }
            if m.scanning.contains(m.app) {
                Hero(module: .chatFiles, title: L("Membaca {}…", m.app.name), subtitle: L("Mengumpulkan media per chat."), busy: true)
            } else if let all = m.files[m.app] {
                if all.isEmpty {
                    Hero(module: .chatFiles, title: L("Tidak ada media"), subtitle: L("{} belum menyimpan file di Mac ini.", m.app.name), done: true)
                } else {
                    content(all)
                }
            } else {
                Hero(module: .chatFiles, title: L("Lampiran {}", m.app.name),
                     subtitle: L("Lihat semua media yang tersimpan per chat, lalu buang yang sudah tidak perlu. Chat-nya sendiri tidak dihapus."))
                HStack { Spacer(); RoundActionButton(title: L("Pindai")) { Task { await m.scan(m.app) } }; Spacer() }
            }
        }
        .onAppear { if !m.installedApps.contains(m.app), let f = m.installedApps.first { m.app = f } }
        .confirmationDialog(L("Pindahkan {} file ke Trash?", m.selection.count), isPresented: $confirm) {
            Button(L("Pindahkan ke Trash"), role: .destructive) {
                let items = m.selectedFiles.map { CleanItem(name: $0.url.lastPathComponent, urls: [$0.url], size: $0.size, kind: nil) }
                Task {
                    let r = await Task.detached { Cleaner.trash(items) }.value
                    state.toast = L("{} dipindahkan ke Trash.", r.freed.bytes)
                    if r.failed.isEmpty { state.celebrate += 1 }
                    state.freedThisSession += r.freed
                    m.selection = []
                    await m.scan(m.app)
                }
            }
        } message: {
            Text(L("Tutup {} dulu. File akan hilang dari chat (muncul sebagai media tidak tersedia), tapi pesannya tetap ada. Masih bisa dikembalikan dari Trash.", m.app.name))
        }
    }

    private var appChips: some View {
        HStack(spacing: 8) {
            ForEach(m.installedApps) { a in
                let on = a == m.app
                Button {
                    withAnimation(.spring(response: 0.3)) { m.app = a; m.chat = nil; m.selection = [] }
                } label: {
                    HStack(spacing: 6) {
                        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: a.bundleID) {
                            Image(nsImage: IconCache.icon(u.path)).resizable().frame(width: 18, height: 18)
                        }
                        Text(a.name).font(.system(size: 12, weight: .semibold))
                        if let f = m.files[a] {
                            Text(f.reduce(Int64(0)) { $0 + $1.size }.bytes).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.white.opacity(on ? 0.22 : 0.08), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(on ? 0.4 : 0.12)))
                }
                .buttonStyle(PressableStyle())
            }
            if m.installedApps.isEmpty { Text(L("Belum ada aplikasi chat yang dikenali.")).foregroundStyle(.white.opacity(0.7)) }
        }
    }

    @ViewBuilder
    private func content(_ all: [ChatFile]) -> some View {
        HStack(alignment: .top, spacing: 14) {
            // Chats
            if m.app.groupsByChat {
                List(selection: Binding(get: { m.chat }, set: { m.chat = $0; m.selection = [] })) {
                    HStack { Text(L("Semua chat")).fontWeight(.semibold); Spacer(); Text(all.reduce(Int64(0)) { $0 + $1.size }.bytes).foregroundStyle(.white.opacity(0.6)) }
                        .tag(String?.none)
                    ForEach(m.chats, id: \.name) { c in
                        HStack {
                            Image(systemName: c.name == ChatScanner.statusName ? "circle.dashed.inset.filled" : c.name == ChatScanner.cacheName ? "internaldrive.fill" : c.name.hasPrefix("Grup") ? "person.3.fill" : "person.crop.circle.fill").foregroundStyle(Module.chatFiles.accent)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(c.name).lineLimit(1)
                                Text(L("{} file", c.count)).font(.caption2).foregroundStyle(.white.opacity(0.55))
                            }
                            Spacer()
                            Text(c.size.bytes).font(.callout).monospacedDigit().foregroundStyle(.white.opacity(0.75))
                        }
                        .tag(String?.some(c.name))
                    }
                }
                .glassPanel()
                .frame(width: 270)
            }
            // Files
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Picker("", selection: $m.type) {
                        Text(L("Semua")).tag(MediaType?.none)
                        ForEach(MediaType.allCases) { t in Label(t.title, systemImage: t.icon).tag(MediaType?.some(t)) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    Picker("", selection: $m.olderThanDays) {
                        Text(L("Semua umur")).tag(0); Text(L("> 30 hari")).tag(30); Text(L("> 90 hari")).tag(90); Text(L("> 1 tahun")).tag(365)
                    }
                    .labelsHidden().frame(width: 120)
                }
                let rows = m.current
                SelectionBar(total: rows.count, selected: rows.filter { m.selection.contains($0.id) }.count,
                             size: m.selectedFiles.reduce(Int64(0)) { $0 + $1.size }.bytes,
                             all: { m.selection.formUnion(rows.map(\.id)) }, none: { m.selection.subtract(rows.map(\.id)) },
                             invert: { m.selection = m.selection.symmetricDifference(Set(rows.map(\.id))) },
                             quick: [(L("Video saja"), { m.selection.formUnion(rows.filter { $0.type == .video }.map(\.id)) }),
                                     (L("> 1 tahun"), { let c = Date().addingTimeInterval(-365 * 86_400); m.selection.formUnion(rows.filter { $0.date < c }.map(\.id)) })])
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 10)], spacing: 10) {
                        let shown = Array(rows.prefix(1500))
                        let ids = shown.map(\.id)
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, f in FileTile(file: f, selected: m.selection.contains(f.id)) {
                            range.click(i, ids: ids, selection: &m.selection)
                        } }
                    }
                    .padding(10)
                }
                .glassPanel()
                if rows.count > 1500 { Text(L("Menampilkan 1.500 file terbaru. Pakai filter untuk mempersempit.")).font(.caption2).foregroundStyle(.white.opacity(0.6)) }
            }
        }
        HStack {
            Spacer()
            RoundActionButton(title: L("Hapus"), disabled: m.selection.isEmpty,
                              caption: L("{} dipilih · {}", m.selection.count, m.selectedFiles.reduce(Int64(0)) { $0 + $1.size }.bytes)) { confirm = true }
            Spacer()
        }
    }
}

private struct FileTile: View {
    let file: ChatFile
    let selected: Bool
    let toggle: () -> Void
    @State private var thumb: NSImage?

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let thumb { Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fill) }
                    else { Image(systemName: file.type.icon).font(.system(size: 26)).foregroundStyle(.white.opacity(0.6)) }
                }
                .frame(width: 116, height: 96)
                .background(Color.black.opacity(0.25))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                if file.type == .video {
                    Image(systemName: "play.circle.fill").font(.system(size: 18)).foregroundStyle(.white).shadow(radius: 3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17)).foregroundStyle(selected ? Theme.lime : .white.opacity(0.8))
                    .shadow(radius: 2).padding(5)
            }
            .frame(width: 116, height: 96)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? Theme.lime : .clear, lineWidth: 2))
            Text(file.size.bytes).font(.system(size: 10, weight: .semibold))
            Text(file.date.formatted(date: .abbreviated, time: .omitted)).font(.system(size: 9)).foregroundStyle(.white.opacity(0.55))
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.open(file.url) }
        .onTapGesture(perform: toggle)
        .contextMenu {
            Button(L("Buka")) { NSWorkspace.shared.open(file.url) }
            Button(L("Tampilkan di Finder")) { FS.reveal(file.url) }
        }
        .help(L("{} · klik dua kali untuk membuka", file.chat))
        .task(id: file.id) {
            guard file.type != .audio else { return }
            let req = QLThumbnailGenerator.Request(fileAt: file.url, size: CGSize(width: 116, height: 96), scale: 2, representationTypes: .thumbnail)
            if let r = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { thumb = r.nsImage }
        }
    }
}

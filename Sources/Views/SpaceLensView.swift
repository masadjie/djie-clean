import SwiftUI

struct LensEntry: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let isDir: Bool
}

@MainActor
final class SpaceLensModel: ObservableObject {
    static let shared = SpaceLensModel()
    @Published var path: [URL] = []
    @Published var entries: [LensEntry] = []
    @Published var pending = 0
    @Published var cache: [String: [LensEntry]] = [:]
    private var task: Task<Void, Never>?

    var current: URL? { path.last }

    func open(_ url: URL, push: Bool = true) {
        if push { path.append(url) }
        task?.cancel()
        if let c = cache[url.path] { entries = c; pending = 0; return }
        let kids = (try? FS.fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [])) ?? []
        entries = []
        pending = kids.count
        task = Task {
            await withTaskGroup(of: LensEntry?.self) { group in
                var running = 0
                var it = kids.makeIterator()
                func addNext() -> Bool {
                    guard let k = it.next() else { return false }
                    group.addTask {
                        if Task.isCancelled { return nil }
                        let isDir = (try? k.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                        return LensEntry(url: k, size: FS.size(of: k), isDir: isDir)
                    }
                    return true
                }
                while running < 8, addNext() { running += 1 }
                for await e in group {
                    guard !Task.isCancelled else { return }
                    if let e, e.size > 0 {
                        withAnimation(.spring(response: 0.35)) {
                            entries.append(e); entries.sort { $0.size > $1.size }
                        }
                    }
                    pending -= 1
                    _ = addNext()
                }
            }
            if !Task.isCancelled { cache[url.path] = entries }
        }
    }

    func back(to index: Int) {
        guard index < path.count else { return }
        path = Array(path.prefix(index + 1))
        open(path[index], push: false)
    }

    func invalidate(_ url: URL) {
        for k in cache.keys where url.path.hasPrefix(k) { cache[k] = nil }
    }
}

struct SpaceLensView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = SpaceLensModel.shared
    @State private var toTrash: LensEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if m.path.isEmpty {
                Hero(module: .spaceLens, title: "Peta Ruang",
                     subtitle: "Lihat folder mana yang paling memakan disk, lalu telusuri sampai ketemu biangnya.")
                HStack(spacing: 12) {
                    Spacer()
                    startButton("Folder Rumah", "house.fill", FS.home)
                    startButton("Seluruh Disk", "internaldrive.fill", URL(fileURLWithPath: "/"))
                    startButton("Pilih Folder…", "folder.fill", nil)
                    Spacer()
                }
                .padding(.bottom, 20)
            } else {
                ModuleHeader(module: .spaceLens, subtitle: m.pending > 0 ? "Menghitung… \(m.pending) tersisa" : "\(total.bytes) di folder ini") {
                    PillButton(title: "Selesai", icon: "xmark") { m.path = []; m.entries = [] }
                }
                breadcrumb
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(m.entries.enumerated()), id: \.element.id) { i, e in
                            row(e, rank: i).transition(.opacity.combined(with: .move(edge: .trailing)))
                        }
                        if m.pending > 0 {
                            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Menghitung ukuran…").font(.caption) }
                                .padding(.top, 8).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .padding(10)
                }
                .glassPanel()
            }
        }
        .confirmationDialog("Pindahkan \(toTrash?.url.lastPathComponent ?? "") (\(toTrash?.size.bytes ?? "")) ke Trash?",
                            isPresented: Binding(get: { toTrash != nil }, set: { if !$0 { toTrash = nil } })) {
            Button("Pindahkan ke Trash", role: .destructive) {
                guard let e = toTrash else { return }
                let r = Cleaner.trash([CleanItem(name: e.url.lastPathComponent, urls: [e.url], size: e.size, kind: nil)])
                state.toast = r.failed.isEmpty ? "\(e.size.bytes) dipindahkan ke Trash." : "Gagal: butuh izin."
                state.freedThisSession += r.freed
                withAnimation { m.entries.removeAll { $0.id == e.id } }
                m.invalidate(e.url.deletingLastPathComponent())
            }
        } message: { Text("Pastikan isinya memang tidak diperlukan. Masih bisa dikembalikan dari Trash.") }
    }

    private var total: Int64 { m.entries.reduce(0) { $0 + $1.size } }

    private func startButton(_ title: String, _ icon: String, _ url: URL?) -> some View {
        Button {
            if let url { m.path = []; m.open(url) }
            else {
                let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false
                if p.runModal() == .OK, let u = p.url { m.path = []; m.open(u) }
            }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 24, weight: .semibold))
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .frame(width: 150, height: 96)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.2)))
        }
        .buttonStyle(PressableStyle())
    }

    private var breadcrumb: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(m.path.enumerated()), id: \.offset) { i, u in
                    if i > 0 { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5)) }
                    Button(i == 0 ? FS.pretty(u) : u.lastPathComponent) { m.back(to: i) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: i == m.path.count - 1 ? .bold : .regular))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.white.opacity(i == m.path.count - 1 ? 0.18 : 0.06), in: Capsule())
                }
            }
        }
    }

    private func row(_ e: LensEntry, rank: Int) -> some View {
        let frac = total > 0 ? Double(e.size) / Double(total) : 0
        let colors: [Color] = [Module.spaceLens.accent, Theme.teal, Theme.lime, Theme.amber, Theme.coral, Color(red: 0.7, green: 0.55, blue: 1)]
        return HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: e.url.path)).resizable().frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(e.url.lastPathComponent).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Spacer()
                    Text(e.size.bytes).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    Text(String(format: "%.0f%%", frac * 100)).font(.caption).foregroundStyle(.white.opacity(0.55)).frame(width: 38, alignment: .trailing)
                }
                GeometryReader { g in
                    Capsule().fill(LinearGradient(colors: [colors[rank % colors.count], colors[rank % colors.count].opacity(0.5)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(4, g.size.width * frac))
                        .animation(.spring(response: 0.6), value: frac)
                }
                .frame(height: 6)
            }
            Menu {
                Button("Tampilkan di Finder") { FS.reveal(e.url) }
                Button("Pindahkan ke Trash…", role: .destructive) { toTrash = e }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).frame(width: 26)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(e.isDir ? 0.6 : 0))
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { if e.isDir { m.open(e.url) } }
    }
}
